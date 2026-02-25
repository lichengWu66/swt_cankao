`timescale 1ns / 1ps

//`default_nettype none

module uram_out_convert #(
    parameter DATA_WIDTH         = 'd64,
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    // parameter NUM_OCHL           = 'd32,
    parameter BW                 = 'd8,
    parameter RAM_WIDTH          = 'd128,  //16*8bit
    parameter NUM_RAM_BANK       = 'd7
)(
    input wire                                    clk,
    input wire                                    rstn,

    input wire [2:0]                              stage_state_i,//四个阶段的通道数不同：96,192,384,768
    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]        din_i,
    input wire                                    din_valid_i,
    // input wire                                    fifo_rd_allowed_i,

    output wire [2*DATA_WIDTH-1:0]                dout_o,   
    output wire                                   dout_valid_o
        
);
parameter STAGE_ONE      = 'd1;
parameter STAGE_TWO      = 'd2;
parameter STAGE_THREE    = 'd3;
parameter STAGE_FOUR     = 'd4;

genvar i;

//7个fifo的输入使能和数据
wire                    buffer_wt_en;
wire [NUM_ICHL*BW-1:0]  buffer_wt_din[NUM_RAM_BANK-1:0];
generate
    for (i=0; i<NUM_RAM_BANK; i=i+1) begin
        assign buffer_wt_din[i] = din_i[i*NUM_ICHL*BW+:NUM_ICHL*BW];
    end
endgenerate
assign buffer_wt_en = din_valid_i;

reg                                 rd_allowed[NUM_RAM_BANK-1:0];
wire                                buffer_rd_en[NUM_RAM_BANK-1:0];    
reg  [5:0]                          buffer_row_cnt[NUM_RAM_BANK-1:0];  
wire [RAM_WIDTH-1:0]                buffer_rd_dout[NUM_RAM_BANK-1:0]; 
wire                                one_patch_rd_cmp[NUM_RAM_BANK-1:0];
wire [8:0]                          buffer_data_count[NUM_RAM_BANK-1:0];

//每个小窗的起始信号（当都不在读且存够通道数时）
reg rd_start;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        rd_start <= 0;
    end else if (!(rd_allowed[0]|rd_allowed[1]|rd_allowed[2]|rd_allowed[3]|rd_allowed[4]|rd_allowed[5]|rd_allowed[6])) begin
        case (stage_state_i)
            STAGE_ONE:   rd_start <= (buffer_data_count[0] >= 'd6 );
            STAGE_TWO:   rd_start <= (buffer_data_count[0] >= 'd12);
            STAGE_THREE: rd_start <= (buffer_data_count[0] >= 'd24);
            STAGE_FOUR:  rd_start <= (buffer_data_count[0] >= 'd48);
        endcase
    end else begin
        rd_start <= 0;
    end
end

//每个fifo的读使能，轮流读
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        rd_allowed[0] <= 1'b0;
    end
    else if(rd_start)begin
        rd_allowed[0] <= 1'b1;
    end
    else if(one_patch_rd_cmp[0])begin
        rd_allowed[0] <= 1'b0;
    end
end

generate
    for ( i=1 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                rd_allowed[i] <= 1'b0;
            end
            else if(one_patch_rd_cmp[i-1])begin
                rd_allowed[i] <= 1'b1;
            end
            else if(one_patch_rd_cmp[i])begin
                rd_allowed[i] <= 1'b0;
            end
        end
    end
endgenerate

generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        assign buffer_rd_en[i] = rd_allowed[i];
    end
endgenerate

//每个fifo读完成信号
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        assign one_patch_rd_cmp[i] = (buffer_rd_en[i]&&(((buffer_row_cnt[i]=='d5)&&(stage_state_i==STAGE_ONE))||((buffer_row_cnt[i]=='d11)&&(stage_state_i==STAGE_TWO))||((buffer_row_cnt[i]=='d23)&&(stage_state_i==STAGE_THREE))||((buffer_row_cnt[i]=='d47)&&(stage_state_i==STAGE_FOUR))))? 1'b1:1'b0;
    end
endgenerate

//每个fifo读了多少个的计数
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_row_cnt[i] <= 'd0;
            end
            else if(buffer_rd_en[i])begin
                if(((buffer_row_cnt[i]=='d5)&&(stage_state_i==STAGE_ONE))||((buffer_row_cnt[i]=='d11)&&(stage_state_i==STAGE_TWO))||((buffer_row_cnt[i]=='d23)&&(stage_state_i==STAGE_THREE))||((buffer_row_cnt[i]=='d47)&&(stage_state_i==STAGE_FOUR)))begin
                    buffer_row_cnt[i] <= 1'b0;
                end
                else begin
                    buffer_row_cnt[i] <= buffer_row_cnt[i] + 1'b1;
                end
            end
        end
    end
endgenerate

//生成fifo
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin  : gen_out_bram_fifo//2*6*7*7*8
        bram_fifo_128x336  u_out_bram_fifo (
            .clk                  ( clk                 ),   
            .srst                 ( ~rstn               ),
            .wr_en                ( buffer_wt_en        ),    
            .din                  ( buffer_wt_din[i]    ),  
            .rd_en                ( buffer_rd_en[i]     ),    
            .dout                 ( buffer_rd_dout[i]   ),
            .data_count           ( buffer_data_count[i]) 
        );
    end
endgenerate
//NOTE:如果确定了block输出的数据的间隔，这里的fifo深度也可以减小

//读使能、读数据
reg           buffer_rd_dout_valid[NUM_RAM_BANK-1:0];
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_rd_dout_valid[i] <= 1'b0;
            end
            else begin
                buffer_rd_dout_valid[i] <= buffer_rd_en[i];
            end
        end
    end
endgenerate

reg [RAM_WIDTH-1:0]   buffer_dout;
always @( *) begin
    case ({buffer_rd_dout_valid[0],buffer_rd_dout_valid[1],buffer_rd_dout_valid[2],buffer_rd_dout_valid[3],buffer_rd_dout_valid[4],buffer_rd_dout_valid[5],buffer_rd_dout_valid[6]})
        7'b1000000: buffer_dout = buffer_rd_dout[0];
        7'b0100000: buffer_dout = buffer_rd_dout[1];
        7'b0010000: buffer_dout = buffer_rd_dout[2];
        7'b0001000: buffer_dout = buffer_rd_dout[3];
        7'b0000100: buffer_dout = buffer_rd_dout[4];
        7'b0000010: buffer_dout = buffer_rd_dout[5];
        7'b0000001: buffer_dout = buffer_rd_dout[6];
        default: buffer_dout = 'd0;
    endcase
end

assign dout_valid_o = buffer_rd_dout_valid[0]|buffer_rd_dout_valid[1]|buffer_rd_dout_valid[2]|buffer_rd_dout_valid[3]|buffer_rd_dout_valid[4]|buffer_rd_dout_valid[5]|buffer_rd_dout_valid[6];
assign dout_o = buffer_dout;

//test signal
// wire [63:0] d1,d2;
// assign d1 = buffer_dout[63:0];
// assign d2 = buffer_dout[127:64];

endmodule 