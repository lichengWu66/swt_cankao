module stage_sel #(
    parameter ROM_ADDR_WIDTH = 14 //TODO:待定
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         layer_switch_i,
    input  wire                         init_img_rdy,

    output wire                         is_pcmerged_o,
    output wire [6:0]                   uram_data_num_o,
    output wire [9:0]                   win_local_col_max_o, 
    output wire [3:0]                   win_local_row_rd_max_o, 
    output wire [3:0]                   win_local_row_wr_max_o,
    output wire [4:0]                   win_global_col_max_o,
    output wire [4:0]                   win_global_row_max_o,
    output wire [ROM_ADDR_WIDTH-1 : 0]  rom_first_addr_rd_o,
    output wire [ROM_ADDR_WIDTH-1 : 0]  rom_first_addr_wr_o,
    output wire                         is_shifted_o,
    output wire [9:0]                   shift_num_o,
    output wire                         layer_switch_finish_o,
    output wire [13:0]                  win_rd_num_o,
    output wire [13:0]                  win_wr_num_o,
    output wire [3:0]                   state_o,
    
    input  wire                         eth_rx_ready_i,
    output wire                         eth_rx_start_o,
    output wire                         final_rx_start_o

);


reg [3:0] state;
assign state_o = state;

parameter STAGE1_1 = 'd1,
          STAGE1_2 = 'd2,
          STAGE2_1 = 'd3,
          STAGE2_2 = 'd4,
          STAGE3_1 = 'd5,
          STAGE3_2 = 'd6,
          STAGE3_3 = 'd7,
          STAGE3_4 = 'd8,
          STAGE3_5 = 'd9,
          STAGE3_6 = 'd10,
          STAGE4_1 = 'd11,
          STAGE4_2 = 'd12,
          IDLE     = 'd13;

// 状态转化
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        state <= IDLE;
    end else begin
        case (state)
            IDLE:      if (init_img_rdy)   state <= STAGE1_1; else state <= state;
            STAGE1_1:  if (layer_switch_i) state <= STAGE2_1; else state <= state;
            // STAGE1_2:  if (layer_switch_i) state <= STAGE2_1; else state <= state;
            STAGE2_1:  if (layer_switch_i) state <= STAGE2_2; else state <= state;
            STAGE2_2:  if (layer_switch_i) state <= STAGE3_1; else state <= state;
            STAGE3_1:  if (layer_switch_i) state <= STAGE3_2; else state <= state;
            STAGE3_2:  if (layer_switch_i) state <= STAGE4_1; else state <= state;
            // STAGE3_3:  if (layer_switch_i) state <= STAGE3_4; else state <= state;
            // STAGE3_4:  if (layer_switch_i) state <= STAGE3_5; else state <= state;
            // STAGE3_5:  if (layer_switch_i) state <= STAGE3_6; else state <= state;
            // STAGE3_6:  if (layer_switch_i) state <= STAGE4_1; else state <= state;
            STAGE4_1:  if (layer_switch_i) state <= IDLE; else state <= state;
            // STAGE4_2:  if (layer_switch_i) state <= IDLE; else state <= state;
            default:    state <= IDLE;
        endcase
    end
end

reg                         is_pcmerged_r;
reg [6:0]                   uram_data_num_r;
reg [9:0]                   win_local_col_max_r; 
reg [3:0]                   win_local_row_rd_max_r; 
reg [3:0]                   win_local_row_wr_max_r; 
reg [4:0]                   win_global_max_r;
reg [ROM_ADDR_WIDTH-1 : 0]  rom_first_addr_rd_r;
reg [ROM_ADDR_WIDTH-1 : 0]  rom_first_addr_wr_r;
reg                         is_shifted_r;
reg [9:0]                   shift_num_r;

always @(state) begin
    case (state)
        STAGE1_1: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd12;
            win_global_max_r = 'd24;
            rom_first_addr_rd_r    = 'd0;
            rom_first_addr_wr_r     = 'd0;
            is_shifted_r         = 'b0;
        end
        STAGE1_2: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd12;
            win_global_max_r = 'd24;
            rom_first_addr_rd_r     = 'd0;
            rom_first_addr_wr_r     = 'd0;
            is_shifted_r         = 'b0;
        end
        STAGE2_1: begin
            is_pcmerged_r = 'b1; 
            uram_data_num_r = 'd12;
            win_global_max_r = 'd12;
            rom_first_addr_rd_r     = 'd8232;
            rom_first_addr_wr_r     = 'd10248;
            is_shifted_r         = 'b0;
        end
        STAGE2_2: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd24;
            win_global_max_r = 'd12;
            rom_first_addr_rd_r     = 'd10248;
            rom_first_addr_wr_r     = 'd10248;
            is_shifted_r         = 'b0;
        end
        STAGE3_1: begin
            is_pcmerged_r = 'b1; 
            uram_data_num_r = 'd24;
            win_global_max_r = 'd6;
            rom_first_addr_rd_r     = 'd12348;
            rom_first_addr_wr_r     = 'd12852;
            is_shifted_r         = 'b0;
        end
        STAGE3_2: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd48;
            win_global_max_r = 'd6;
            rom_first_addr_rd_r     = 'd12852;
            rom_first_addr_wr_r     = 'd12852;
            is_shifted_r         = 'b0;
        end
        STAGE3_3: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd48;
            win_global_max_r = 'd6;
            rom_first_addr_rd_r     = 'd12852;
            rom_first_addr_wr_r     = 'd12852;
            is_shifted_r         = 'b0;
        end
        STAGE3_4: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd48;
            win_global_max_r = 'd6;
            rom_first_addr_rd_r     = 'd12852;
            rom_first_addr_wr_r     = 'd12852;
            is_shifted_r         = 'b0;
        end
        STAGE3_5: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd48;
            win_global_max_r = 'd6;
            rom_first_addr_rd_r     = 'd12852;
            rom_first_addr_wr_r     = 'd12852;
            is_shifted_r         = 'b0;
        end
        STAGE3_6: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd48;
            win_global_max_r = 'd6;
            rom_first_addr_rd_r     = 'd12852;
            rom_first_addr_wr_r     = 'd12852;
            is_shifted_r         = 'b0;
        end
        STAGE4_1: begin
            is_pcmerged_r = 'b1; 
            uram_data_num_r = 'd48;
            win_global_max_r = 'd3;
            rom_first_addr_rd_r     = 'd13398;
            rom_first_addr_wr_r    = 'd13524;
            is_shifted_r         = 'b0;
        end
        STAGE4_2: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd96;
            win_global_max_r = 'd3;
            rom_first_addr_rd_r     = 'd13524;
            rom_first_addr_wr_r     = 'd13524;
            is_shifted_r         = 'b0;
        end
        IDLE: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd12;
            win_global_max_r = 'd24;
            rom_first_addr_rd_r     = 'd0;
            rom_first_addr_wr_r     = 'd0;
            is_shifted_r         = 'b0;
        end
        default: begin
            is_pcmerged_r = 'b0; 
            uram_data_num_r = 'd0;
            win_global_max_r = 'd0;
            rom_first_addr_rd_r     = 'd0;
            rom_first_addr_wr_r     = 'd0;
            is_shifted_r         = 'b0;
        end
    endcase
end

assign is_pcmerged_o   = is_pcmerged_r;
assign uram_data_num_o = uram_data_num_r;

assign win_local_col_max_o    = is_pcmerged_r ? (14*uram_data_num_r) : (7*uram_data_num_r);
assign win_local_row_rd_max_o = is_pcmerged_r ? 14 : 7;
assign win_local_row_wr_max_o = 7;
assign win_global_col_max_o   = win_global_max_r;
assign win_global_row_max_o   = win_global_max_r;

assign rom_first_addr_rd_o = rom_first_addr_rd_r;
assign rom_first_addr_wr_o = rom_first_addr_wr_r;

assign is_shifted_o = is_shifted_r;
assign shift_num_o  = is_shifted_r ? (3*uram_data_num_r) : 0;

assign win_rd_num_o = win_local_col_max_o * win_local_row_rd_max_o;
assign win_wr_num_o = win_local_col_max_o * win_local_row_wr_max_o;

//当一个阶段完成后，发送信号到从而转换到下一个阶段
reg layer_switch_finish_r;
reg [3:0] previous_state;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        previous_state <= IDLE;
        layer_switch_finish_r <= 1'b0;
    end else begin
        previous_state <= state;
        if (state !=IDLE  && state != previous_state) begin
            layer_switch_finish_r <= 1'b1;
        end else begin
            layer_switch_finish_r <= 1'b0;
        end
    end   
end
assign layer_switch_finish_o = layer_switch_finish_r;

//************************************************************
//网口接收数据控制信号
//************************************************************
reg stage_img_store_done;//表示某一阶段数据存储完成
reg final_img_store_done;//最终阶段数据储存完成
reg final_img_store_done_d1;//打一拍

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        stage_img_store_done <= 1'b0;
    // end else if ((state == STAGE1_2 || state == STAGE2_2 || state == STAGE3_6 || state == STAGE4_2) && layer_switch_i) begin
    end else if ((state == STAGE1_1 || state == STAGE2_2 || state == STAGE3_2 || state == STAGE4_1) && layer_switch_i) begin
        stage_img_store_done <= 1'b1;
    end else begin
        stage_img_store_done <= 1'b0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        final_img_store_done <= 1'b0;
    end else if (state == STAGE4_1 && layer_switch_i) begin
        final_img_store_done <= 1'b1;
    end else begin
        final_img_store_done <= 1'b0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        final_img_store_done_d1 <= 0;
    end else begin
        final_img_store_done_d1 <= final_img_store_done;
    end
end

assign eth_rx_start_o = stage_img_store_done;
assign final_rx_start_o = final_img_store_done_d1;

endmodule