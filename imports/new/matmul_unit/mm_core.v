`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/21 20:16:23
// Design Name: 
// Module Name: mm_core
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

(*use_dsp = "yes"*)module mm_core#(
    parameter   NUM_PATCH = 'd7,
    parameter   NUM_ICHL  = 'd16,
    parameter   NUM_OCHL  = 'd32,
    parameter   BW        = 'd8
    // parameter   BW_W      = 'd9
)(
    input wire                                       clk,
    input wire                                       rstn,
                   
    input wire                                       din_valid_i,
    input wire [NUM_ICHL*NUM_PATCH*BW-1:0]           a_i, //feature
    input wire [NUM_ICHL*NUM_OCHL*BW-1:0]            b_i, //weight

    input wire                                       accu_cmp_i,
    input wire [3:0]                                 accu_result_trunc_select_i,
    input wire                                       bias_or_not_i,
    input wire [NUM_OCHL*BW-1:0]                     bias_i, 
    input wire [2:0]                                 bias_point_offset_i,
    // input wire                                       relu_or_not_i,

    output wire [NUM_OCHL*NUM_PATCH*BW-1:0]          mm_result_o,
    output wire                                      mm_result_valid_pre_o, 
    output wire                                      mm_result_valid_o                                 
    );


reg  accu_en;
reg  accu_cmp_d1; 
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_en <= 'd0;
        accu_cmp_d1 <= 'd0;
    end
    else begin
        accu_en <= din_valid_i;     //mult result delay 1 cycle
        accu_cmp_d1 <= accu_cmp_i;
    end
end


wire [NUM_PATCH-1:0]   mac_unit_result_valid_pre;
wire [NUM_PATCH-1:0]   mac_unit_result_valid;

genvar i;
generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        mac_unit #(
            .NUM_PATCH ( NUM_PATCH  ),
            .NUM_ICHL  ( NUM_ICHL   ),
            .NUM_OCHL  ( NUM_OCHL   ),
            .BW        ( BW         ))
        u_mac_unit (
            .clk                        ( clk                             ),
            .rstn                       ( rstn                            ),
            .mult_en_i                  ( din_valid_i                     ),
            .a_i                        ( a_i[i*NUM_ICHL*BW+:NUM_ICHL*BW] ),
            .b_i                        ( b_i                             ),
            .accu_en_i                  ( accu_en                         ),
            .accu_cmp_i                 ( accu_cmp_d1                     ),
            .accu_result_trunc_select_i ( accu_result_trunc_select_i      ),
            .bias_or_not_i              ( bias_or_not_i                   ),
            .bias_i                     ( bias_i                          ),
            .bias_point_offset_i        ( bias_point_offset_i             ),
            // .relu_or_not_i              ( relu_or_not_i                   ),
            
            .mac_unit_result_valid_pre_o( mac_unit_result_valid_pre[i]           ),
            .mac_unit_result_valid_o    ( mac_unit_result_valid[i]               ),
            .mac_unit_result_o          ( mm_result_o[i*NUM_OCHL*BW+:NUM_OCHL*BW])
        );
    end
endgenerate

assign mm_result_valid_pre_o = mac_unit_result_valid_pre[0];
assign mm_result_valid_o = mac_unit_result_valid[0];


endmodule
