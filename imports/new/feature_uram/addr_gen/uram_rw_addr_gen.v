module uram_rw_addr_gen #(
    parameter URAM_ADDR_WIDTH = 20,
    parameter ROM_ADDR_WIDTH = 14 //TODO:待定
) (
    input  wire                         clk,
    input  wire                         rst_n,
    // input  wire                         init_img_rdy,
    //stage_sel
    input  wire [9:0]                   win_local_col_max_i, 
    input  wire [3:0]                   win_local_row_rd_max_i, 
    input  wire [3:0]                   win_local_row_wr_max_i, 
    input  wire [4:0]                   win_global_col_max_i,
    input  wire [4:0]                   win_global_row_max_i,
    input  wire [ROM_ADDR_WIDTH-1 : 0]  rom_first_addr_rd_i,
    input  wire [ROM_ADDR_WIDTH-1 : 0]  rom_first_addr_wr_i,
    input  wire                         is_shifted_i,
    input  wire [9:0]                   shift_num_i,
    input  wire                         layer_switch_finish_i,
    output wire                         layer_switch_o, 
    //addr_rom
    output wire                         rom_en_o,
    output wire [ROM_ADDR_WIDTH-1 : 0]  rom_addr_o,
    //uram
    input  wire [URAM_ADDR_WIDTH - 1:0] uram_rw_first_addr_i,
    output wire [URAM_ADDR_WIDTH - 1:0] uram_rw_addr_o,
    output wire                         uram_rd_en_o,
    output wire                         uram_wr_en_o,
    //wr_buffer
    input  wire                         rd_buffer_empty_i,
    input  wire                         wr_buffer_ready_i,
    output wire                         rd_buffer_wr_en_o,
    output wire                         wr_buffer_rd_en_o
);

// 窗口行列计数
reg [9:0] win_local_col_rd;
reg [3:0] win_local_row_rd;
reg [4:0] win_global_col_rd;
reg [4:0] win_global_row_rd;
reg [9:0] win_local_col_wr;
reg [3:0] win_local_row_wr;
reg [4:0] win_global_col_wr;
reg [4:0] win_global_row_wr;

//读写状态转化
reg [3:0] state;
parameter IDLE      = 'd0,
          DDR_READ  = 'd1,
          WAITING   = 'd2,
          DDR_WRITE = 'd3,
          FINISH    = 'd4;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        state <= IDLE;
    end else begin
        case (state)
            IDLE: if (layer_switch_finish_i & rd_buffer_empty_i) begin
                state <= DDR_READ;
            end
            DDR_READ: if (win_local_row_rd == win_local_row_rd_max_i - 'd1 & win_local_col_rd == win_local_col_max_i - 'd1) begin
                state <= WAITING;
            end 
            WAITING:  if (~(win_global_row_rd == 0 & win_global_col_rd == 0) & rd_buffer_empty_i) begin
                state <= DDR_READ;
            end else if (wr_buffer_ready_i) begin
                state <= DDR_WRITE;
            end
            DDR_WRITE: if (win_local_row_wr == win_local_row_wr_max_i - 'd1 & win_local_col_wr == win_local_col_max_i - 'd1) begin
                if (win_global_row_wr == win_global_row_max_i - 'd1 & win_global_col_wr == win_global_col_max_i - 'd1) begin
                    state <= FINISH;
                end else begin
                    state <= WAITING;
                end
            end
            FINISH: if (layer_switch_finish_i) begin
                state <= DDR_READ;
            end else begin
                state <= FINISH;
            end
            default: begin
                state <= IDLE;
            end
        endcase
    end
end
 
//读窗口行列计数
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        win_local_col_rd <= 'd0;
        win_local_row_rd <= 'd0;
        win_global_col_rd <= 'd0;
        win_global_row_rd <= 'd0;
    end else if (state == DDR_READ) begin
        if (win_local_col_rd == win_local_col_max_i - 1'd1) begin
            win_local_col_rd <= 'd0;
            if (win_local_row_rd == win_local_row_rd_max_i - 1'd1) begin
                win_local_row_rd <= 'd0;
                if (win_global_col_rd == win_global_col_max_i - 1'd1) begin
                    win_global_col_rd <= 'd0;
                    if (win_global_row_rd == win_global_row_max_i - 1'd1) begin
                        win_global_row_rd <= 'd0;
                    end else 
                        win_global_row_rd <= win_global_row_rd + 1'd1;
                end else 
                    win_global_col_rd <= win_global_col_rd + 1'd1;
            end else 
                win_local_row_rd <= win_local_row_rd + 1'd1;
        end else 
            win_local_col_rd <= win_local_col_rd + 1'd1;
    end
end

//写窗口行列计数
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        win_local_col_wr <= 'd0;
        win_local_row_wr <= 'd0;
        win_global_col_wr <= 'd0;
        win_global_row_wr <= 'd0;
    end else if (state == DDR_WRITE) begin
        if (win_local_col_wr == win_local_col_max_i - 1'd1) begin
            win_local_col_wr <= 'd0;
            if (win_local_row_wr == win_local_row_wr_max_i - 1'd1) begin
                win_local_row_wr <= 'd0;
                if (win_global_col_wr == win_global_col_max_i - 1'd1) begin
                    win_global_col_wr <= 'd0;
                    if (win_global_row_wr == win_global_row_max_i - 1'd1) begin
                        win_global_row_wr <= 'd0;
                    end else 
                        win_global_row_wr <= win_global_row_wr + 1'd1;
                end else 
                    win_global_col_wr <= win_global_col_wr + 1'd1;
            end else 
                win_local_row_wr <= win_local_row_wr + 1'd1;
        end else 
            win_local_col_wr <= win_local_col_wr + 1'd1;
    end
end

//************************************************************
//生成rom_addr读地址读使能
//************************************************************
reg                        rom_en_rd;
reg [ROM_ADDR_WIDTH-1 : 0] rom_addr_cnt_rd;
reg                        rom_en_wr;
reg [ROM_ADDR_WIDTH-1 : 0] rom_addr_cnt_wr;
// reg [ROM_ADDR_WIDTH-1 : 0]  rom_addr_o,

always @(posedge clk or negedge rst_n) begin
    if (~rst_n || state == FINISH) begin
        rom_en_rd <= 1'b0;
        rom_addr_cnt_rd <= 'd0;
    end else if (state == DDR_READ) begin
        if (win_local_col_rd == 'd0) begin
            rom_en_rd <= 1'b1;
            rom_addr_cnt_rd <= rom_addr_cnt_rd + 'd1;
        end else if (win_local_col_rd == win_local_col_max_i - shift_num_i && is_shifted_i && win_global_col_rd == win_global_col_max_i - 'd1) begin
            rom_en_rd <= 1'b1;
            rom_addr_cnt_rd <= rom_addr_cnt_rd + 'd1;
        end else begin
            rom_en_rd <= 1'b0;
            rom_addr_cnt_rd <= rom_addr_cnt_rd;
        end
    end 
end

always @(posedge clk or negedge rst_n) begin
    if (~rst_n || state == FINISH) begin
        rom_en_wr <= 1'b0;
        rom_addr_cnt_wr <= 'd0;
    end else if (state == DDR_WRITE) begin
        if (win_local_col_wr == 'd0) begin
            rom_en_wr <= 1'b1;
            rom_addr_cnt_wr <= rom_addr_cnt_wr + 'd1;
        end else if (win_local_col_wr == win_local_col_max_i - shift_num_i && is_shifted_i && win_global_col_wr == win_global_col_max_i - 'd1) begin
            rom_en_wr <= 1'b1;
            rom_addr_cnt_wr <= rom_addr_cnt_wr + 'd1;
        end else begin
            rom_en_wr <= 1'b0;
            rom_addr_cnt_wr <= rom_addr_cnt_wr;
        end
    end
end

assign rom_en_o       = state == DDR_READ ? rom_en_rd : rom_en_wr;
assign rom_addr_o     = rom_en_o ? (state == DDR_READ ? (rom_addr_cnt_rd + rom_first_addr_rd_i - 'd1) : (rom_addr_cnt_wr + rom_first_addr_wr_i - 'd1)) : 0; //初始地址 ＋ 地址计数器地址 - 1 （第一个地址计数器的值为1）
// always @(*) begin
//     if (state == DDR_READ & rom_en_o) begin
//         rom_addr_o = rom_addr_cnt_rd + rom_first_addr_rd_i - 'd1;
//     end else if (state == DDR_WRITE & rom_en_o) begin
//         rom_addr_cnt_wr + rom_first_addr_wr_i - 'd1;
//     end
// end
//BUG: 都等于零时，再减一会变为8192

//************************************************************
//uram及wr_buffer读写控制信号
//************************************************************
reg uram_rd_en_mid;
reg uram_rd_en_r;
reg uram_wr_en_mid;
reg uram_wr_en_r;

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        uram_rd_en_mid <= 'b0;
    end else if (state == DDR_READ) begin
        uram_rd_en_mid <= 'b1;
    end else begin
        uram_rd_en_mid <= 'b0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        uram_wr_en_mid <= 'b0;
    end else if (state == DDR_WRITE) begin
        uram_wr_en_mid <= 'b1;
    end else begin
        uram_wr_en_mid <= 'b0;
    end
end
// 打一拍addr_rom的地址才会出来
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        uram_rd_en_r <= 1'b0;
        uram_wr_en_r <= 1'b0;
    end else begin
        uram_rd_en_r <= uram_rd_en_mid;
        uram_wr_en_r <= uram_wr_en_mid;
    end
end
// 打11拍 -> 打17拍
reg [16:0] uram_rd_en_dly;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        uram_rd_en_dly <= 'd0;
    end else begin
        uram_rd_en_dly <= {uram_rd_en_dly[15:0], uram_rd_en_r};
    end
end

assign uram_rd_en_o = uram_rd_en_r;
assign uram_wr_en_o = uram_wr_en_r;
assign rd_buffer_wr_en_o = uram_rd_en_dly[16];//uram数据延时了15个clk
assign wr_buffer_rd_en_o = uram_wr_en_mid;//需要提前一拍去取数据以保证和地址同一拍出来

//************************************************************
//uram地址生成
//************************************************************
reg [URAM_ADDR_WIDTH - 1:0] uram_addr_cnt;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        uram_addr_cnt <= 'd0;
    end else if (uram_rd_en_mid | uram_wr_en_mid) begin
        if (rom_en_rd | rom_en_wr) begin
            uram_addr_cnt <= 'd0;
        end else begin
            uram_addr_cnt <= uram_addr_cnt + 'd1;
        end
    end
end
assign uram_rw_addr_o = uram_rw_first_addr_i + uram_addr_cnt;

//************************************************************
//当一个阶段完成后，发送信号到从而转换到下一个阶段
//************************************************************
reg layer_switch_r;
reg [3:0] previous_state;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        previous_state <= IDLE;
        layer_switch_r <= 1'b0;
    end else begin
        previous_state <= state;
        if (state == FINISH && previous_state == DDR_WRITE) begin
            layer_switch_r <= 1'b1;
        end else begin
            layer_switch_r <= 1'b0;
        end
    end   
end
assign layer_switch_o = layer_switch_r;


endmodule
