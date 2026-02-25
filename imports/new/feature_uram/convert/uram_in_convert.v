`timescale 1ns / 1ps

//`default_nettype none

module uram_in_convert #(
    parameter DATA_WIDTH         = 'd64,
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    // parameter NUM_OCHL           = 'd32,
    parameter BW                 = 'd8,
    // parameter RAM_DEPTH          = 'd112,
    parameter RAM_WIDTH          = 'd128,  //16*8bit
    parameter NUM_RAM_BANK       = 'd7
)(
    input wire                                    clk,
    input wire                                    rstn,

    input wire [1:0]                              stage_state_i,//四个阶段的通道数不同：96,192,384,768 //BUG:应为2:0
    input wire [1:0]                              block_state_i,
    input wire [DATA_WIDTH-1:0]                   din_i,
    input wire                                    din_valid_i,
    // input wire                                    ddr_din_cmp_i,
    // input wire                                    din_start_i,//每个窗的第一个数据的有效信号 NOTE:这个是必须的吗

    input wire                                    ilb_wt_allowed_i,

    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]       fe_din_o,   //to layernorm buffer and residual buffer
    output wire                                   fe_din_valid_o,
    output wire                                   fe_one_window_cmp_o,
    
    output wire                                   buffer_empty_o,
    output wire                                   buffer_full_o
);

// parameter STAGE_ONE      = 'd0;
// parameter STAGE_TWO      = 'd1;
// parameter STAGE_THREE    = 'd2;
// parameter STAGE_FOUR     = 'd3;

reg [2:0]   state;
always @( *) begin
    case ({stage_state_i,block_state_i})
        4'b0000: begin state = 'd0; end
        4'b0100: begin state = 'd1; end
        4'b0101: begin state = 'd2; end
        4'b1000: begin state = 'd3; end
        4'b1001: begin state = 'd4; end
        4'b1100: begin state = 'd5; end
        default:begin state = 'd0; end
    endcase
end

genvar i;
//合并两个输入为128位宽（16个通道）
reg                           cnt_combine;
wire                          buffer_din_valid;
reg [RAM_WIDTH-1:0]           buffer_wt_din;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_combine <= 'd0;
    end
    else if(din_valid_i)begin
        cnt_combine <= cnt_combine + 1'b1;
    end
end
reg [DATA_WIDTH-1:0]           buffer_wt_din_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_wt_din_d1 <= 'd0;
    end
    else begin
        buffer_wt_din_d1 <= din_i;
    end
end

always @( *) begin
    case (cnt_combine)
        'd0: begin buffer_wt_din[(RAM_WIDTH/2)-1:0] = din_i;  buffer_wt_din[RAM_WIDTH-1:(RAM_WIDTH/2)] = din_i; end
        'd1: begin buffer_wt_din[(RAM_WIDTH/2)-1:0] = buffer_wt_din_d1;    buffer_wt_din[RAM_WIDTH-1:(RAM_WIDTH/2)] = din_i;  end
        default: buffer_wt_din = 'd0;
    endcase
end
assign buffer_din_valid = (din_valid_i&&(cnt_combine==1'b1))? 1'b1:1'b0;

reg                                 buffer_wt_en[NUM_RAM_BANK-1:0]; 
wire                                one_patch_wt_cmp[NUM_RAM_BANK-1:0];    
reg [6:0]                           buffer_row_cnt[NUM_RAM_BANK-1:0];

//fifo写使能，一排写完写下一排
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_wt_en[0] <= 1'b1;
    end
    else if(one_patch_wt_cmp[6])begin
        buffer_wt_en[0] <= 1'b1;
    end
    else if(one_patch_wt_cmp[0])begin
        buffer_wt_en[0] <= 1'b0;
    end
end
//fifo每排写的个数计数
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_row_cnt[i] <= 'd0;
            end
            else if(buffer_wt_en[i]&&buffer_din_valid)begin
                // if(((buffer_row_cnt[i]=='d5)&&(stage_state_i==STAGE_ONE))||((buffer_row_cnt[i]=='d11)&&(stage_state_i==STAGE_TWO))||((buffer_row_cnt[i]=='d23)&&(stage_state_i==STAGE_THREE))||((buffer_row_cnt[i]=='d47)&&(stage_state_i==STAGE_FOUR)))begin
                // if(((buffer_row_cnt[i]=='d5)&&(stage_state_i==STAGE_ONE))||((buffer_row_cnt[i]=='d23)&&(stage_state_i==STAGE_TWO))||((buffer_row_cnt[i]=='d47)&&(stage_state_i==STAGE_THREE))||((buffer_row_cnt[i]=='d95)&&(stage_state_i==STAGE_FOUR)))begin
                if(((buffer_row_cnt[i]=='d5)&&(state=='d0))||((buffer_row_cnt[i]=='d11)&&(state=='d2))||((buffer_row_cnt[i]=='d23)&&((state=='d1)||(state=='d4)))||((buffer_row_cnt[i]=='d47)&&(state=='d3))||((buffer_row_cnt[i]=='d95)&&(state=='d5)))begin
                    buffer_row_cnt[i] <= 1'b0;//NOTE:这里的地址最大值是42吗
                end
                else begin
                    buffer_row_cnt[i] <= buffer_row_cnt[i] + 1'b1;
                end
            end
        end
    end
endgenerate
//一排写完标志

generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        // assign one_patch_wt_cmp[i] = (buffer_din_valid && buffer_wt_en[i]&&(((buffer_row_cnt[i]=='d5)&&(stage_state_i==STAGE_ONE))||((buffer_row_cnt[i]=='d11)&&(stage_state_i==STAGE_TWO))||((buffer_row_cnt[i]=='d23)&&(stage_state_i==STAGE_THREE))||((buffer_row_cnt[i]=='d47)&&(stage_state_i==STAGE_FOUR))))? 1'b1:1'b0;
        // assign one_patch_wt_cmp[i] = (buffer_din_valid && buffer_wt_en[i]&&(((buffer_row_cnt[i]=='d5)&&(stage_state_i==STAGE_ONE))||((buffer_row_cnt[i]=='d23)&&(stage_state_i==STAGE_TWO))||((buffer_row_cnt[i]=='d47)&&(stage_state_i==STAGE_THREE))||((buffer_row_cnt[i]=='d95)&&(stage_state_i==STAGE_FOUR))))? 1'b1:1'b0;
        assign one_patch_wt_cmp[i] = (buffer_din_valid && buffer_wt_en[i]&&(((buffer_row_cnt[i]=='d5)&&(state=='d0))||((buffer_row_cnt[i]=='d11)&&(state=='d2))||((buffer_row_cnt[i]=='d23)&&((state=='d1)||(state=='d4)))||((buffer_row_cnt[i]=='d47)&&(state=='d3))||((buffer_row_cnt[i]=='d95)&&(state=='d5))))? 1'b1:1'b0;
    end
endgenerate
//一排写完写下一排
generate
    for ( i=1 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_wt_en[i] <= 1'b0;
            end
            else if(one_patch_wt_cmp[i-1])begin
                buffer_wt_en[i] <= 1'b1;
            end
            else if(one_patch_wt_cmp[i])begin
                buffer_wt_en[i] <= 1'b0;
            end
        end
    end
endgenerate

wire [NUM_ICHL*BW-1:0]              buffer_rd_dout[NUM_RAM_BANK-1:0];
wire                                buffer_rd_en;    
// reg [$clog2(RAM_DEPTH)-1:0]         buffer_rd_addr;
wire                                buffer_empty[NUM_RAM_BANK-1:0];

//fifo读信号
assign buffer_rd_en = ((!buffer_empty_o)&&ilb_wt_allowed_i)? 1'b1:1'b0;
//例化fifo
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin  :  gen_in_bram_fifo//2*6*7*8
        bram_fifo_128x48  u_in_bram_fifo (
            .clk                  ( clk                ),   
            .srst                 ( ~rstn              ),
            .wr_en                ( buffer_din_valid & buffer_wt_en[i]),    
            .din                  ( buffer_wt_din      ),  
            .rd_en                ( buffer_rd_en       ),    
            .dout                 ( buffer_rd_dout[i]  ),
            .empty                ( buffer_empty[i]    )
        );
    end
endgenerate
// generate
//     for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin //2*6*8
//         dsram_buffer_128x112  ddr_in_buffer (
//             .clka                 ( clk                ),   
//             .ena                  (  1'b1 ),    
//             .wea                  ( buffer_din_valid & buffer_wt_en[i]),    
//             .addra                ( buffer_row_cnt[i]  ),
//             .dina                 ( buffer_wt_din      ),  
//             .clkb                 ( clk                ),  
//             .enb                  ( buffer_rd_en       ),    
//             .addrb                ( buffer_rd_addr     ),
//             .doutb                ( buffer_rd_dout[i]  ) 
//         );
//     end
// endgenerate

//fifo为空信号
assign buffer_empty_o = buffer_empty[0]|buffer_empty[1]|buffer_empty[2]|buffer_empty[3]|buffer_empty[4]|buffer_empty[5]|buffer_empty[6];

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_rd_addr <= 'd0;
//     end
//     else if(buffer_rd_en)begin
//         if(((buffer_rd_addr=='d41)&&(stage_state_i==STAGE_ONE))||((buffer_rd_addr=='d83)&&(stage_state_i==STAGE_TWO))||((buffer_rd_addr=='d167)&&(stage_state_i==STAGE_THREE))||((buffer_rd_addr=='d335)&&(stage_state_i==STAGE_FOUR)))begin
//             buffer_rd_addr <= 'd0;
//         end
//         else begin
//             buffer_rd_addr <= buffer_rd_addr + 1'b1;
//         end
//     end
// end

// reg fe_one_window_cmp;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         fe_one_window_cmp <= 1'b0;
//     end
//     else if(buffer_rd_en&&((buffer_rd_addr=='d41)&&(stage_state_i==STAGE_ONE))||((buffer_rd_addr=='d83)&&(stage_state_i==STAGE_TWO))||((buffer_rd_addr=='d167)&&(stage_state_i==STAGE_THREE))||((buffer_rd_addr=='d335)&&(stage_state_i==STAGE_FOUR)))begin
//         fe_one_window_cmp <= 1'b1;
//     end
//     else begin
//         fe_one_window_cmp <= 1'b0;
//     end
// end
// assign fe_one_window_cmp_o = fe_one_window_cmp;

//输出有效信号和输出信号
reg buffer_rd_dout_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_dout_valid <= 1'b0;
    end
    else begin
        buffer_rd_dout_valid <= buffer_rd_en;
    end
end
assign fe_din_valid_o = buffer_rd_dout_valid;
assign fe_din_o = {buffer_rd_dout[6],buffer_rd_dout[5],buffer_rd_dout[4],buffer_rd_dout[3],buffer_rd_dout[2],buffer_rd_dout[1],buffer_rd_dout[0]};


//test signal
// wire [63:0] signal_part [0:13]; // 将 896 位分成 28 段，每段 32 位
// generate
//     genvar m;
//     for (m = 0; m < 14; m = m + 1) begin
//         assign signal_part[m] = fe_din_o[m*64 +: 64];
//     end
// endgenerate

endmodule