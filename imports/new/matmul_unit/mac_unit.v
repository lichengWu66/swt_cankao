`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/21 20:39:01
// Design Name: 
// Module Name: mac_unit
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description:  32 PEs
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////
//`default_nettype none

module mac_unit#(
    parameter   NUM_PATCH = 'd7,
    parameter   NUM_ICHL  = 'd16,
    parameter   NUM_OCHL  = 'd32,
    parameter   BW        = 'd8
    // parameter   BW_W      = 'd9
)(
    input wire                                  clk,
    input wire                                  rstn,
               
    input wire                                  mult_en_i,
    input wire [NUM_ICHL*BW-1:0]                a_i,         //input 
    input wire [NUM_ICHL*NUM_OCHL*BW-1:0]       b_i,         //weight 
           
    input wire                                  accu_en_i,
    input wire                                  accu_cmp_i,
    input wire [3:0]                            accu_result_trunc_select_i,
    input wire                                  bias_or_not_i,
    input wire [NUM_OCHL*BW-1:0]                bias_i,
    input wire [2:0]                            bias_point_offset_i,
    // input wire                                  relu_or_not_i,
    
    output wire                                 mac_unit_result_valid_pre_o,
    output wire                                 mac_unit_result_valid_o,
    output wire [NUM_OCHL*BW-1:0]               mac_unit_result_o
    );

wire [((BW+BW)+4)-1:0]      mac_result[NUM_OCHL-1:0];
genvar i;
generate
    for (i=0; i<NUM_OCHL; i=i+1) begin
        mac #(
            .NUM_ICHL ( NUM_ICHL ),
            .BW       ( BW       ))
        u_mac (
            .clk                     ( clk                             ),
            .mult_en_i               ( mult_en_i                       ),
            .a_i                     ( a_i                             ),
            .b_i                     ( b_i[i*NUM_ICHL*BW+:NUM_ICHL*BW] ),
                 
            .mac_result_o            ( mac_result[i]                   )
        );
    end
endgenerate


wire [NUM_OCHL-1:0]   accu_result_valid_pre;
wire [NUM_OCHL-1:0]   accu_result_valid;
//wait one output tile compute complete
generate
    for (i=0; i<NUM_OCHL; i=i+1) begin
        accumulator #(
            .NUM_ICHL ( NUM_ICHL   ),
            .BW       ( BW+BW+4    ),
            .BW_BIAS  ( BW         ))
        u_accumulator (
            .clk                        ( clk                                    ),
            .rstn                       ( rstn                                   ),
            .accu_en_i                  ( accu_en_i                              ),
            .accu_din_i                 ( mac_result[i]                          ),
            .accu_cmp_i                 ( accu_cmp_i                             ),

            .accu_result_trunc_select_i ( accu_result_trunc_select_i             ),
            .bias_or_not_i              ( bias_or_not_i                          ),
            .bias_i                     ( bias_i[i*BW+:BW]                       ),
            .bias_point_offset_i        ( bias_point_offset_i                    ),
            // .relu_or_not_i              ( relu_or_not_i                          ),
            
            .accu_result_valid_pre_o    ( accu_result_valid_pre[i]               ),
            .accu_result_valid_o        ( accu_result_valid[i]                   ),
            .accu_result_o              ( mac_unit_result_o[i*BW+:BW]            )
        );
    end
endgenerate

assign mac_unit_result_valid_pre_o = accu_result_valid_pre[0];
assign mac_unit_result_valid_o = accu_result_valid[0];

endmodule
