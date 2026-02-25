`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/10/02 17:00:36
// Design Name: 
// Module Name: odd_frequency_division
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

module asyn_reset_syn_release(
    input wire                      clk,
    input wire                      rstn_asyn,

    output wire                     rstn_syn_o
    );

reg  q1;
reg  q2;
always @(posedge clk or negedge rstn_asyn) begin
    if(!rstn_asyn)begin
        q1 <='d0;
        q2 <='d0;
    end
    else begin
        q1 <=1'b1;
        q2 <=q1;
    end
end
assign rstn_syn_o =q2;


endmodule
