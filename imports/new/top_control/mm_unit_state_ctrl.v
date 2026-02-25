`timescale 1ns / 1ps

//`default_nettype none

module mm_unit_state_ctrl #(
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter NUM_PATCH_GROUP    = 'd7,  // 49/7     max_patch/tile_patch
    parameter NUM_ICHL_GROUP     = 'd192, // 3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP     = 'd96,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_HEAD           = 'd24,
    parameter BW                 = 'd8
)(
    input wire                                   clk,
    input wire                                   rstn,

    input wire [1:0]                             stage_state_i,
    input wire [2:0]                             block_state_i,

    input wire                                   block_compute_allowed_i,
    input wire                                   merge_compute_allowed_i,
    input wire [1:0]                             mm_compute_state_i, //1:swin block   2:merging    
    input wire                                   s_buffer_allowed_i,//from s_buffer
    input wire                                   accu_cmp_pre_i,
    input wire                                   accu_cmp_i,//from matmul core(one output tile compute over)

    input wire [$clog2(NUM_PATCH_GROUP)-1:0]     num_patch_group_i,//1 group have 7 patches 
    input wire [$clog2(NUM_ICHL_GROUP)-1:0]      num_ichl_group_i,//1 group have 16 ichal
    input wire [$clog2(NUM_OCHL_GROUP)-1:0]      num_ochl_group_i,//1 group have 32 ochal  
    input wire [$clog2(NUM_HEAD)-1:0]            num_head_i,

    input wire                                   v_reshape_cmp_i,
    input wire                                   reshape_state_fifo_pop_i,

    output wire [4-1:0]                          mm_state_o,
    //matmul unit
    output wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichal_group_o,
    output wire [$clog2(NUM_OCHL_GROUP)-1:0]     num_ochal_group_o,
    output wire [2:0]                            input_rd_select_o,
    output wire [2:0]                            weight_rd_select_o,
    output wire [2:0]                            bias_rd_select_o,
    output wire                                  input_buffer_clear_o,
    output wire                                  weight_buffer_clear_o,
    output wire                                  bias_buffer_clear_o,
    output wire                                  input_buffer_pop_valid_o,
    output wire                                  weight_buffer_pop_valid_o,
    output wire                                  bias_buffer_pop_valid_o,  
    output wire                                  bias_or_not_o,
    output wire                                  qkv_compute_cmp_o,
    output wire                                  weight_buffer_rd_cmp_o,
    output wire                                  bias_buffer_rd_cmp_o,

    output wire [3:0]                            mm_result_trunc_point_pos_o,
    output wire [2:0]                            mm_bias_point_offset_o,
    //reshape unit
    output wire                                  reshape_state_fifo_empty_o,
    output wire [3:0]                            reshape_state_o,
    // output wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichal_group_to_ru_o,
    output wire [$clog2(NUM_OCHL_GROUP)-1:0]     num_ochal_group_to_ru_o,
    output wire                                  d_one_head_compute_cmp_o,
    output wire                                  m_compute_cmp_o,
    output wire                                  o_compute_cmp_o,
    output wire                                  res_buffer_wt_block_allowed_o
);

localparam RESHAPE_FIFO_DEPTH = 'd10;

localparam STATE_IDLE     = 'd0;
localparam COMPUTE_K      = 'd1;
localparam COMPUTE_Q      = 'd2;
localparam COMPUTE_V      = 'd3;
localparam COMPUTE_A      = 'd4;
localparam COMPUTE_D      = 'd5;
localparam COMPUTE_E      = 'd6;
localparam COMPUTE_H      = 'd7;
localparam COMPUTE_M      = 'd8;
localparam COMPUTE_O      = 'd9;
localparam COMPUTE_WAIT   = 'd10;

reg [4-1:0]  current_state;
reg [4-1:0]  next_state;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        current_state <= STATE_IDLE;
    end
    else begin
        current_state <= next_state;
    end
end

assign mm_state_o = current_state;

wire k_compute_cmp;  //算完一个head
wire q_compute_cmp;  //算完一个head
wire v_compute_cmp;  //算完一个head
wire a_compute_cmp;  //算完一个patch的所有输出通道
wire d_compute_cmp;  //算完一个head
wire e_compute_cmp;  //算完一个patch的所有输出通道
wire h_compute_cmp;  //算完一个patch的所有输出通道
wire m_compute_cmp;  //算完一个patch的所有输出通道
wire o_compute_cmp;  //算完一个patch的所有输出通道

assign d_one_head_compute_cmp_o = d_compute_cmp;

// wire k_compute_last_patch; //算完一个head的前一拍
// wire q_compute_last_patch;
// wire v_compute_last_patch;
// wire a_compute_last_ochal;
// wire d_compute_last_patch;
// wire e_compute_last_ochal;
// wire h_compute_last_ochal;
// wire m_compute_last_ochal;
// wire o_compute_last_ochal;

wire k_all_head_compute_cmp;
wire v_all_head_compute_cmp;
wire a_all_head_compute_cmp;
wire a_all_patch_compute_cmp;  //所有patch都计算完(算完一个head)
wire d_all_head_compute_cmp;
wire e_all_patch_compute_cmp;
wire h_all_patch_compute_cmp;
wire m_all_patch_compute_cmp;
wire o_all_patch_compute_cmp;

assign m_compute_cmp_o = m_all_patch_compute_cmp;
assign o_compute_cmp_o = o_all_patch_compute_cmp;

reg wait_sm_result;

reg d_all_head_compute_cmp_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        d_all_head_compute_cmp_d1 <= 1'b0;
    end
    else begin
        d_all_head_compute_cmp_d1 <= d_all_head_compute_cmp;
    end
end

reg compute_start_allow;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        compute_start_allow <= 1'b0;
    end
    else if(block_compute_allowed_i)begin
        compute_start_allow <= 1'b1;
    end
    else if(qkv_compute_cmp_o)begin
        compute_start_allow <= 1'b0;
    end
end

reg merge_start_allow;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        merge_start_allow <= 1'b0;
    end
    else if(merge_compute_allowed_i)begin
        merge_start_allow <= 1'b1;
    end
    else if(o_compute_cmp_o)begin
        merge_start_allow <= 1'b0;
    end
end

always @( *) begin
    case (current_state)
        STATE_IDLE:begin
            case (mm_compute_state_i)
                'd1: if(compute_start_allow) next_state = COMPUTE_K; else next_state = current_state;
                'd2: if(merge_start_allow) next_state = COMPUTE_O; else next_state = current_state;
                default next_state = current_state;
            endcase
        end     
        COMPUTE_K:begin
            if(k_compute_cmp)  next_state = COMPUTE_Q;  else  next_state = current_state;
        end 
        COMPUTE_Q:begin
            if(q_compute_cmp)begin
                if(s_buffer_allowed_i) next_state = COMPUTE_D;  else  next_state = COMPUTE_V;
            end
            else next_state = current_state;
        end
        COMPUTE_V:begin
            if(v_compute_cmp)  next_state = COMPUTE_WAIT;  else  next_state = current_state;
        end 
        COMPUTE_A:begin
            if(a_all_patch_compute_cmp)begin
                if(a_all_head_compute_cmp)  next_state = COMPUTE_WAIT;  else  next_state = COMPUTE_K;
            end
            else next_state = current_state;
        end
        COMPUTE_WAIT:begin
            if(wait_sm_result&&s_buffer_allowed_i)  next_state = COMPUTE_D; 
            else if(v_reshape_cmp_i)  next_state = COMPUTE_A;
            else if(d_all_head_compute_cmp_d1) next_state = COMPUTE_E;
            else next_state = current_state;
        end
        COMPUTE_D:begin
            if(d_all_head_compute_cmp)begin
                next_state = COMPUTE_WAIT;
            end
            else if(d_compute_cmp)begin
                if(k_all_head_compute_cmp)  next_state = COMPUTE_D;  else  next_state = COMPUTE_V;
            end
            else  next_state = current_state;
        end 
        COMPUTE_E:begin
            if(e_all_patch_compute_cmp)  next_state = COMPUTE_H;  else  next_state = current_state;
        end 
        COMPUTE_H:begin
            if(h_all_patch_compute_cmp)  next_state = COMPUTE_M;  else  next_state = current_state;
        end 
        COMPUTE_M:begin
            if(m_all_patch_compute_cmp)  next_state = STATE_IDLE;  else  next_state = current_state;
        end 
        COMPUTE_O:begin
            if(o_all_patch_compute_cmp)  next_state = COMPUTE_K;  else  next_state = current_state;
        end 
        default: next_state = current_state;
    endcase
end

//KQVD 的矩阵乘法输出都是49*32（7个7*32）
reg [$clog2(NUM_PATCH):0]      kqvd_computed_patch;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        kqvd_computed_patch <= 'd0;
    end
    else begin
        case (current_state)
            COMPUTE_K:begin
                if(k_compute_cmp)  kqvd_computed_patch <= 'd0;
                else if(accu_cmp_pre_i) kqvd_computed_patch <= kqvd_computed_patch + 1'b1;
            end
            COMPUTE_Q:begin
                if(q_compute_cmp)  kqvd_computed_patch <= 'd0;
                else if(accu_cmp_pre_i) kqvd_computed_patch <= kqvd_computed_patch + 1'b1;
            end
            COMPUTE_V:begin
                if(v_compute_cmp)  kqvd_computed_patch <= 'd0;
                else if(accu_cmp_pre_i) kqvd_computed_patch <= kqvd_computed_patch + 1'b1;
            end
            COMPUTE_D:begin
                if(d_compute_cmp)  kqvd_computed_patch <= 'd0;
                else if(accu_cmp_pre_i) kqvd_computed_patch <= kqvd_computed_patch + 1'b1;
            end
            default: kqvd_computed_patch <= 'd0;
        endcase
    end
end

assign k_compute_cmp = ((current_state==COMPUTE_K)&&accu_cmp_pre_i&&((kqvd_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign q_compute_cmp = ((current_state==COMPUTE_Q)&&accu_cmp_pre_i&&((kqvd_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign v_compute_cmp = ((current_state==COMPUTE_V)&&accu_cmp_pre_i&&((kqvd_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign d_compute_cmp = ((current_state==COMPUTE_D)&&accu_cmp_pre_i&&((kqvd_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;

reg [$clog2(NUM_HEAD)-1:0]     k_computed_head;
reg [$clog2(NUM_HEAD)-1:0]     v_computed_head;
reg [$clog2(NUM_HEAD)-1:0]     a_computed_head;
reg [$clog2(NUM_HEAD)-1:0]     d_computed_head;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        k_computed_head <= 'd0;
    end
    else begin
        case (current_state)
            STATE_IDLE: k_computed_head <= 'd0;
            COMPUTE_K:begin
                if(k_all_head_compute_cmp) k_computed_head <= 'd0;
                else if(k_compute_cmp) k_computed_head <= k_computed_head + 1'b1;
            end
        endcase
    end
end
assign k_all_head_compute_cmp = (k_compute_cmp&&((k_computed_head+1'b1)==num_head_i))? 1'b1:1'b0;

reg res_buffer_wt_block_allowed;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        res_buffer_wt_block_allowed <= 1'b0;
    end
    else if((current_state==COMPUTE_K)&&(k_computed_head=='d2))begin    //修改
        res_buffer_wt_block_allowed <= 1'b1;
    end
    else begin
        res_buffer_wt_block_allowed <= 1'b0;
    end
end
assign res_buffer_wt_block_allowed_o = res_buffer_wt_block_allowed;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        v_computed_head <= 'd0;
    end
    else begin
        case (current_state)
            STATE_IDLE: v_computed_head <= 'd0;
            COMPUTE_V:begin
                if(v_all_head_compute_cmp) v_computed_head <= 'd0;
                else if(v_compute_cmp) v_computed_head <= v_computed_head + 1'b1;
            end
        endcase
    end
end
assign v_all_head_compute_cmp = (v_compute_cmp&&((v_computed_head+1'b1)==num_head_i))? 1'b1:1'b0;

assign qkv_compute_cmp_o = v_all_head_compute_cmp;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        a_computed_head <= 'd0;
    end
    else begin
        case (current_state)
            STATE_IDLE: a_computed_head <= 'd0;
            COMPUTE_A:begin
                if(a_all_head_compute_cmp) a_computed_head <= 'd0;
                else if(a_all_patch_compute_cmp) a_computed_head <= a_computed_head + 1'b1;
            end
        endcase
    end
end
assign a_all_head_compute_cmp = (a_all_patch_compute_cmp&&((a_computed_head+1'b1)==num_head_i))? 1'b1:1'b0;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        wait_sm_result <= 1'b0;
    end
    else if(a_all_head_compute_cmp)begin
        wait_sm_result <= 1'b1;
    end
    else if(s_buffer_allowed_i)begin
        wait_sm_result <= 1'b0;
    end
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        d_computed_head <= 'd0;
    end
    else begin
        case (current_state)
            STATE_IDLE: d_computed_head <= 'd0;
            COMPUTE_D:begin
                if(d_all_head_compute_cmp) d_computed_head <= 'd0;
                else if(d_compute_cmp) d_computed_head <= d_computed_head + 1'b1;
            end
        endcase
    end
end
assign d_all_head_compute_cmp = (d_compute_cmp&&((d_computed_head+1'b1)==num_head_i))? 1'b1:1'b0;

reg [$clog2(NUM_OCHL_GROUP)-1:0]          aehmo_computed_ochal;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        aehmo_computed_ochal <= 'd0;
    end
    else begin
        case (current_state)
            COMPUTE_A:begin
                if(a_compute_cmp)  aehmo_computed_ochal <= 'd0;
                else if(accu_cmp_pre_i) aehmo_computed_ochal <= aehmo_computed_ochal + 1'b1;
            end
            COMPUTE_E:begin
                if(e_compute_cmp)  aehmo_computed_ochal <= 'd0;
                else if(accu_cmp_pre_i) aehmo_computed_ochal <= aehmo_computed_ochal + 1'b1;
            end
            COMPUTE_H:begin
                if(h_compute_cmp)  aehmo_computed_ochal <= 'd0;
                else if(accu_cmp_pre_i) aehmo_computed_ochal <= aehmo_computed_ochal + 1'b1;
            end
            COMPUTE_M:begin
                if(m_compute_cmp)  aehmo_computed_ochal <= 'd0;
                else if(accu_cmp_pre_i) aehmo_computed_ochal <= aehmo_computed_ochal + 1'b1;
            end
            COMPUTE_O:begin
                if(o_compute_cmp)  aehmo_computed_ochal <= 'd0;
                else if(accu_cmp_pre_i) aehmo_computed_ochal <= aehmo_computed_ochal + 1'b1;
            end
            default: aehmo_computed_ochal <= 'd0;
        endcase
    end
end

//四个阶段的输出通道分别是96/192/384/768
assign a_compute_cmp = ((current_state==COMPUTE_A)&&accu_cmp_pre_i&&((aehmo_computed_ochal+1'b1)=='d2))? 1'b1:1'b0;
assign e_compute_cmp = ((current_state==COMPUTE_E)&&accu_cmp_pre_i&&((aehmo_computed_ochal+1'b1)==num_ochl_group_i))? 1'b1:1'b0;
assign h_compute_cmp = ((current_state==COMPUTE_H)&&accu_cmp_pre_i&&((aehmo_computed_ochal+1'b1)==num_ochl_group_i<<1))? 1'b1:1'b0;
assign m_compute_cmp = ((current_state==COMPUTE_M)&&accu_cmp_pre_i&&((aehmo_computed_ochal+1'b1)==num_ochl_group_i))? 1'b1:1'b0;
assign o_compute_cmp = ((current_state==COMPUTE_O)&&accu_cmp_pre_i&&((aehmo_computed_ochal+1'b1)==num_ochl_group_i))? 1'b1:1'b0;

reg [$clog2(NUM_PATCH_GROUP)-1:0]    aehmo_computed_patch;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        aehmo_computed_patch <= 'd0;
    end
    else begin
        case (current_state)
            STATE_IDLE:begin
                aehmo_computed_patch <= 'd0;
            end
            COMPUTE_A:begin
                if(a_all_patch_compute_cmp)  aehmo_computed_patch <= 'd0;
                else if(a_compute_cmp) aehmo_computed_patch <= aehmo_computed_patch + 1'b1;
            end
            COMPUTE_E:begin
                if(e_all_patch_compute_cmp)  aehmo_computed_patch <= 'd0;
                else if(e_compute_cmp) aehmo_computed_patch <= aehmo_computed_patch + 1'b1;
            end
            COMPUTE_H:begin
                if(h_all_patch_compute_cmp)  aehmo_computed_patch <= 'd0;
                else if(h_compute_cmp) aehmo_computed_patch <= aehmo_computed_patch + 1'b1;
            end
            COMPUTE_M:begin
                if(m_all_patch_compute_cmp)  aehmo_computed_patch <= 'd0;
                else if(m_compute_cmp) aehmo_computed_patch <= aehmo_computed_patch + 1'b1;
            end
            COMPUTE_O:begin
                if(o_all_patch_compute_cmp)  aehmo_computed_patch <= 'd0;
                else if(o_compute_cmp) aehmo_computed_patch <= aehmo_computed_patch + 1'b1;
            end
        endcase
    end
end

assign a_all_patch_compute_cmp = ((current_state==COMPUTE_A)&&a_compute_cmp&&((aehmo_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign e_all_patch_compute_cmp = ((current_state==COMPUTE_E)&&e_compute_cmp&&((aehmo_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign h_all_patch_compute_cmp = ((current_state==COMPUTE_H)&&h_compute_cmp&&((aehmo_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign m_all_patch_compute_cmp = ((current_state==COMPUTE_M)&&m_compute_cmp&&((aehmo_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;
assign o_all_patch_compute_cmp = ((current_state==COMPUTE_O)&&o_compute_cmp&&((aehmo_computed_patch+1'b1)==num_patch_group_i))? 1'b1:1'b0;

//input buffer cluster
localparam READ_NULL  = 'd0;
localparam READ_INPUT = 'd1;
localparam READ_QUERY = 'd2;
localparam READ_SCORE = 'd3;
localparam READ_D     = 'd4;
localparam READ_L     = 'd5;
localparam READ_E     = 'd6;
localparam READ_O     = 'd7;

//weight buffer cluster
localparam   READ_WEIGHT_QKV  ='d1;
localparam   READ_WEIGHT_E    ='d2;
localparam   READ_WEIGHT_H    ='d3;
localparam   READ_WEIGHT_M    ='d4;
localparam   READ_KEY         ='d5;
localparam   READ_VALUE       ='d6;
localparam   READ_WEIGHT_O    ='d7;

localparam   READ_BIAS_QKV  ='d1;
localparam   READ_BIAS_E    ='d2;
localparam   READ_BIAS_H    ='d3;
localparam   READ_BIAS_M    ='d4;
localparam   READ_BIAS_O    ='d5;

reg [2:0]    input_rd_select;
reg [2:0]    weight_rd_select;
reg [2:0]    bias_rd_select;

always @( *) begin
    case (current_state)
        COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin input_rd_select = READ_INPUT; weight_rd_select = READ_WEIGHT_QKV; bias_rd_select = READ_BIAS_QKV; end
        COMPUTE_E:begin input_rd_select = READ_D;     weight_rd_select = READ_WEIGHT_E;  bias_rd_select = READ_BIAS_E; end
        COMPUTE_H:begin input_rd_select = READ_E;     weight_rd_select = READ_WEIGHT_H;  bias_rd_select = READ_BIAS_H; end
        COMPUTE_M:begin input_rd_select = READ_L;     weight_rd_select = READ_WEIGHT_M;  bias_rd_select = READ_BIAS_M; end
        COMPUTE_O:begin input_rd_select = READ_O;     weight_rd_select = READ_WEIGHT_O;  bias_rd_select = READ_BIAS_O; end
        COMPUTE_A:begin input_rd_select = READ_QUERY; weight_rd_select = READ_KEY;       bias_rd_select = READ_NULL;   end
        COMPUTE_D:begin input_rd_select = READ_SCORE; weight_rd_select = READ_VALUE;     bias_rd_select = READ_NULL;   end
        default:  begin input_rd_select = READ_NULL;  weight_rd_select = READ_NULL;      bias_rd_select = READ_NULL; end
    endcase
end

reg [2:0]    bias_rd_select_delay[1:0];
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        bias_rd_select_delay[0] <= 'd0;
        bias_rd_select_delay[1] <= 'd0;
    end
    else begin
        bias_rd_select_delay[0] <= bias_rd_select;
        bias_rd_select_delay[1] <= bias_rd_select_delay[0];
    end
end
// channel first    
reg  input_buffer_clear;
reg  weight_buffer_clear;
reg  bias_buffer_clear;
reg  input_buffer_pop_valid;
reg  weight_buffer_pop_valid;
reg  bias_buffer_pop_valid;
reg  bias_or_not;

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         input_buffer_clear <= 'd0;
//         weight_buffer_clear <= 'd0;
//         bias_buffer_clear <= 'd0;
//         input_buffer_pop_valid <= 'd0;
//         weight_buffer_pop_valid <= 'd0;
//         bias_buffer_pop_valid <= 'd0;
//     end
// end

always @( *) begin
    case (current_state)
        COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin
            if(accu_cmp_pre_i)begin
                if((kqvd_computed_patch+1'b1)==num_patch_group_i)  begin input_buffer_clear = 1'b1; end else begin input_buffer_clear = 1'b0;end
            end
            else input_buffer_clear = 1'b0;
        end
        COMPUTE_D:begin
            if(accu_cmp_pre_i)begin
                if((kqvd_computed_patch+1'b1)==num_patch_group_i)  begin input_buffer_clear = 1'b1; end else begin input_buffer_clear = 1'b0; end
            end
            else input_buffer_clear = 1'b0;
        end
        COMPUTE_A:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)=='d2) begin input_buffer_clear = 1'b0; end else input_buffer_clear = 1'b1;
            end
            else input_buffer_clear = 1'b0;
        end
        COMPUTE_E:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin input_buffer_clear = 1'b0; end else input_buffer_clear = 1'b1;
            end
            else input_buffer_clear = 1'b0;
        end
        COMPUTE_H:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i<<1) begin input_buffer_clear = 1'b0; end else input_buffer_clear = 1'b1;
            end
            else input_buffer_clear = 1'b0;
        end
        COMPUTE_M:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin input_buffer_clear = 1'b0; end else input_buffer_clear = 1'b1;
            end
            else input_buffer_clear = 1'b0;
        end
        COMPUTE_O:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin input_buffer_clear = 1'b0; end else input_buffer_clear = 1'b1;
            end
            else input_buffer_clear = 1'b0;
        end
        default: input_buffer_clear = 1'b0;
    endcase
end

always @( *) begin
    case (current_state)
        COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin
            if(accu_cmp_pre_i)begin
                if(qkv_compute_cmp_o)  begin 
                    input_buffer_pop_valid = 1'b1; 
                end 
                else begin 
                    input_buffer_pop_valid = 1'b0;
                end
            end
            else input_buffer_pop_valid = 1'b0; 
        end
        COMPUTE_D:begin
            if(accu_cmp_pre_i)begin
                if(accu_cmp_pre_i)  begin  input_buffer_pop_valid = 1'b1;end else begin input_buffer_pop_valid = 1'b0;end
            end
            else input_buffer_pop_valid = 1'b0; 
        end
        COMPUTE_A:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)=='d2) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
            end
            else input_buffer_pop_valid = 1'b0; 
        end
        COMPUTE_E:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
            end
            else input_buffer_pop_valid = 1'b0; 
        end
        // COMPUTE_H:begin
        //     if(accu_cmp_pre_i)begin
        //         if((aehmo_computed_ochal+1'b1)==num_ochl_group_i<<2) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
        //     end
        //     else input_buffer_pop_valid = 1'b0;
        // end
        COMPUTE_H:begin
            if(accu_cmp_pre_i)begin
                if(h_all_patch_compute_cmp) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
            end
            else input_buffer_pop_valid = 1'b0;
        end
        // COMPUTE_M:begin
        //     if(accu_cmp_pre_i)begin
        //         if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
        //     end
        //     else input_buffer_pop_valid = 1'b0; 
        // end
        COMPUTE_M:begin
            if(accu_cmp_pre_i)begin
                if(m_all_patch_compute_cmp) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
            end
            else input_buffer_pop_valid = 1'b0; 
        end
        COMPUTE_O:begin
            if(accu_cmp_pre_i)begin
                if(o_all_patch_compute_cmp) begin input_buffer_pop_valid = 1'b1; end else input_buffer_pop_valid = 1'b0;
            end
            else input_buffer_pop_valid = 1'b0;
        end
        default: input_buffer_pop_valid = 1'b0;
    endcase
end

reg weight_buffer_rd_cmp;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         weight_buffer_rd_cmp <= 'd0;
//     end
// end
always @( *) begin
    case (current_state)
        COMPUTE_A:if(accu_cmp_pre_i&&a_all_patch_compute_cmp) begin weight_buffer_rd_cmp = 1'b1;  end else begin weight_buffer_rd_cmp = 1'b0;  end
        COMPUTE_E:if(accu_cmp_pre_i&&e_all_patch_compute_cmp) begin weight_buffer_rd_cmp = 1'b1;  end else begin weight_buffer_rd_cmp = 1'b0;  end
        COMPUTE_H:if(accu_cmp_pre_i&&h_all_patch_compute_cmp) begin weight_buffer_rd_cmp = 1'b1;  end else begin weight_buffer_rd_cmp = 1'b0;  end
        COMPUTE_M:if(accu_cmp_pre_i&&m_all_patch_compute_cmp) begin weight_buffer_rd_cmp = 1'b1;  end else begin weight_buffer_rd_cmp = 1'b0;  end
        COMPUTE_O:if(accu_cmp_pre_i&&o_all_patch_compute_cmp) begin weight_buffer_rd_cmp = 1'b1;  end else begin weight_buffer_rd_cmp = 1'b0;  end
        default: begin weight_buffer_rd_cmp = 1'b0;  end
    endcase
end
assign weight_buffer_rd_cmp_o = weight_buffer_rd_cmp;

always @( *) begin
    case (current_state)
        COMPUTE_K,COMPUTE_Q,COMPUTE_V,COMPUTE_D:begin
            if(accu_cmp_pre_i)begin
                if((kqvd_computed_patch+1'b1)==num_patch_group_i)  begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b1; end else begin weight_buffer_clear = 1'b1;weight_buffer_pop_valid = 1'b0;end
            end
            else begin weight_buffer_clear = 1'b0; weight_buffer_pop_valid = 1'b0; end
        end
        COMPUTE_A:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)=='d2) begin weight_buffer_clear = 1'b1;weight_buffer_pop_valid = 1'b1;end else begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b0;end
            end
            else begin weight_buffer_clear = 1'b0; weight_buffer_pop_valid = 1'b0; end
        end
        COMPUTE_E:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin weight_buffer_clear = 1'b1;weight_buffer_pop_valid = 1'b1;end else begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b0;end
            end
            else begin weight_buffer_clear = 1'b0; weight_buffer_pop_valid = 1'b0; end
        end
        COMPUTE_H:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i<<1) begin weight_buffer_clear = 1'b1;weight_buffer_pop_valid = 1'b1;end else begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b0;end
            end
            else begin weight_buffer_clear = 1'b0; weight_buffer_pop_valid = 1'b0; end
        end
        COMPUTE_M:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin weight_buffer_clear = 1'b1;weight_buffer_pop_valid = 1'b1;end else begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b0;end
            end
            else begin weight_buffer_clear = 1'b0; weight_buffer_pop_valid = 1'b0; end
        end
        COMPUTE_O:begin
            if(accu_cmp_pre_i)begin
                if((aehmo_computed_ochal+1'b1)==num_ochl_group_i) begin weight_buffer_clear = 1'b1;weight_buffer_pop_valid = 1'b1;end else begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b0;end
            end
            else begin weight_buffer_clear = 1'b0; weight_buffer_pop_valid = 1'b0; end
        end
        default: begin weight_buffer_clear = 1'b0;weight_buffer_pop_valid = 1'b0;end
    endcase
end

reg accu_cmp_d1;
reg accu_cmp_d2;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_cmp_d1 <= 1'b0;
        accu_cmp_d2 <= 1'b0;
    end
    else begin
        accu_cmp_d1 <= accu_cmp_i;
        accu_cmp_d2 <= accu_cmp_d1;
    end
end

//delay 2 cycle for read bias
reg [$clog2(NUM_PATCH):0]                 kqvd_computed_patch_delay[1:0];
reg [$clog2(NUM_OCHL_GROUP)-1:0]          aehmo_computed_ochal_delay[1:0];
reg [4-1:0]                               current_state_delay[1:0];
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        kqvd_computed_patch_delay[0] <= 'd0;
        kqvd_computed_patch_delay[1] <= 'd0;
        aehmo_computed_ochal_delay[0] <= 'd0;
        aehmo_computed_ochal_delay[1] <= 'd0;
        current_state_delay[0] <= 'd0;
        current_state_delay[1] <= 'd0;
    end
    else begin
        kqvd_computed_patch_delay[0] <= kqvd_computed_patch;
        kqvd_computed_patch_delay[1] <= kqvd_computed_patch_delay[0];
        aehmo_computed_ochal_delay[0] <= aehmo_computed_ochal;
        aehmo_computed_ochal_delay[1] <= aehmo_computed_ochal_delay[0];
        current_state_delay[0] <= current_state;
        current_state_delay[1] <= current_state_delay[0];
    end
end

always @( *) begin
    case (current_state_delay[1])
        COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin
            if(accu_cmp_d1)begin
                if((kqvd_computed_patch_delay[1]+1'b1)==num_patch_group_i) begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b1; end else begin bias_buffer_clear = 1'b1;bias_buffer_pop_valid = 1'b0;end
            end
            else begin bias_buffer_clear = 1'b0; bias_buffer_pop_valid = 1'b0;end
        end
        COMPUTE_E:begin
            if(accu_cmp_d1)begin
                if((aehmo_computed_ochal_delay[1]+1'b1)==num_ochl_group_i) begin bias_buffer_clear = 1'b1;bias_buffer_pop_valid = 1'b1;end else begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b0;end
            end
            else begin bias_buffer_clear = 1'b0; bias_buffer_pop_valid = 1'b0;end
        end
        COMPUTE_H:begin
            if(accu_cmp_d1)begin
                if((aehmo_computed_ochal_delay[1]+1'b1)==num_ochl_group_i<<1) begin bias_buffer_clear = 1'b1;bias_buffer_pop_valid = 1'b1;end else begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b0;end
            end
            else begin bias_buffer_clear = 1'b0; bias_buffer_pop_valid = 1'b0;end
        end
        COMPUTE_M:begin
            if(accu_cmp_d1)begin
                if((aehmo_computed_ochal_delay[1]+1'b1)==num_ochl_group_i) begin bias_buffer_clear = 1'b1;bias_buffer_pop_valid = 1'b1;end else begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b0;end
            end
            else begin bias_buffer_clear = 1'b0; bias_buffer_pop_valid = 1'b0;end
        end
        COMPUTE_O:begin
            if(accu_cmp_d1)begin
                if((aehmo_computed_ochal_delay[1]+1'b1)==num_ochl_group_i) begin bias_buffer_clear = 1'b1;bias_buffer_pop_valid = 1'b1;end else begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b0;end
            end
            else begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b0;end
        end
        default: begin bias_buffer_clear = 1'b0;bias_buffer_pop_valid = 1'b0;end
    endcase
end

reg e_all_patch_compute_cmp_delay[1:0];
reg h_all_patch_compute_cmp_delay[1:0];
reg m_all_patch_compute_cmp_delay[1:0];
reg o_all_patch_compute_cmp_delay[1:0];
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        e_all_patch_compute_cmp_delay[0] <= 'd0;
        e_all_patch_compute_cmp_delay[1] <= 'd0;
        h_all_patch_compute_cmp_delay[0] <= 'd0;
        h_all_patch_compute_cmp_delay[1] <= 'd0;
        m_all_patch_compute_cmp_delay[0] <= 'd0;
        m_all_patch_compute_cmp_delay[1] <= 'd0;
        o_all_patch_compute_cmp_delay[0] <= 'd0;
        o_all_patch_compute_cmp_delay[1] <= 'd0;
    end
    else begin
        e_all_patch_compute_cmp_delay[0] <= e_all_patch_compute_cmp;
        e_all_patch_compute_cmp_delay[1] <= e_all_patch_compute_cmp_delay[0];
        h_all_patch_compute_cmp_delay[0] <= h_all_patch_compute_cmp;
        h_all_patch_compute_cmp_delay[1] <= h_all_patch_compute_cmp_delay[0];
        m_all_patch_compute_cmp_delay[0] <= m_all_patch_compute_cmp;
        m_all_patch_compute_cmp_delay[1] <= m_all_patch_compute_cmp_delay[0];
        o_all_patch_compute_cmp_delay[0] <= o_all_patch_compute_cmp;
        o_all_patch_compute_cmp_delay[1] <= o_all_patch_compute_cmp_delay[0];
    end
end

reg bias_buffer_rd_cmp;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         bias_buffer_rd_cmp = 1'b0;
//     end
// end
always @( *) begin
    case (current_state_delay[1])
        COMPUTE_E:if(accu_cmp_d1&&e_all_patch_compute_cmp_delay[1])  bias_buffer_rd_cmp = 1'b1;  else  bias_buffer_rd_cmp = 1'b0;
        COMPUTE_H:if(accu_cmp_d1&&h_all_patch_compute_cmp_delay[1])  bias_buffer_rd_cmp = 1'b1;  else  bias_buffer_rd_cmp = 1'b0;
        COMPUTE_M:if(accu_cmp_d1&&m_all_patch_compute_cmp_delay[1])  bias_buffer_rd_cmp = 1'b1;  else  bias_buffer_rd_cmp = 1'b0;
        COMPUTE_O:if(accu_cmp_d1&&o_all_patch_compute_cmp_delay[1])  bias_buffer_rd_cmp = 1'b1;  else  bias_buffer_rd_cmp = 1'b0;
        default:  bias_buffer_rd_cmp = 1'b0; 
    endcase
end
assign bias_buffer_rd_cmp_o = bias_buffer_rd_cmp;

always @( *) begin
    case (current_state)
        COMPUTE_K,COMPUTE_Q,COMPUTE_V,COMPUTE_E,COMPUTE_H,COMPUTE_M,COMPUTE_O: bias_or_not = 1'b1;
        COMPUTE_A,COMPUTE_D:  bias_or_not = 1'b0;
        default: bias_or_not = 1'b0;
    endcase
end

reg [$clog2(NUM_ICHL_GROUP)-1:0]   num_ichal_group;
reg [$clog2(NUM_OCHL_GROUP)-1:0]   num_ochal_group;

always @( *) begin
    case (current_state)
        COMPUTE_K,COMPUTE_Q,COMPUTE_V: begin num_ichal_group = num_ichl_group_i; num_ochal_group = 'd1; end 
        COMPUTE_A: begin num_ichal_group = 'd2; num_ochal_group = 'd2; end 
        COMPUTE_D: begin num_ichal_group = 'd4; num_ochal_group = 'd1; end
        COMPUTE_E: begin num_ichal_group = num_ichl_group_i; num_ochal_group = num_ochl_group_i; end 
        COMPUTE_H: begin num_ichal_group = num_ichl_group_i; num_ochal_group = num_ochl_group_i<<1; end
        COMPUTE_M: begin num_ichal_group = num_ichl_group_i<<1; num_ochal_group = num_ochl_group_i; end
        COMPUTE_O: begin num_ichal_group = num_ichl_group_i<<1; num_ochal_group = num_ochl_group_i; end
        default:   begin num_ichal_group = num_ichl_group_i; num_ochal_group = num_ochl_group_i; end
    endcase
end

//reshape unit state control
localparam RESHAPE_NONE           = 'd0;
localparam RESHAPE_Q_TO_MM_INPUT  = 'd1;
localparam RESHAPE_K_TO_MM_WEIGHT = 'd2;
localparam RESHAPE_V_TO_MM_WEIGHT = 'd3;
localparam RESHAPE_A_TO_SOFTMAX   = 'd4;
localparam RESHAPE_D_TO_MM_INPUT  = 'd5; 
localparam RESHAPE_H_TO_GELU      = 'd6; 
localparam RESHAPE_E_TO_RESIDUAL  = 'd7;
localparam RESHAPE_M_TO_RESIDUAL  = 'd8;
localparam RESHAPE_O_TO_ILB       = 'd9;

reg [3:0]    reshape_state;
always @( *) begin
    case (current_state)
        COMPUTE_K: reshape_state = RESHAPE_K_TO_MM_WEIGHT;
        COMPUTE_Q: reshape_state = RESHAPE_Q_TO_MM_INPUT;
        COMPUTE_V: reshape_state = RESHAPE_V_TO_MM_WEIGHT;
        COMPUTE_A: reshape_state = RESHAPE_A_TO_SOFTMAX;
        COMPUTE_D: reshape_state = RESHAPE_D_TO_MM_INPUT;
        COMPUTE_H: reshape_state = RESHAPE_H_TO_GELU;
        COMPUTE_E: reshape_state = RESHAPE_E_TO_RESIDUAL;
        COMPUTE_M: reshape_state = RESHAPE_M_TO_RESIDUAL;
        COMPUTE_O: reshape_state = RESHAPE_O_TO_ILB;
        default: reshape_state = 'd0;
    endcase
end

wire reshape_state_fifo_full;
wire reshape_state_fifo_push;
assign reshape_state_fifo_push = ((!reshape_state_fifo_full)&&accu_cmp_pre_i&&
                                  (k_compute_cmp||q_compute_cmp||v_compute_cmp||d_compute_cmp||a_all_patch_compute_cmp||e_all_patch_compute_cmp||h_all_patch_compute_cmp||m_all_patch_compute_cmp||o_all_patch_compute_cmp))? 1'b1:1'b0;

reshape_state_fifo #(
    .FIFO_DEPTH     ( RESHAPE_FIFO_DEPTH  ),
    .NUM_ICHL_GROUP ( NUM_ICHL_GROUP ),
    .NUM_OCHL_GROUP ( NUM_OCHL_GROUP  ))
 u_reshape_state_fifo (
    .clk                     ( clk                 ), 
    .rstn                    ( rstn                ), 
    .fifo_push_i             ( reshape_state_fifo_push   ), 
    .fifo_pop_i              ( reshape_state_fifo_pop_i  ), 
    .reshape_state_i         ( reshape_state       ), 
    // .num_ichal_group_i       ( num_ichal_group     ), 
    .num_ochal_group_i       ( num_ochal_group    ), 

    .fifo_empty_o            ( reshape_state_fifo_empty_o ),
    .fifo_full_o             ( reshape_state_fifo_full),
    .reshape_state_o         ( reshape_state_o     ),
    // .num_ichal_group_o       ( num_ichal_group_to_ru_o   ),
    .num_ochal_group_o       ( num_ochal_group_to_ru_o   )
);


reg [3:0]     mm_result_trunc_point_pos;
reg [2:0]     mm_bias_point_offset;
always @( *) begin
    case ({stage_state_i,block_state_i})
        5'b00000:begin
            case (current_state)
                COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd4; end
                COMPUTE_A:                    begin mm_result_trunc_point_pos = 'd5; mm_bias_point_offset = 'd0; end
                COMPUTE_D:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd0; end
                COMPUTE_E:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd3; end
                COMPUTE_H:                    begin mm_result_trunc_point_pos = 'd8; mm_bias_point_offset = 'd2; end
                COMPUTE_M:                    begin mm_result_trunc_point_pos = 'd8; mm_bias_point_offset = 'd1; end
                default:                      begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
            endcase
        end
        5'b01000:begin
            case (current_state)
                COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin mm_result_trunc_point_pos = 'd5; mm_bias_point_offset = 'd3; end
                COMPUTE_A:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd0; end
                COMPUTE_D:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd0; end
                COMPUTE_E:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd4; end
                COMPUTE_H:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd2; end
                COMPUTE_M:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd3; end
                COMPUTE_O:                    begin mm_result_trunc_point_pos = 'd5; mm_bias_point_offset = 'd2; end
                default:                      begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
            endcase
        end
        5'b01001:begin
            case (current_state)
                COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd3; end
                COMPUTE_A:                    begin mm_result_trunc_point_pos = 'd4; mm_bias_point_offset = 'd0; end
                COMPUTE_D:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd0; end
                COMPUTE_E:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd4; end
                COMPUTE_H:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd3; end
                COMPUTE_M:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd2; end
                default:                      begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
            endcase
        end
        5'b10000:begin
            case (current_state)
                COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd4; end
                COMPUTE_A:                    begin mm_result_trunc_point_pos = 'd5; mm_bias_point_offset = 'd0; end
                COMPUTE_D:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd0; end
                COMPUTE_E:                    begin mm_result_trunc_point_pos = 'd8; mm_bias_point_offset = 'd5; end
                COMPUTE_H:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd4; end
                COMPUTE_M:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd3; end
                COMPUTE_O:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd5; end
                default:                      begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
            endcase
        end
        5'b10001:begin
            case (current_state)
                COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd5; end
                COMPUTE_A:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd0; end
                COMPUTE_D:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd0; end
                COMPUTE_E:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd5; end
                COMPUTE_H:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd4; end
                COMPUTE_M:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd3; end
                default:                      begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
            endcase
        end
        5'b11000:begin
            case (current_state)
                COMPUTE_K,COMPUTE_Q,COMPUTE_V:begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd4; end
                COMPUTE_A:                    begin mm_result_trunc_point_pos = 'd4; mm_bias_point_offset = 'd0; end
                COMPUTE_D:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd0; end
                COMPUTE_E:                    begin mm_result_trunc_point_pos = 'd8; mm_bias_point_offset = 'd4; end
                COMPUTE_H:                    begin mm_result_trunc_point_pos = 'd9; mm_bias_point_offset = 'd6; end
                COMPUTE_M:                    begin mm_result_trunc_point_pos = 'd6; mm_bias_point_offset = 'd0; end
                COMPUTE_O:                    begin mm_result_trunc_point_pos = 'd7; mm_bias_point_offset = 'd4; end
                default:                      begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
            endcase
        end
        default: begin mm_result_trunc_point_pos = 'd0; mm_bias_point_offset = 'd0; end
    endcase
end


assign num_ichal_group_o = num_ichal_group;
assign num_ochal_group_o = num_ochal_group;
assign input_rd_select_o = input_rd_select;
assign weight_rd_select_o = weight_rd_select;
assign bias_rd_select_o = bias_rd_select_delay[1];
assign input_buffer_clear_o = input_buffer_clear;
assign weight_buffer_clear_o = weight_buffer_clear;
assign bias_buffer_clear_o = bias_buffer_clear;
assign input_buffer_pop_valid_o = input_buffer_pop_valid;
assign weight_buffer_pop_valid_o = weight_buffer_pop_valid;
assign bias_buffer_pop_valid_o = bias_buffer_pop_valid;
assign bias_or_not_o = bias_or_not;
// assign reshape_state_o = reshape_state;
assign mm_result_trunc_point_pos_o = mm_result_trunc_point_pos;
assign mm_bias_point_offset_o = mm_bias_point_offset;


endmodule //mm_unit_state_ctrl