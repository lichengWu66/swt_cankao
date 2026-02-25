`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 10:43:38
// Design Name: 
// Module Name: mac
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

module mac#(
    parameter   NUM_ICHL = 16,
    parameter   BW       = 8
    // parameter   BW     = 9
)(
    input wire                               clk,
    input wire                               mult_en_i,
    input wire [NUM_ICHL*BW-1:0]             a_i,
    input wire [NUM_ICHL*BW-1:0]             b_i,

    output wire [((BW+BW)+4)-1:0]            mac_result_o
    );


genvar i;

/****************************mult****************************/
wire [NUM_ICHL*(BW+BW)-1:0]     mult_out;
generate
    for (i=0; i<NUM_ICHL; i=i+1) begin
        mult_8x8 mult_8x8_inst (
            .CLK         (clk                        ), 
            .A           (a_i[i*BW+:BW]              ), 
            .B           (b_i[i*BW+:BW]              ), 
            .CE          (mult_en_i                  ), 
            .P           (mult_out[i*(BW+BW)+:(BW+BW)]     )                  //mult out delay 1 cycle
        );
    end
endgenerate

/****************************adder tree****************************/
wire [((BW+BW)+1)-1:0]           adder_tree_stage0[(NUM_ICHL/2)-1:0];
wire [((BW+BW)+2)-1:0]           adder_tree_stage1[(NUM_ICHL/4)-1:0];
wire [((BW+BW)+3)-1:0]           adder_tree_stage2[(NUM_ICHL/8)-1:0];
wire [((BW+BW)+4)-1:0]           adder_tree_stage3;

//stage 0
generate
    for(i=0; i<8; i=i+1)begin
        assign adder_tree_stage0[i] = {mult_out[(2*i+1)*(BW+BW)-1],mult_out[(2*i)*(BW+BW)+:(BW+BW)]} + {mult_out[(2*i+2)*(BW+BW)-1],mult_out[(2*i+1)*(BW+BW)+:(BW+BW)]};
    end
endgenerate

//stage 1
generate
    for(i=0; i<4; i=i+1)begin
        assign adder_tree_stage1[i] = {adder_tree_stage0[2*i][((BW+BW)+1)-1],adder_tree_stage0[2*i]} + {adder_tree_stage0[2*i+1][((BW+BW)+1)-1],adder_tree_stage0[2*i+1]};
    end
endgenerate

//stage 2
generate
        for(i=0; i<2; i=i+1)begin
        assign adder_tree_stage2[i] = {adder_tree_stage1[2*i][((BW+BW)+2)-1],adder_tree_stage1[2*i]} + {adder_tree_stage1[2*i+1][((BW+BW)+2)-1],adder_tree_stage1[2*i+1]};
    end
endgenerate

//stage 3
assign adder_tree_stage3 = {adder_tree_stage2[0][((BW+BW)+3)-1],adder_tree_stage2[0]} + {adder_tree_stage2[1][((BW+BW)+3)-1],adder_tree_stage2[1]};

assign mac_result_o = adder_tree_stage3;

endmodule
