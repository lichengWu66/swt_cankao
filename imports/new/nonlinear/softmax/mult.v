`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/08 19:46:13
// Design Name: 
// Module Name: mult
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

module mult#(
    parameter  NUM_DATA    = 49,
    parameter  BW_EXP      = 36,   
    parameter  BW_RECIP    = 18,
    parameter  BW_MULT     = 54,
    parameter  BW_SM_OUT   = 8
)(
    input wire                                 clk,
    input wire                                 rstn,
    input wire [NUM_DATA*BW_EXP-1:0]           exp_din_i,     //Q1.35
    input wire [BW_RECIP-1:0]                  recip_din_i,   //Q0.18
    input wire                                 recip_din_valid_i,

    output wire [NUM_DATA*BW_SM_OUT-1:0]       mult_dout_o,
    output wire                                mult_dout_valid_o
    );

localparam BW_EXP_CUT = 25;

//delay 1 cycle for pipeline 截位
// reg [NUM_DATA*BW_EXP_CUT-1:0]           exp_din;
genvar m;
// generate
//     for ( m=0; m<NUM_DATA; m=m+1 ) begin
//         always @(posedge clk or negedge rstn) begin
//             if(!rstn)begin
//                 exp_din[(m+1)*BW_EXP_CUT-1:m*BW_EXP_CUT] <= 'd0;
//             end
//             else begin
//                 exp_din[(m+1)*BW_EXP_CUT-1:m*BW_EXP_CUT] <= exp_din_i[(m+1)*BW_EXP-1:(m+1)*BW_EXP-BW_EXP_CUT];
//             end
//         end
//     end
// endgenerate

reg [NUM_DATA*BW_EXP-1:0]           exp_din;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        exp_din <= 'd0;
    end
    else begin
        exp_din <= exp_din_i;
    end
end


wire [NUM_DATA*BW_MULT-1:0]       mult_dout;

wire carry_bit [NUM_DATA-1:0];

genvar i;
generate
    for ( i=0 ; i<NUM_DATA; i=i+1) begin
        mult_36x18 mult_softmax_inst (
        .CLK                     ( clk                                      ),  
        .A                       ( exp_din[(i+1)*BW_EXP-1:i*BW_EXP]         ),  
        .B                       ( recip_din_i                              ),  
        .CE                      ( recip_din_valid_i                        ),  
        // .P                       ( mult_dout[(i+1)*BW_MULT-1:i*BW_MULT]     ) 
        .P                       ( mult_dout[(i+1)*BW_MULT-1:i*BW_MULT]     )    
        );

        // assign mult_dout_o[(i+1)*BW_SM_OUT-1:i*BW_SM_OUT] = (mult_dout_valid_o)? {1'b0,mult_dout[(i+1)*BW_MULT-2:((i+1)*BW_MULT-BW_SM_OUT)]}:'d0;//截位:高7位小数,补一个符号位
        // assign mult_dout_o[(i+1)*BW_SM_OUT-1:i*BW_SM_OUT] = (mult_dout_valid_o)? {1'b0,mult_dout[(i+1)*BW_MULT-1:((i+1)*BW_MULT-BW_SM_OUT+1)]}:'d0;//截位:高7位小数,补一个符号位
        // assign mult_dout_o[(i+1)*BW_SM_OUT-1:i*BW_SM_OUT] = (mult_dout_valid_o)? {mult_dout[(i+1)*BW_MULT-1-:BW_SM_OUT]}:'d0;//截位:高7位小数,补一个符号位
        //四舍五入
        assign carry_bit[i] = (~(&mult_dout[(i+1)*BW_MULT-2-:(BW_SM_OUT-1)]))?  mult_dout[(i+1)*BW_MULT-BW_SM_OUT-1] : 1'b0;
        assign mult_dout_o[(i+1)*BW_SM_OUT-1:i*BW_SM_OUT] = (mult_dout_valid_o)? ({mult_dout[(i+1)*BW_MULT-1-:BW_SM_OUT]} + carry_bit[i]):'d0;//截位:高7位小数,补一个符号位  四舍五入
    end
endgenerate

//for test
// wire [BW_SM_OUT-1:0]     dout_split[NUM_DATA-1:0];
// generate
//     for (i=0; i<NUM_DATA; i=i+1) begin
//         assign dout_split[i] = mult_dout_o[i*BW_SM_OUT+:BW_SM_OUT];
//     end
// endgenerate

// wire [BW_MULT-1:0]     mult_out_split[NUM_DATA-1:0];
// generate
//     for (i=0; i<NUM_DATA; i=i+1) begin
//         assign mult_out_split[i] = mult_dout[i*BW_MULT+:BW_MULT];
//     end
// endgenerate

reg mult_dout_valid;
// reg mult_dout_valid_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mult_dout_valid <= 1'b0;
    end
    else begin
        mult_dout_valid <= recip_din_valid_i;
    end
end

assign mult_dout_valid_o = mult_dout_valid;

endmodule