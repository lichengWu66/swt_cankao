`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/21 20:24:21
// Design Name: 
// Module Name: mm_compute_ctrl
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////
//`default_nettype none

module mm_compute_ctrl#(
    parameter INPUT_LENGTH     = 'd192,    //3072/16   max_ichal/tile_ichal
    parameter OUTPUT_LENGTH    = 'd96,     //3072/32   max_ochal/tile_ochal
    parameter INPUT_RAM_DEPTH  = 'd1344,
    parameter WEIGHT_RAM_DEPTH = 'd4608,
    parameter BIAS_RAM_DEPTH   = 'd96
)(
    input wire                                               clk,
    input wire                                               rstn,
    
    input wire [$clog2(INPUT_LENGTH)-1:0]                    num_ichl_group_i,//1 group have 16 ichal
    input wire [$clog2(OUTPUT_LENGTH)-1:0]                   num_ochl_group_i,//1 group have 32 ochal 
    // input wire [2:0]                                         input_rd_select_i,
    // input wire [1:0]                                         weight_rd_select_i,
    // input wire                                               input_buffer_clear_i,
    // input wire                                               weight_buffer_clear_i,
    // input wire                                               compute_state_fifo_empty_i,//from matmul state control 
    input wire                                               input_rd_allowed_i,//input buffer no empty
    input wire                                               weight_rd_allowed_i,//weight buffer no empty
    input wire                                               bias_rd_allowed_i,//bias buffer no empty
    input wire                                               bias_or_not_i,

    // output wire                                              compute_state_fifo_pop_o,

    output wire                                              rd_buffer_en_o,// read input buffer、weight buffer
    output wire                                              rd_bias_en_o,//read bias buffer
    output wire [$clog2(INPUT_RAM_DEPTH)-1:0]                input_rd_addr_o,
    output wire [$clog2(WEIGHT_RAM_DEPTH)-1:0]               weight_rd_addr_o,
    output wire [$clog2(BIAS_RAM_DEPTH)-1:0]                 bias_rd_addr_o,
    // output wire [2:0]                                        input_rd_select_o,
    // output wire [1:0]                                        weight_rd_select_o,
    output wire                                              rd_buffer_cmp_o,//input matrix one row read complete
    output wire                                              rd_bias_cmp_o,//output one tile
   
    // output wire                                              input_buffer_clear_o,
    // output wire                                              weight_buffer_clear_o,

    output wire                                              mm_core_din_valid_o,// to mm_core
    output wire                                              accu_cmp_pre_o,
    output wire                                              accu_cmp_o// to mm_core
    );

// assign input_rd_select_o = input_rd_select_i;
// assign weight_rd_select_o = weight_rd_select_i;

reg                                   rd_buffer_en;
reg [$clog2(WEIGHT_RAM_DEPTH)-1:0]    rd_buffer_addr;
reg [$clog2(BIAS_RAM_DEPTH)-1:0]      rd_bias_addr;
wire                                  accu_cmp_pre;
always @( *) begin
    if((input_rd_allowed_i)&&(weight_rd_allowed_i)&&(rd_buffer_addr<num_ichl_group_i))begin         //input tile one row read complete
        rd_buffer_en = 1'b1;
    end
    else begin
        rd_buffer_en = 1'b0;
    end
end
assign rd_buffer_en_o = rd_buffer_en;

assign accu_cmp_pre = (rd_buffer_en&&(rd_buffer_addr+1>=num_ichl_group_i))? 1'b1:1'b0;
assign rd_buffer_cmp_o = accu_cmp_pre;
assign accu_cmp_pre_o = accu_cmp_pre;

// assign compute_state_fifo_pop_o = accu_cmp_pre;


// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         rd_buffer_addr <= 'd0;
//     end
//     else if(accu_cmp_pre)begin     //compute one tile 
//         rd_buffer_addr <= 'd0;
//     end
//     else if(rd_buffer_en)begin
//         rd_buffer_addr <= rd_buffer_addr + 1'b1;
//     end
// end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        rd_buffer_addr <= 'd0;
    end
    else if(rd_buffer_en)begin
        if(rd_buffer_addr+1>=num_ichl_group_i)begin   //compute one tile 
            rd_buffer_addr <= 'd0;
        end
        else begin
            rd_buffer_addr <= rd_buffer_addr + 1'b1;
        end
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         rd_bias_addr <= 'd0;
//     end
//     else if(rd_bias_cmp_o)begin
//         rd_bias_addr <= 'd0;
//     end
//     else if(rd_bias_en_o)begin
//         rd_bias_addr <= rd_bias_addr + 1'b1;
//     end
// end


reg [$clog2(OUTPUT_LENGTH)-1:0]   num_ochl_group_delay[1:0];
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        num_ochl_group_delay[0] <= 'd0;
        num_ochl_group_delay[1] <= 'd0;
    end
    else begin
        num_ochl_group_delay[0] <= num_ochl_group_i;
        num_ochl_group_delay[1] <= num_ochl_group_delay[0];
    end
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        rd_bias_addr <= 'd0;
    end
    else if(rd_bias_en_o)begin
        if(rd_bias_addr==(num_ochl_group_delay[1]-1))begin
            rd_bias_addr <= 'd0;
        end
        else begin
            rd_bias_addr <= rd_bias_addr + 1'b1;
        end
    end
end

assign rd_bias_cmp_o = (rd_bias_en_o&&(rd_bias_addr==(num_ochl_group_delay[1]-1)))? 1'b1:1'b0;
assign input_rd_addr_o = rd_buffer_addr;
assign weight_rd_addr_o = rd_buffer_addr;
assign bias_rd_addr_o = rd_bias_addr;

// assign input_buffer_clear_o = (rd_buffer_cmp_o&&input_buffer_clear_i)? 1'b1:1'b0;
// assign weight_buffer_clear_o = (rd_buffer_cmp_o&&weight_buffer_clear_i)? 1'b1:1'b0;

reg accu_cmp;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_cmp <= 1'b0;
    end
    else begin
        accu_cmp <= accu_cmp_pre;
    end
end
assign accu_cmp_o = accu_cmp;

reg accu_cmp_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_cmp_d1 <= 1'b0;
    end
    else begin
        accu_cmp_d1 <= accu_cmp;
    end
end

assign rd_bias_en_o = accu_cmp_d1&bias_or_not_i;

// read buffer delay 1 cycle
reg mm_core_din_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_core_din_valid <= 1'b0;
    end
    else begin
        mm_core_din_valid <= rd_buffer_en;
    end
end
assign mm_core_din_valid_o = mm_core_din_valid;

endmodule
