"""
Point Transformer - V3 Mode1

Author: Xiaoyang Wu (xiaoyang.wu.cs@gmail.com)
Please cite our work if the code is helpful to you.
"""

from functools import partial
from addict import Dict
import math
import torch
import torch.nn as nn
import spconv.pytorch as spconv
import torch_scatter
from timm.layers import DropPath
import torch.nn.functional as F ##引入F.scaled_dot_product_attention
from pointcept.models.utils.serialization import encode
import os
import itertools

try:
    import flash_attn
except ImportError:
    flash_attn = None

from pointcept.models.point_prompt_training import PDNorm
from pointcept.models.builder import MODELS
from pointcept.models.utils.misc import offset2bincount
from pointcept.models.utils.structure import Point
from pointcept.models.modules import PointModule, PointSequential

from pointcept.analysis.script.feature_analysis import save_feature
import time
import datetime

# =============================================================================
#  Core Module: Vectorized Pseudo Sparse Convolution (Hardware Friendly)
# =============================================================================
def make_key(batch, coord_xyz):  # coord_xyz: (N,3) [x,y,z]
    x = coord_xyz[:, 0].long()
    y = coord_xyz[:, 1].long()
    z = coord_xyz[:, 2].long()
    b = batch.view(-1).long()
    return (b << 48) | (x << 32) | (y << 16) | z

class PseudoSubMConv3d(PointModule):
    """
    Vectorized Pseudo-Sparse Submanifold Convolution.
    Replaces spconv.SubMConv3d by leveraging sorted Morton codes.
    
    Attributes:
        window_size (int, optional): Hardware simulation parameter. 
            If set (e.g., 2048), restricts neighbor search to a local window 
            in the serialized sequence. Simulates On-chip SRAM buffer depth.
            Default: None (Infinite/Global Memory).
    """
    def __init__(self, 
                 in_channels, 
                 out_channels, 
                 kernel_size=3, 
                 bias=True, 
                 indice_key=None, 
                 order="z", 
                 window_size=None,
                 stage_key=None,
                 block_key=None
                 ):
        super().__init__()
        # Note: kernel_size is currently hardcoded to 3 for hardware optimization
        # assert kernel_size == 3, "PseudoSubMConv3d currently only supports 3x3x3 kernels."
        self.indice_key = indice_key
        self.in_channels = in_channels
        self.out_channels = out_channels
        self.kernel_size = kernel_size
        self.order = order # "z" or "hilbert"
        self.window_size = window_size # Hardware Buffer Size Simulation
        self.stage_key = stage_key
        self.block_key = block_key
        # Weight shape: [27, In, Out] matches the layout for fast MACs
        self.weight = nn.Parameter(torch.Tensor(27, in_channels, out_channels))
        
        if bias:
            self.bias = nn.Parameter(torch.Tensor(out_channels))
        else:
            self.register_parameter('bias', None)
            
        self.reset_parameters()

        # Hardcoded offsets for 3x3x3 kernel (ZYX order confirmed by probe experiment)
        # [x, y, z] format for coordinate addition
        offsets_list = [
            [-1, -1, -1], [0, -1, -1], [1, -1, -1], 
            [-1, 0, -1],  [0, 0, -1],  [1, 0, -1], 
            [-1, 1, -1],  [0, 1, -1],  [1, 1, -1], 
            [-1, -1, 0],  [0, -1, 0],  [1, -1, 0], 
            [-1, 0, 0],   [0, 0, 0],   [1, 0, 0], 
            [-1, 1, 0],   [0, 1, 0],   [1, 1, 0], 
            [-1, -1, 1],  [0, -1, 1],  [1, -1, 1], 
            [-1, 0, 1],   [0, 0, 1],   [1, 0, 1], 
            [-1, 1, 1],   [0, 1, 1],   [1, 1, 1], 
        ]
        self.register_buffer('offsets', torch.tensor(offsets_list, dtype=torch.long))
#******************************************************************************

    @staticmethod
    def _make_key_from_bccc(b, c1, c2, c3, bits: int):
        # b,c1,c2,c3: int64 tensors
        shift1 = 3 * bits
        shift2 = 2 * bits
        shift3 = 1 * bits
        return (b << shift1) | (c1 << shift2) | (c2 << shift3) | c3

    @staticmethod
    def _infer_perm_pointcoord_to_spcols(point_batch, point_coord, sp_indices, bits: int):
        """
        找一个 perm，使得用 point_coord 的列 perm 后，与 sp_indices[:,1:4] 表示的坐标集合一致。
        返回 best_perm 以及 match_ratio（1.0 表示完全一致）。
        """
        # sp_indices: (N,4)  [b, c1, c2, c3] （不假设语义是 zyx/xyz，只当作三列坐标）
        b_sp = sp_indices[:, 0].long()
        c1_sp = sp_indices[:, 1].long()
        c2_sp = sp_indices[:, 2].long()
        c3_sp = sp_indices[:, 3].long()

        k_sp = PseudoSubMConv3d._make_key_from_bccc(b_sp, c1_sp, c2_sp, c3_sp, bits)
        k_sp_sorted = torch.sort(k_sp).values

        perms = list(itertools.permutations([0, 1, 2], 3))
        best_perm, best_match = None, -1.0

        b_pt = point_batch.view(-1).long()
        for p in perms:
            c1_pt = point_coord[:, p[0]].long()
            c2_pt = point_coord[:, p[1]].long()
            c3_pt = point_coord[:, p[2]].long()
            k_pt = PseudoSubMConv3d._make_key_from_bccc(b_pt, c1_pt, c2_pt, c3_pt, bits)
            k_pt_sorted = torch.sort(k_pt).values

            # 集合一致 => 排序后完全相同
            match = (k_pt_sorted == k_sp_sorted).float().mean().item()
            if match > best_match:
                best_match = match
                best_perm = p

        return best_perm, best_match

    def debug_set_raw_spconv_params(self, raw_w_5d: torch.Tensor, raw_b_1d: torch.Tensor | None, module_name: str = ""):
        """
        raw_w_5d: checkpoint 里 spconv 的原始 5D weight（你说的是 (O,D,H,W,I)）
        raw_b_1d: checkpoint 里 bias（可 None）
        """
        self._debug_raw_w = raw_w_5d
        self._debug_raw_b = raw_b_1d
        self._debug_name = module_name

    def _debug_compare_two_weight_mappings(
        self,
        point,
        neighbor_feat_sorted,  # (N,K,Cin)  对应排序后的点序
        inv,                   # (N,) 把 sorted 输出还原到 point 原顺序
        order,                 # (N,) point 原顺序 -> sorted
    ):
        """
        打印一次：
        - reference spconv 输出
        - pseudo 的两种权重映射 A/B 输出
        然后算 max/mean abs diff
        """
        if getattr(self, "_debug_done", False):
            return

        if not hasattr(self, "_debug_raw_w") or self._debug_raw_w is None:
            print("[DEBUG] raw spconv weight not attached, skip.")
            self._debug_done = True
            return

        # 可选：按层名过滤（避免刷屏）
        want = os.environ.get("DEBUG_PSEUDO_LAYER", "")
        if want and want not in getattr(self, "_debug_name", ""):
            return

        # 可选：只 debug 第一次命中的层
        if os.environ.get("DEBUG_PSEUDO_ONCE", "1") == "1":
            self._debug_done = True

        import spconv.pytorch as spconv

        device = point.feat.device
        dtype = point.feat.dtype
        N, K, Cin = neighbor_feat_sorted.shape

        raw_w = self._debug_raw_w.to(device=device)
        raw_b = None if (not hasattr(self, "_debug_raw_b") or self._debug_raw_b is None) else self._debug_raw_b.to(device=device)

        # ============ 1) 构造 reference spconv 输入（用 point 当前的 feat/coord/batch） ============
        # 用 point.sparse_conv_feat.indices 来推断 “spconv 三列坐标” 对应 point.grid_coord 哪三列（避免 xyz/zyx 猜错）
        assert hasattr(point, "sparse_conv_feat") and point.sparse_conv_feat is not None, "point.sparse_conv_feat missing"
        sp_in_indices = point.sparse_conv_feat.indices  # (N,4)

        # bits：用 sparse_shape 最大值的 bit_length，避免 key 冲突
        sparse_shape = point.sparse_shape
        if torch.is_tensor(sparse_shape):
            sparse_shape_list = [int(x) for x in sparse_shape.tolist()]
        else:
            sparse_shape_list = [int(x) for x in sparse_shape]
        bits = max(sparse_shape_list).bit_length()

        best_perm, match_ratio = self._infer_perm_pointcoord_to_spcols(point.batch, point.grid_coord, sp_in_indices, bits)
        if match_ratio < 0.999:
            print(f"[DEBUG] coord<->sp_indices perm match ratio is low: {match_ratio:.6f}, best_perm={best_perm}")

        # 用 best_perm 把 point.grid_coord 变成 (c1,c2,c3) 顺序（与 spconv indices col1..3 一致）
        b_pt = point.batch.view(-1).long()
        coord = point.grid_coord.long()
        c1 = coord[:, best_perm[0]]
        c2 = coord[:, best_perm[1]]
        c3 = coord[:, best_perm[2]]

        indices_pt = torch.stack([b_pt, c1, c2, c3], dim=1).int()

        batch_size = int(b_pt.max().item()) + 1
        sp_in = spconv.SparseConvTensor(point.feat, indices_pt, spatial_shape=sparse_shape_list, batch_size=batch_size)

        # ============ 2) reference spconv conv（用 raw 权重） ============
        ref = spconv.SubMConv3d(self.in_channels, self.out_channels, kernel_size=3,
                                bias=(self.bias is not None), indice_key=getattr(self, "indice_key", None)).to(device=device)

        # 尝试直接拷贝 raw 权重；如果 shape 不一致就打印出来让你处理（通常会一致）
        if ref.weight.data.shape == raw_w.shape:
            ref.weight.data.copy_(raw_w)
        else:
            print("[DEBUG] ref.weight.shape != raw_w.shape")
            print("  ref.weight:", tuple(ref.weight.data.shape))
            print("  raw_w     :", tuple(raw_w.shape))
            # 常见备选：raw 是 (O,D,H,W,I)，ref 是 (O,I,D,H,W)
            if ref.weight.data.dim() == 5 and ref.weight.data.shape == (raw_w.shape[0], raw_w.shape[4], raw_w.shape[1], raw_w.shape[2], raw_w.shape[3]):
                ref.weight.data.copy_(raw_w.permute(0, 4, 1, 2, 3).contiguous())
            else:
                raise RuntimeError("Unhandled spconv weight layout mismatch, see printed shapes.")

        if (self.bias is not None) and (raw_b is not None) and (ref.bias is not None):
            ref.bias.data.copy_(raw_b)

        ref.eval()
        with torch.no_grad():
            sp_out = ref(sp_in)
            ref_feat = sp_out.features  # (N,Cout)
            ref_idx = sp_out.indices.long()  # (N,4)

        # ============ 3) 计算两种 pseudo 权重映射 A/B 的输出 ============
        # raw_w assumed (O,D,H,W,I)
        O, D, H, W, I = raw_w.shape
        assert I == self.in_channels and O == self.out_channels and (D, H, W) == (3, 3, 3)

        # A: (O,D,H,W,I) -> (D,H,W,I,O) -> (27,I,O)
        wA = raw_w.permute(1, 2, 3, 4, 0).contiguous().view(27, I, O)
        # B: (O,D,H,W,I) -> (W,H,D,I,O) -> (27,I,O)  （你现在那句 permute(3,2,1,4,0)）
        wB = raw_w.permute(3, 2, 1, 4, 0).contiguous().view(27, I, O)
        # after wB is computed
        w_self = self.weight.detach().to(device=device)
        max_w = (w_self - wB).abs().max().item()
        mean_w = (w_self - wB).abs().mean().item()

        print(f"[CHECK] self.weight vs mapped wB: max={max_w:.6e} mean={mean_w:.6e}")

        if self.bias is not None and raw_b is not None:
            b_self = self.bias.detach().to(device=device)
            max_b = (b_self - raw_b).abs().max().item()
            mean_b = (b_self - raw_b).abs().mean().item()
            print(f"[CHECK] self.bias vs raw_b: max={max_b:.6e} mean={mean_b:.6e}")

        with torch.no_grad():
            outA_sorted = torch.einsum("nki,kio->no", neighbor_feat_sorted, wA)
            outB_sorted = torch.einsum("nki,kio->no", neighbor_feat_sorted, wB)
            if raw_b is not None:
                outA_sorted = outA_sorted + raw_b
                outB_sorted = outB_sorted + raw_b

        # 还原回 point 原顺序（因为 ref 输出是按 indices 表示的点集合，后面我们用 key 对齐）
        outA = outA_sorted[inv].float()
        outB = outB_sorted[inv].float()

        # ============ 4) key 对齐并计算 diff ============
        # pseudo 这边用 indices_pt（point 顺序）做 key
        k_p = self._make_key_from_bccc(indices_pt[:, 0].long(),
                                       indices_pt[:, 1].long(),
                                       indices_pt[:, 2].long(),
                                       indices_pt[:, 3].long(),
                                       bits)
        perm_p = torch.argsort(k_p)
        k_p_sorted = k_p[perm_p]
        outA_sorted_bykey = outA[perm_p]
        outB_sorted_bykey = outB[perm_p]

        # reference 这边用 ref_idx 做 key
        k_r = self._make_key_from_bccc(ref_idx[:, 0].long(),
                                       ref_idx[:, 1].long(),
                                       ref_idx[:, 2].long(),
                                       ref_idx[:, 3].long(),
                                       bits)
        perm_r = torch.argsort(k_r)
        k_r_sorted = k_r[perm_r]
        ref_sorted_bykey = ref_feat[perm_r].float()

        same = torch.equal(k_p_sorted, k_r_sorted)
        if not same:
            # 打印一个简单的 mismatch 提示
            mismatch = (k_p_sorted != k_r_sorted).float().mean().item()
            print(f"[DEBUG] key mismatch ratio: {mismatch:.6f} (should be 0.0). Your coord/index mapping may be wrong.")
            # 继续算 diff 意义不大，直接返回
            return

        diffA = (outA_sorted_bykey - ref_sorted_bykey).abs()
        diffB = (outB_sorted_bykey - ref_sorted_bykey).abs()

        print("========== PSEUDO WEIGHT MAPPING DEBUG ==========")
        print("layer:", getattr(self, "_debug_name", ""), "indice_key:", getattr(self, "indice_key", None))
        print("coord->sp_indices best_perm:", best_perm, "match_ratio:", match_ratio)
        print("A (permute 1,2,3,4,0)  max:", float(diffA.max().item()), "mean:", float(diffA.mean().item()))
        print("B (permute 3,2,1,4,0)  max:", float(diffB.max().item()), "mean:", float(diffB.mean().item()))
        print("===============================================")

        if os.environ.get("DEBUG_PSEUDO_EXIT", "0") == "1":
            raise SystemExit

# ==============================================================================
    def reset_parameters(self):
        nn.init.kaiming_uniform_(self.weight, a=math.sqrt(5))
        if self.bias is not None:
            fan_in, _ = nn.init._calculate_fan_in_and_fan_out(self.weight)
            bound = 1 / math.sqrt(fan_in)
            nn.init.uniform_(self.bias, -bound, bound)
    @staticmethod
    def take_code_1d(x: torch.Tensor, N: int, order_idx: int = 0) -> torch.Tensor:
        """
        从 serialized_code / serialized_order / serialized_inverse 里取出 shape=(N,) 的那一条。
        兼容 x 是 (N,), (N,M), (M,N) 三种常见格式。
        """
        if x is None:
            raise RuntimeError("take_code_1d got None")

        if x.dim() == 1:
            if x.numel() != N:
                raise RuntimeError(f"1D tensor numel mismatch: numel={x.numel()} vs N={N}")
            return x

        if x.dim() == 2:
            a, b = x.shape
            if a == N:
                return x[:, order_idx]
            if b == N:
                return x[order_idx, :]

        raise RuntimeError(f"Cannot pick 1D: shape={tuple(x.shape)}, N={N}, order_idx={order_idx}")
    def forward(self, point: Point):
        coords = point.grid_coord.long()
        batch  = point.batch.view(-1).long()
    
        # === keep feat aligned with sparse_conv_feat ===
        if hasattr(point, "sparse_conv_feat") and point.sparse_conv_feat is not None:
            sp_feat = point.sparse_conv_feat.features
            if torch.is_tensor(sp_feat) and sp_feat.ndim == 2:
                if (point.feat is None) or (point.feat.shape == sp_feat.shape):
                    point.feat = sp_feat
    
        feat = point.feat
        N, C_in = feat.shape
        K = 27
        device = feat.device
    
        # === pick serialization order index ===
        order_idx = 0
        if hasattr(point, "order"):
            try:
                oi = point.order
                if torch.is_tensor(oi):
                    oi = int(oi.view(-1)[0].item())
                else:
                    oi = int(oi)
                order_idx = oi
            except Exception:
                order_idx = 0
    
        code  = self.take_code_1d(point.serialized_code,    N, order_idx).contiguous()
        order = self.take_code_1d(point.serialized_order,   N, order_idx).long()
        inv   = self.take_code_1d(point.serialized_inverse, N, order_idx).long()
    
        code_sorted = code[order].contiguous()
        coords_s = coords[order]
        feat_s   = feat[order]
        batch_s  = batch[order]
    
        depth = point.serialized_depth
        depth = int(depth.item()) if torch.is_tensor(depth) else int(depth)
    
        # ===== dtype strategy =====
        # matmul 用 AMP dtype（通常 fp16/bf16），累加用 fp32 更稳
        amp_dtype = feat_s.dtype                 # half/bfloat16/float32
        acc_dtype = torch.float32 if amp_dtype in (torch.float16, torch.bfloat16) else amp_dtype
    
        feat_s_acc = feat_s.to(dtype=acc_dtype)  # (N,Cin) 仅一份
        W = self.weight.to(dtype=acc_dtype)      # (27,Cin,Cout) 仅一份
        b = self.bias.to(dtype=acc_dtype) if (self.bias is not None) else None
    
        out = feat_s_acc.new_zeros((N, self.out_channels))  # fp32 accumulator
    
        # window mask
        if self.window_size is not None and self.window_size > 0:
            cur = torch.arange(N, device=device, dtype=torch.long)
        else:
            cur = None
    
        for k in range(K):
            tc = coords_s + self.offsets[k].to(device=device)  # (N,3) int64
            tcode = encode(tc, batch_s, depth=depth, order=self.order).view(-1).contiguous()  # (N,)
    
            idx = torch.searchsorted(code_sorted, tcode)
            idx = idx.clamp_(0, N - 1)
    
            found = (code_sorted[idx] == tcode)  # bool (N,)
            if cur is not None:
                found = found & ((idx - cur).abs() <= self.window_size)
    
            # gather + mask in acc dtype
            xk = feat_s_acc.index_select(0, idx)  # (N,Cin) fp32
            xk.mul_(found.to(dtype=acc_dtype).unsqueeze(1))
    
            # out += xk @ W[k]
            out.addmm_(xk, W[k])
    
        if b is not None:
            out = out + b
    
        # restore order & cast back to original feat dtype (so后续模块保持一致)
        out_feat_sorted = out.to(dtype=amp_dtype)
        point.feat = out_feat_sorted[inv]
        def get_name(suffix):
            return f"{self.stage_key}.{self.block_key}.{suffix}"
        point.feat = save_feature(point.feat, layer_name=get_name("cpe_spconv_out"))
        if hasattr(point, "sparse_conv_feat") and point.sparse_conv_feat is not None:
            try:
                point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)
            except Exception:
                pass
            
        return point

class RPE(torch.nn.Module):
    def __init__(self, patch_size, num_heads):
        super().__init__()
        self.patch_size = patch_size
        self.num_heads = num_heads
        self.pos_bnd = int((4 * patch_size) ** (1 / 3) * 2)
        self.rpe_num = 2 * self.pos_bnd + 1
        self.rpe_table = torch.nn.Parameter(torch.zeros(3 * self.rpe_num, num_heads))
        torch.nn.init.trunc_normal_(self.rpe_table, std=0.02)

    def forward(self, coord):
        idx = (
            coord.clamp(-self.pos_bnd, self.pos_bnd)  # clamp into bnd
            + self.pos_bnd  # relative position to positive index
            + torch.arange(3, device=coord.device) * self.rpe_num  # x, y, z stride
        )
        out = self.rpe_table.index_select(0, idx.reshape(-1))
        out = out.view(idx.shape + (-1,)).sum(3)
        out = out.permute(0, 3, 1, 2)  # (N, K, K, H) -> (N, H, K, K)
        return out

class SerializedAttention(PointModule):
    def __init__(
        self,
        channels,
        num_heads,
        patch_size,
        qkv_bias=True,
        qk_scale=None,
        attn_drop=0.0,
        proj_drop=0.0,
        order_index=0,
        enable_rpe=False,
        enable_flash=True,
        upcast_attention=True,
        upcast_softmax=True,
        stage_key=None,
        block_key=None
    ):
        super().__init__()
        assert channels % num_heads == 0
        self.channels = channels
        self.num_heads = num_heads
        self.scale = qk_scale or (channels // num_heads) ** -0.5
        self.order_index = order_index
        self.upcast_attention = upcast_attention
        self.upcast_softmax = upcast_softmax
        self.enable_rpe = enable_rpe
        self.enable_flash = enable_flash
        if enable_flash:
            assert (
                enable_rpe is False
            ), "Set enable_rpe to False when enable Flash Attention"
            assert (
                upcast_attention is False
            ), "Set upcast_attention to False when enable Flash Attention"
            assert (
                upcast_softmax is False
            ), "Set upcast_softmax to False when enable Flash Attention"
            assert flash_attn is not None, "Make sure flash_attn is installed."
            self.patch_size = patch_size
            self.attn_drop = attn_drop
        else:
            # when disable flash attention, we still don't want to use mask
            # consequently, patch size will auto set to the
            # min number of patch_size_max and number of points
            self.patch_size_max = patch_size
            self.patch_size = 0
            self.attn_drop = torch.nn.Dropout(attn_drop)

        self.qkv = torch.nn.Linear(channels, channels * 3, bias=qkv_bias)
        self.proj = torch.nn.Linear(channels, channels)
        self.proj_drop = torch.nn.Dropout(proj_drop)
        self.softmax = torch.nn.Softmax(dim=-1)
        self.rpe = RPE(patch_size, num_heads) if self.enable_rpe else None
        # --- 存储 key ---
        self.stage_key = stage_key if stage_key is not None else "unknown_stage"
        self.block_key = block_key if block_key is not None else "unknown_block"
        # [新增] 初始化硬件 Softmax 模拟器
        # input_scale=1.0 因为 self.scale 已经在 attention score 计算时乘进去了
        self.hw_softmax = HardwareSoftmax(input_scale=1.0)
    @torch.no_grad()
    def get_rel_pos(self, point, order):
        K = self.patch_size
        rel_pos_key = f"rel_pos_{self.order_index}"
        if rel_pos_key not in point.keys():
            grid_coord = point.grid_coord[order]
            grid_coord = grid_coord.reshape(-1, K, 3)
            point[rel_pos_key] = grid_coord.unsqueeze(2) - grid_coord.unsqueeze(1)
        return point[rel_pos_key]

    @torch.no_grad()
    def get_padding_and_inverse(self, point):
        pad_key = "pad"
        unpad_key = "unpad"
        cu_seqlens_key = "cu_seqlens_key"
        if (
            pad_key not in point.keys()
            or unpad_key not in point.keys()
            or cu_seqlens_key not in point.keys()
        ):
            offset = point.offset
            bincount = offset2bincount(offset)
            bincount_pad = (
                torch.div(
                    bincount + self.patch_size - 1,
                    self.patch_size,
                    rounding_mode="trunc",
                )
                * self.patch_size
            )
            # only pad point when num of points larger than patch_size
            mask_pad = bincount > self.patch_size
            bincount_pad = ~mask_pad * bincount + mask_pad * bincount_pad
            _offset = nn.functional.pad(offset, (1, 0))
            _offset_pad = nn.functional.pad(torch.cumsum(bincount_pad, dim=0), (1, 0))
            pad = torch.arange(_offset_pad[-1], device=offset.device)
            unpad = torch.arange(_offset[-1], device=offset.device)
            cu_seqlens = []
            for i in range(len(offset)):
                unpad[_offset[i] : _offset[i + 1]] += _offset_pad[i] - _offset[i]
                if bincount[i] != bincount_pad[i]:
                    pad[
                        _offset_pad[i + 1]
                        - self.patch_size
                        + (bincount[i] % self.patch_size) : _offset_pad[i + 1]
                    ] = pad[
                        _offset_pad[i + 1]
                        - 2 * self.patch_size
                        + (bincount[i] % self.patch_size) : _offset_pad[i + 1]
                        - self.patch_size
                    ]
                pad[_offset_pad[i] : _offset_pad[i + 1]] -= _offset_pad[i] - _offset[i]
                cu_seqlens.append(
                    torch.arange(
                        _offset_pad[i],
                        _offset_pad[i + 1],
                        step=self.patch_size,
                        dtype=torch.int32,
                        device=offset.device,
                    )
                )
            point[pad_key] = pad
            point[unpad_key] = unpad
            point[cu_seqlens_key] = nn.functional.pad(
                torch.concat(cu_seqlens), (0, 1), value=_offset_pad[-1]
            )
        return point[pad_key], point[unpad_key], point[cu_seqlens_key]

    def forward(self, point):
        if not self.enable_flash:
            self.patch_size = min( #128
                offset2bincount(point.offset).min().tolist(), self.patch_size_max
            )

        H = self.num_heads
        K = self.patch_size
        C = self.channels

        pad, unpad, cu_seqlens = self.get_padding_and_inverse(point)

        order = point.serialized_order[self.order_index][pad]
        inverse = unpad[point.serialized_inverse[self.order_index]]

        def get_name(suffix):
            return f"{self.stage_key}.{self.block_key}.{suffix}"
        # padding and reshape feat and batch for serialized point patch
        qkv = self.qkv(point.feat)[order]
        qkv = save_feature(qkv, layer_name=get_name("attn_qkv_out"))

        if not self.enable_flash:
            # =================================================================================
            # V100 OPTIMIZATION: Use PyTorch SDPA (Scaled Dot Product Attention)
            # Replaces manual (Q @ K.T) which causes OOM on V100 for large patches
            # =================================================================================
            
            # 1. Reshape qkv to separate patches and heads
            # Original qkv: (N_total, 3*C)
            # Target: (N_patches, Patch_Size, 3, Heads, Head_Dim)
            # Note: -1 infers Number of Patches
            qkv_reshaped = qkv.reshape(-1, K, 3, H, C // H)
            
            # 2. Permute to get (3, N_patches, Heads, Patch_Size, Head_Dim)
            # This format (Batch, Head, Seq, Dim) is required by SDPA
            qkv_reshaped = qkv_reshaped.permute(2, 0, 3, 1, 4)
            q, k, v = qkv_reshaped[0], qkv_reshaped[1], qkv_reshaped[2]
            
            # # 3. Ensure contiguous memory for efficient CUDA kernels
            # q = q.contiguous()
            # k = k.contiguous()
            # v = v.contiguous()

            # # 4. Use PyTorch Memory Efficient Attention
            # # On V100, this will use an optimized kernel (like Cutlass) that avoids 
            # # materializing the full N x N attention matrix.
            # feat = F.scaled_dot_product_attention(
            #     q, k, v,
            #     dropout_p=self.attn_drop.p if self.training else 0.0,
            #     scale=self.scale
            # )
            
            # # 5. Reshape back to flat format: (N_patches, Patch_Size, Heads, Head_Dim) -> (Total_Points, C)
            # feat = feat.transpose(1, 2).reshape(-1, C)

            # 上面为原来的版本，下面为替换softmax
            
            # 1. Score Calculation (Q @ K.T)
            # Shape: (Batch_N, Heads, K, K)
            attn_score = (q @ k.transpose(-2, -1)) * self.scale
            
            # (可选) 如果有 RPE，在这里加上
            if self.rpe is not None:
                rel_pos = self.get_rel_pos(point, order).reshape(-1, K, K, 3)
                attn_score = attn_score + self.rpe(rel_pos).permute(0, 3, 1, 2)

            # 2. [Hardware Softmax Simulation]
            # 替换原生的 attn_probs = attn_score.softmax(dim=-1)
            # 输入 attn_score 是浮点数，hw_softmax 内部会模拟定点化、多项式拟合
            attn_probs = self.hw_softmax(attn_score, dim=-1)
            
            # 3. Dropout
            attn_probs = self.attn_drop(attn_probs)
            
            # 4. Weighted Sum (Prob @ V)
            feat = attn_probs @ v
            
            # Reshape back: (Batch*Patch, Patch_Size, Heads, Head_Dim) -> (Total, C)
            feat = feat.transpose(1, 2).reshape(-1, C)

        else:
            feat = flash_attn.flash_attn_varlen_qkvpacked_func(
                qkv.half().reshape(-1, 3, H, C // H),
                cu_seqlens,
                max_seqlen=self.patch_size,
                dropout_p=self.attn_drop if self.training else 0,
                softmax_scale=self.scale,
            ).reshape(-1, C)
            feat = feat.to(qkv.dtype)
        feat = feat[inverse]
        feat = save_feature(feat, layer_name=get_name("attn_unscattered_out"))
        # ffn
        feat = self.proj(feat)
        feat = self.proj_drop(feat)
        feat = save_feature(feat, layer_name=get_name("attn_final_out"))
        point.feat = feat
        return point

class MLP(nn.Module):
    def __init__(
        self,
        in_channels,
        hidden_channels=None,
        out_channels=None,
        act_layer=nn.GELU,
        drop=0.0,
        stage_key=None,
        block_key=None
    ):
        super().__init__()
        out_channels = out_channels or in_channels
        hidden_channels = hidden_channels or in_channels
        self.fc1 = nn.Linear(in_channels, hidden_channels)
        self.act = act_layer()
        self.fc2 = nn.Linear(hidden_channels, out_channels)
        self.drop = nn.Dropout(drop)
        self.stage_key = stage_key
        self.block_key = block_key

    def forward(self, x):
        def get_name(suffix):
            return f"{self.stage_key}.{self.block_key}.{suffix}"
        x = self.fc1(x)
        x = save_feature(x, layer_name=get_name("mlp_fc1_out"))
        x = self.act(x)
        x = save_feature(x, layer_name=get_name("mlp_act_out"))
        x = self.drop(x)
        x = self.fc2(x)
        x = save_feature(x, layer_name=get_name("mlp_fc2_out"))
        x = self.drop(x)
        return x

class Block(PointModule):
    def __init__(
        self,
        channels,
        num_heads,
        patch_size=48,
        mlp_ratio=4.0,
        qkv_bias=True,
        qk_scale=None,
        attn_drop=0.0,
        proj_drop=0.0,
        drop_path=0.0,
        norm_layer=nn.LayerNorm,
        act_layer=nn.GELU,
        pre_norm=True,
        order_index=0,
        cpe_indice_key=None,
        enable_rpe=False,
        enable_flash=True,
        upcast_attention=True,
        upcast_softmax=True,
        stage_idx=-1,
        block_idx=-1
    ):
        super().__init__()
        self.channels = channels
        self.pre_norm = pre_norm
        self.stage_idx = stage_idx
        self.block_idx = block_idx
        USE_PSEUDO = os.environ.get("USE_PSEUDO", "1") == "1"
        if USE_PSEUDO:
            # ==========================================================
            # REPLACEMENT: spconv.SubMConv3d -> PseudoSubMConv3d
            # ==========================================================
            self.cpe = PointSequential(
                PseudoSubMConv3d(
                    channels,
                    channels,
                    kernel_size=3,
                    bias=True,
                    indice_key=cpe_indice_key,
                    order="z", # Assuming Z-order is the base serialization
                    window_size=128, # Set to e.g. 2048 for Hardware Simulation
                    stage_key=f"stage{self.stage_idx}",
                    block_key=f"block{self.block_idx}"
                ),
                nn.Linear(channels, channels),
                norm_layer(channels),
            )
        else:
            self.cpe = PointSequential(
                spconv.SubMConv3d(
                    channels,
                    channels,
                    kernel_size=3,
                    bias=True,
                    indice_key=cpe_indice_key,
                ),
                nn.Linear(channels, channels),
                norm_layer(channels),
            )

        self.norm1 = PointSequential(norm_layer(channels))
        self.attn = SerializedAttention(
            channels=channels,
            patch_size=patch_size,
            num_heads=num_heads,
            qkv_bias=qkv_bias,
            qk_scale=qk_scale,
            attn_drop=attn_drop,
            proj_drop=proj_drop,
            order_index=order_index,
            enable_rpe=enable_rpe,
            enable_flash=enable_flash,
            upcast_attention=upcast_attention,
            upcast_softmax=upcast_softmax,
            stage_key=f"stage{self.stage_idx}",
            block_key=f"block{self.block_idx}"
        )
        self.norm2 = PointSequential(norm_layer(channels))
        self.mlp = PointSequential(
            MLP(
                in_channels=channels,
                hidden_channels=int(channels * mlp_ratio),
                out_channels=channels,
                act_layer=act_layer,
                drop=proj_drop,
                stage_key=f"stage{self.stage_idx}",
                block_key=f"block{self.block_idx}"
            )
        )
        self.drop_path = PointSequential(
            DropPath(drop_path) if drop_path > 0.0 else nn.Identity()
        )

    def forward(self, point: Point):
        # 1. CPE + 残差
        shortcut = point.feat
        point = self.cpe(point)
        point.feat = shortcut + point.feat
        
        # --- 插入点 1 (CPE 块的输出) ---
        cpe_name = f"stage{self.stage_idx}.block{self.block_idx}.after_cpe_res"
        point.feat = save_feature(point.feat, layer_name=cpe_name)
        if "sparse_conv_feat" in point.keys():
            point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)

        # 2. Attention + 残差
        shortcut = point.feat
        if self.pre_norm:
            # --- 插入点 2 (Attn 输入) ---
            norm1_out = self.norm1(point)
            norm1_out.feat = save_feature(norm1_out.feat, layer_name=f"stage{self.stage_idx}.block{self.block_idx}.attn_input")
            attn_out = self.drop_path(self.attn(norm1_out))
        else:
            attn_out = self.drop_path(self.attn(point))

        attn_out.feat = save_feature(attn_out.feat, layer_name=f"stage{self.stage_idx}.block{self.block_idx}.attn_output_raw") # attn(point) 的原始输出
        point.feat = shortcut + attn_out.feat
        
        # --- 插入点 3 (Attn + 残差) ---
        attn_res_name = f"stage{self.stage_idx}.block{self.block_idx}.after_attn_res"
        point.feat = save_feature(point.feat, layer_name=attn_res_name)
        if "sparse_conv_feat" in point.keys():
            point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)

        if not self.pre_norm:
            point = self.norm1(point)
            # (可选) 在 post-norm 后再加一个 hook

        # 3. MLP + 残差
        shortcut = point.feat
        if self.pre_norm:
            # --- 插入点 4 (MLP 输入) ---
            norm2_out = self.norm2(point)
            norm2_out.feat = save_feature(norm2_out.feat, layer_name=f"stage{self.stage_idx}.block{self.block_idx}.mlp_input")
            mlp_out = self.drop_path(self.mlp(norm2_out))
        else:
            mlp_out = self.drop_path(self.mlp(point))

        # (MLP 内部的 hooks 已经保存了 fc1, act, fc2 的输出)
        point.feat = shortcut + mlp_out.feat
        
        # --- 插入点 5 (Block 最终输出) ---
        mlp_res_name = f"stage{self.stage_idx}.block{self.block_idx}.after_mlp_res"
        point.feat = save_feature(point.feat, layer_name=mlp_res_name)
        
        if not self.pre_norm:
            point = self.norm2(point)
        # (可选) 在 post-norm 后再加一个 hook
        
        # 最终同步
        point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)
        return point

class SerializedPooling(PointModule):
    def __init__(
        self,
        in_channels,
        out_channels,
        stride=2,
        norm_layer=None,
        act_layer=None,
        reduce="max",
        shuffle_orders=True,
        traceable=True,  # record parent and cluster
        stage_idx=-1
    ):
        super().__init__()
        self.in_channels = in_channels
        self.out_channels = out_channels

        assert stride == 2 ** (math.ceil(stride) - 1).bit_length()  # 2, 4, 8
        # TODO: add support to grid pool (any stride)
        self.stride = stride
        assert reduce in ["sum", "mean", "min", "max"]
        self.reduce = reduce
        self.shuffle_orders = shuffle_orders
        self.traceable = traceable
        self.stage_idx =  stage_idx  

        self.proj = nn.Linear(in_channels, out_channels)
        if norm_layer is not None:
            self.norm = PointSequential(norm_layer(out_channels))
        if act_layer is not None:
            self.act = PointSequential(act_layer())

    def forward(self, point: Point):
        pooling_depth = (math.ceil(self.stride) - 1).bit_length()
        if pooling_depth > point.serialized_depth:
            pooling_depth = 0
        assert {
            "serialized_code",
            "serialized_order",
            "serialized_inverse",
            "serialized_depth",
        }.issubset(
            point.keys()
        ), "Run point.serialization() point cloud before SerializedPooling"

        code = point.serialized_code >> pooling_depth * 3
        code_, cluster, counts = torch.unique(
            code[0],
            sorted=True,
            return_inverse=True,
            return_counts=True,
        )
        # indices of point sorted by cluster, for torch_scatter.segment_csr
        _, indices = torch.sort(cluster)
        # index pointer for sorted point, for torch_scatter.segment_csr
        idx_ptr = torch.cat([counts.new_zeros(1), torch.cumsum(counts, dim=0)])
        # head_indices of each cluster, for reduce attr e.g. code, batch
        head_indices = indices[idx_ptr[:-1]]
        # generate down code, order, inverse
        code = code[:, head_indices]
        order = torch.argsort(code)
        inverse = torch.zeros_like(order).scatter_(
            dim=1,
            index=order,
            src=torch.arange(0, code.shape[1], device=order.device).repeat(
                code.shape[0], 1
            ),
        )

        if self.shuffle_orders:
            perm = torch.randperm(code.shape[0])
            code = code[perm]
            order = order[perm]
            inverse = inverse[perm]

        # --- 插入点 1: Proj 之前 (聚合之前) ---
        # (注意：self.proj(point.feat) 是在 scatter.segment_csr 内部调用的)
        # 为了捕获 proj 的输出，我们需要先调用它
        feat_projected = self.proj(point.feat)
        feat_projected = save_feature(feat_projected, layer_name=f"stage{self.stage_idx}.pooling_proj_out")
        # collect information
        point_dict = Dict(
            feat=torch_scatter.segment_csr(
                # self.proj(point.feat)[indices], idx_ptr, reduce=self.reduce
                feat_projected[indices], idx_ptr, reduce=self.reduce
            ),
            coord=torch_scatter.segment_csr(
                point.coord[indices], idx_ptr, reduce="mean"
            ),
            grid_coord=point.grid_coord[head_indices] >> pooling_depth,
            serialized_code=code,
            serialized_order=order,
            serialized_inverse=inverse,
            serialized_depth=point.serialized_depth - pooling_depth,
            batch=point.batch[head_indices],
        )
        # --- 插入点 2: 聚合之后 (norm 之前) ---
        point_dict.feat = save_feature(point_dict.feat, layer_name=f"stage{self.stage_idx}.pooling_aggregated_feat")

        if "condition" in point.keys():
            point_dict["condition"] = point.condition
        if "context" in point.keys():
            point_dict["context"] = point.context

        if self.traceable:
            point_dict["pooling_inverse"] = cluster
            point_dict["pooling_parent"] = point
        point = Point(point_dict)
        if self.norm is not None:
            point = self.norm(point)
        if self.act is not None:
            point = self.act(point)
        # --- 插入点 3: 模块最终输出 ---
        point.feat = save_feature(point.feat, layer_name=f"stage{self.stage_idx}.pooling_final_out")

        point.sparsify()
        # 确保同步
        if "sparse_conv_feat" in point.keys():
            point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)
        return point

class SerializedUnpooling(PointModule):
    def __init__(
        self,
        in_channels,
        skip_channels,
        out_channels,
        norm_layer=None,
        act_layer=None,
        traceable=False,  # record parent and cluster
        stage_idx=-1
    ):
        super().__init__()
        self.stage_idx = stage_idx # --- 存储索引 ---
        self.proj = PointSequential(nn.Linear(in_channels, out_channels))
        self.proj_skip = PointSequential(nn.Linear(skip_channels, out_channels))

        if norm_layer is not None:
            self.proj.add(norm_layer(out_channels))
            self.proj_skip.add(norm_layer(out_channels))

        if act_layer is not None:
            self.proj.add(act_layer())
            self.proj_skip.add(act_layer())

        self.traceable = traceable

    def forward(self, point):
        assert "pooling_parent" in point.keys()
        assert "pooling_inverse" in point.keys()
        parent = point.pop("pooling_parent")
        inverse = point.pop("pooling_inverse")
        # --- 插入点 1: 上采样分支 (proj 之后) ---
        point = self.proj(point)
        point.feat = save_feature(point.feat, layer_name=f"dec{self.stage_idx}.unpooling_proj_out")

        # --- 插入点 2: 跳跃连接分支 (proj_skip 之后) ---
        parent = self.proj_skip(parent)
        parent.feat = save_feature(parent.feat, layer_name=f"dec{self.stage_idx}.unpooling_skip_out")

        parent.feat = parent.feat + point.feat[inverse] # 特征融合

        # --- 插入点 3: 融合之后 (模块最终输出) ---
        unpool_name = f"dec{self.stage_idx}.unpooling_fused_out"
        parent.feat = save_feature(parent.feat, layer_name=unpool_name)


        if self.traceable:
            parent["unpooling_parent"] = point
        return parent

class Embedding(PointModule):
    def __init__(
        self,
        in_channels,
        embed_channels,
        norm_layer=None,
        act_layer=None,
    ):
        super().__init__()
        self.in_channels = in_channels
        self.embed_channels = embed_channels

        # TODO: check remove spconv
        self.stem = PointSequential(
            conv=spconv.SubMConv3d(
                in_channels,
                embed_channels,
                kernel_size=5,
                # kernel_size=3,
                padding=1,
                bias=False,
                indice_key="stem",
            )
        )
        if norm_layer is not None:
            self.stem.add(norm_layer(embed_channels), name="norm")
        if act_layer is not None:
            self.stem.add(act_layer(), name="act")

    def forward(self, point: Point):
        # with CUDATimer("Embedding_stem"):
        #     point = self.stem(point)
        point = self.stem(point)
        point.feat = save_feature(point.feat, layer_name="embedding_output")
        # 确保稀疏特征同步
        if "sparse_conv_feat" in point.keys():
            point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)
        return point

@MODELS.register_module("ptv3_pseudo_quant_hardware")
class PointTransformerV3(PointModule):
    def __init__(
        self,
        in_channels=6,
        order=("z",),
        stride=(2, 2, 2, 2),
        enc_depths=(2, 2, 2, 6, 2),
        enc_channels=(32, 64, 128, 256, 512),
        enc_num_head=(2, 4, 8, 16, 32),
        enc_patch_size=(128, 128, 128, 128, 128),
        dec_depths=(2, 2, 2, 2),
        dec_channels=(64, 64, 128, 256),
        dec_num_head=(4, 4, 8, 16),
        dec_patch_size=(128, 128, 128, 128),
        mlp_ratio=4,
        qkv_bias=True,
        qk_scale=None,
        attn_drop=0.0,
        proj_drop=0.0,
        drop_path=0.3,
        pre_norm=True,
        shuffle_orders=False,
        enable_rpe=False,
        enable_flash=False,
        upcast_attention=False,
        upcast_softmax=False,
        cls_mode=False,
        pdnorm_bn=False,
        pdnorm_ln=False,
        pdnorm_decouple=True,
        pdnorm_adaptive=False,
        pdnorm_affine=True,
        pdnorm_conditions=("ScanNet", "S3DIS", "Structured3D"),
    ):
        super().__init__()
        self.num_stages = len(enc_depths)
        self.order = [order] if isinstance(order, str) else order
        self.cls_mode = cls_mode
        self.shuffle_orders = shuffle_orders

        assert self.num_stages == len(stride) + 1
        assert self.num_stages == len(enc_depths)
        assert self.num_stages == len(enc_channels)
        assert self.num_stages == len(enc_num_head)
        assert self.num_stages == len(enc_patch_size)
        assert self.cls_mode or self.num_stages == len(dec_depths) + 1
        assert self.cls_mode or self.num_stages == len(dec_channels) + 1
        assert self.cls_mode or self.num_stages == len(dec_num_head) + 1
        assert self.cls_mode or self.num_stages == len(dec_patch_size) + 1

        # norm layers
        if pdnorm_bn:
            bn_layer = partial(
                PDNorm,
                norm_layer=partial(
                    nn.BatchNorm1d, eps=1e-3, momentum=0.01, affine=pdnorm_affine
                ),
                conditions=pdnorm_conditions,
                decouple=pdnorm_decouple,
                adaptive=pdnorm_adaptive,
            )
        else:
            bn_layer = partial(nn.BatchNorm1d, eps=1e-3, momentum=0.01)
        if pdnorm_ln:
            ln_layer = partial(
                PDNorm,
                norm_layer=partial(nn.LayerNorm, elementwise_affine=pdnorm_affine),
                conditions=pdnorm_conditions,
                decouple=pdnorm_decouple,
                adaptive=pdnorm_adaptive,
            )
        else:
            # ln_layer = nn.LayerNorm
            #change ln to Tanh
            ln_layer = DyT

        # activation layers
        # act_layer = nn.GELU
        act_layer = partial(HardwareGELU, input_scale=1.0)

        self.embedding = Embedding(
            in_channels=in_channels,
            embed_channels=enc_channels[0],
            norm_layer=bn_layer,
            act_layer=act_layer,
        )

        # encoder
        enc_drop_path = [
            x.item() for x in torch.linspace(0, drop_path, sum(enc_depths))
        ]
        self.enc = PointSequential()
        for s in range(self.num_stages):
            enc_drop_path_ = enc_drop_path[
                sum(enc_depths[:s]) : sum(enc_depths[: s + 1])
            ]
            enc = PointSequential()
            if s > 0:
                enc.add(
                    SerializedPooling(
                        in_channels=enc_channels[s - 1],
                        out_channels=enc_channels[s],
                        stride=stride[s - 1],
                        norm_layer=bn_layer,
                        act_layer=act_layer,
                        stage_idx=s
                    ),
                    name="down",
                )
            for i in range(enc_depths[s]):
                enc.add(
                    Block(
                        channels=enc_channels[s],
                        num_heads=enc_num_head[s],
                        patch_size=enc_patch_size[s],
                        mlp_ratio=mlp_ratio,
                        qkv_bias=qkv_bias,
                        qk_scale=qk_scale,
                        attn_drop=attn_drop,
                        proj_drop=proj_drop,
                        drop_path=enc_drop_path_[i],
                        norm_layer=ln_layer,
                        act_layer=act_layer,
                        pre_norm=pre_norm,
                        order_index=i % len(self.order),
                        cpe_indice_key=f"stage{s}",
                        enable_rpe=enable_rpe,
                        enable_flash=enable_flash,
                        upcast_attention=upcast_attention,
                        upcast_softmax=upcast_softmax,
                        stage_idx=s,
                        block_idx=i
                    ),
                    name=f"block{i}",
                )
            if len(enc) != 0:
                self.enc.add(module=enc, name=f"enc{s}")

        # decoder
        if not self.cls_mode:
            dec_drop_path = [
                x.item() for x in torch.linspace(0, drop_path, sum(dec_depths))
            ]
            self.dec = PointSequential()
            dec_channels = list(dec_channels) + [enc_channels[-1]]
            for s in reversed(range(self.num_stages - 1)):
                dec_drop_path_ = dec_drop_path[
                    sum(dec_depths[:s]) : sum(dec_depths[: s + 1])
                ]
                dec_drop_path_.reverse()
                dec = PointSequential()
                dec.add(
                    SerializedUnpooling(
                        in_channels=dec_channels[s + 1],
                        skip_channels=enc_channels[s],
                        out_channels=dec_channels[s],
                        norm_layer=bn_layer,
                        act_layer=act_layer,
                        stage_idx=s
                    ),
                    name="up",
                )
                for i in range(dec_depths[s]):
                    dec.add(
                        Block(
                            channels=dec_channels[s],
                            num_heads=dec_num_head[s],
                            patch_size=dec_patch_size[s],
                            mlp_ratio=mlp_ratio,
                            qkv_bias=qkv_bias,
                            qk_scale=qk_scale,
                            attn_drop=attn_drop,
                            proj_drop=proj_drop,
                            drop_path=dec_drop_path_[i],
                            norm_layer=ln_layer,
                            act_layer=act_layer,
                            pre_norm=pre_norm,
                            order_index=i % len(self.order),
                            cpe_indice_key=f"stage{s}",
                            enable_rpe=enable_rpe,
                            enable_flash=enable_flash,
                            upcast_attention=upcast_attention,
                            upcast_softmax=upcast_softmax,
                            stage_idx=f"dec{s}", # 命名为 "dec"
                            block_idx=i
                        ),
                        name=f"block{i}",
                    )
                self.dec.add(module=dec, name=f"dec{s}")

    def forward(self, data_dict):
        point = Point(data_dict)
        point.serialization(order=self.order, shuffle_orders=self.shuffle_orders)
        point.sparsify()

        point = self.embedding(point)
        point = self.enc(point)
        if not self.cls_mode:
            point = self.dec(point)
        # else:
        #     point.feat = torch_scatter.segment_csr(
        #         src=point.feat,
        #         indptr=nn.functional.pad(point.offset, (1, 0)),
        #         reduce="mean",
        #     )
        point.feat = save_feature(point.feat, layer_name="backbone_output")
        if "sparse_conv_feat" in point.keys():
            point.sparse_conv_feat = point.sparse_conv_feat.replace_feature(point.feat)
        return point

class HardwareSoftmax(nn.Module):
    def __init__(self, input_scale=1.0):
        super().__init__()
        self.input_scale = input_scale
        # Log2(e) 约为 1.442695
        self.log2e = 1.442695
        
        # 二阶多项式系数 (y = ax^2 + bx + c)
        self.a = 0.3585
        self.b = 0.9696
        self.c = 1.0000

    def polynomial_2pow(self, p):
        # 硬件优化写法: (a*p + b)*p + c
        return (self.a * p + self.b) * p + self.c

    def hardware_reciprocal(self, S):
        """
        [关键修改] 模拟硬件 LZD + 8-bit LUT 求倒数
        """
        # 1. 避免除 0 (硬件上会有极小值保护)
        S = S + 1e-6
        
        # 2. LZD (Leading Zero Detection) -> 获取指数 Exponent
        # floor(log2(S))
        msb = torch.floor(torch.log2(S))
        
        # 3. 归一化 (Shift) -> 获取尾数 Mantissa [1.0, 2.0)
        scale = 2.0 ** msb
        mantissa = S / scale
        
        # 4. 模拟 8-bit LUT 查表
        # 将 [1.0, 2.0) 区间量化为 256 份
        LUT_BITS = 8
        lut_steps = 2 ** LUT_BITS # 256
        
        # Quantize Mantissa: mapping [1.0, 2.0) to discrete steps
        # floor((m - 1) * 256) / 256 + 1
        mantissa_q = torch.floor((mantissa - 1.0) * lut_steps) / lut_steps + 1.0
        
        # 查表得到 1/M_q (这一步是理想查表)
        inv_mantissa = 1.0 / mantissa_q
        
        # 5. 反归一化 (Shift Back)
        # 1/S ~ (1/M) * 2^(-E)
        inv_S = inv_mantissa * (1.0 / scale)
        
        return inv_S

    def forward(self, x, dim=-1, layer_name="softmax"):
        # --- 步骤 1: 减去最大值 (防溢出) ---
        x_max = x.max(dim=dim, keepdim=True)[0]
        x_shifted = x - x_max 
        
        # --- 步骤 2: 转换到底数为2的对数域 ---
        y = x_shifted * self.input_scale * self.log2e
        
        # --- 步骤 3: 整数/小数分离 ---
        z = torch.floor(y)
        p = y - z
        
        # --- 步骤 4: 多项式拟合 2^p ---
        p = torch.clamp(p, 0.0, 1.0) 
        exp_p = self.polynomial_2pow(p)
        
        # --- 步骤 5: 移位计算 2^z ---
        exp_z = torch.pow(2.0, z)
        
        # --- 步骤 6: 合成非归一化概率 ---
        exp_val = exp_p * exp_z
        
        # --- 步骤 7: 求和 ---
        sum_exp = exp_val.sum(dim=dim, keepdim=True)
        
        # --- 步骤 8: 硬件倒数乘法 (替换 FP32 除法) ---
        # 之前是 out = exp_val / sum_exp
        # 现在改为模拟硬件查表误差
        inv_sum = self.hardware_reciprocal(sum_exp)
        out = exp_val * inv_sum
        
        return out

class HardwareGELU(nn.Module):
    def __init__(self, input_scale=None, bit_width=8):
        super().__init__()
        self.input_scale = input_scale
        self.bit_width = bit_width
        # 根据统计结果，[-3, 3] 覆盖了 100% 数据
        self.bound = 3.0 
        self.lut_bins = 256 # 8-bit LUT

    def forward(self, x, layer_name="gelu"):
        # 1. 恢复/保持真实尺度
        if self.input_scale is not None:
            x_real = x * self.input_scale
        else:
            x_real = x 

        # 2. 模拟硬件 LUT 查表误差
        # 只有在 [-3, 3] 范围内才查表，且输入会被量化到 LUT 的 grid 上
        
        mask_pos = (x_real > self.bound)
        mask_neg = (x_real < -self.bound)
        mask_lut = ~(mask_pos | mask_neg) # In range [-3, 3]

        out = torch.zeros_like(x)
        
        # A区 (>3): 线性输出 (y=x)
        out[mask_pos] = x[mask_pos]
        
        # B区 (<-3): 归零 (y=0)
        out[mask_neg] = 0
        
        # C区 (LUT): 量化输入 -> 查表
        # Step size = Range / Bins = 6.0 / 256 = 0.0234
        step = (2 * self.bound) / self.lut_bins
        
        # Quantize Input: floor((x - min) / step) * step + min
        x_lut_in = x_real[mask_lut]
        x_lut_idx = torch.floor((x_lut_in - (-self.bound)) / step)
        x_lut_quantized = x_lut_idx * step + (-self.bound)
        
        # 查表 (用 gelu 函数模拟表内存储的 ideal 值)
        out[mask_lut] = F.gelu(x_lut_quantized)
        
        return out

    def set_scale(self, scale):
        self.input_scale = scale

class HardwareTanh(nn.Module):
    def __init__(self, input_scale=1.0, bit_width=8):
        super().__init__()
        self.input_scale = input_scale
        # 根据 DyT 统计，使用 [-4, 4] 比较安全
        self.bound = 4.0 
        self.lut_bins = 256 # 8-bit LUT

    def forward(self, x, layer_name="tanh"):
        if self.input_scale is not None:
            x_real = x * self.input_scale
        else:
            x_real = x

        mask_pos = (x_real > self.bound)
        mask_neg = (x_real < -self.bound)
        mask_lut = ~(mask_pos | mask_neg)

        out = torch.zeros_like(x)
        
        # 饱和区
        out[mask_pos] = 1.0 
        out[mask_neg] = -1.0
        
        # LUT区: 量化输入 -> 查表
        step = (2 * self.bound) / self.lut_bins
        
        x_lut_in = x_real[mask_lut]
        x_lut_idx = torch.floor((x_lut_in - (-self.bound)) / step)
        x_lut_quantized = x_lut_idx * step + (-self.bound)
        
        out[mask_lut] = torch.tanh(x_lut_quantized)
        
        return out

class DyT(nn.Module):
    def __init__(self, num_features, alpha_init_value=0.5):
        super().__init__()
        self.alpha = nn.Parameter(torch.ones(1) * alpha_init_value)
        self.weight = nn.Parameter(torch.ones(num_features))
        self.bias = nn.Parameter(torch.zeros(num_features))
        
        # 硬件化 Tanh
        self.act = HardwareTanh(input_scale=1.0) 

    def forward(self, x, layer_name="dyt"):
        # 1. Alpha Scaling
        x = x * self.alpha
        
        # 2. Hardware Tanh (Simulated LUT)
        x = self.act(x, layer_name=f"{layer_name}.act")
        
        # 3. Channel-wise Affine
        x = x * self.weight + self.bias
        
        return x