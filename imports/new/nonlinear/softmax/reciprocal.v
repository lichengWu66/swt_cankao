`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/08 19:14:42
// Design Name: 
// Module Name: reciprocal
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

module reciprocal#(
    parameter  NUM_DATA         = 49,
    parameter  BW_SUM           = 16,   
    parameter  BW_RECIP         = 18
)(
    input wire                                 clk,
    input wire                                 rstn,
    input wire [BW_SUM-1:0]                    sum_din_i,    //Q6.10
    input wire                                 sum_din_valid_i,

    output wire [BW_RECIP-1:0]                 recip_dout_o,
    output wire                                recip_dout_valid_o
    );

wire [BW_SUM-1:0]                  recip_lut_rd_addr;
assign recip_lut_rd_addr = sum_din_i - 16'b0000010000000000;

rom_18x49154_Q610 softmax_reciprocal_lut (
  .clka                      ( clk              ), 
  .ena                       ( sum_din_valid_i  ), 
  .addra                     ( recip_lut_rd_addr), 
  .douta                     ( recip_dout_o     )  
);

reg recip_dout_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        recip_dout_valid <= 1'b0;
    end
    else begin
        recip_dout_valid <= sum_din_valid_i;
    end
end
assign recip_dout_valid_o = recip_dout_valid;


endmodule
