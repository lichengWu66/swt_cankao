`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 16:21:26
// Design Name: 
// Module Name: mm_unit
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

module mm_unit#(
    parameter NUM_ICHL_GROUP   = 'd192,    //3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP   = 'd96,     //3072/32   max_ochal/tile_ochal
    parameter INPUT_RAM_DEPTH  = 'd1344,
    parameter WEIGHT_RAM_DEPTH = 'd4608,
    parameter BIAS_RAM_DEPTH   = 'd96,
    parameter NUM_PATCH        = 'd7,      //input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL         = 'd16,
    parameter NUM_OCHL         = 'd32,
    parameter BW               = 'd8     //input and bias bit width
    // parameter BW_W             = 'd9       //weight bit width
)(
    input wire                                        clk,
    input wire                                        rstn,

    input wire [$clog2(NUM_ICHL_GROUP)-1:0]           num_ichl_group_i,//1 group have 16 ichal
    input wire [$clog2(NUM_OCHL_GROUP)-1:0]           num_ochl_group_i,//1 group have 32 ochal 
    // input wire [2:0]                                  input_rd_select_i,
    // input wire [1:0]                                  weight_rd_select_i,
    input wire                                        input_rd_allowed_i,//input buffer no empty
    input wire                                        weight_rd_allowed_i,//weight buffer no empty
    input wire                                        bias_rd_allowed_i,//bias buffer no empty

    input wire [NUM_ICHL*NUM_PATCH*BW-1:0]            mm_core_input_i,
    input wire [NUM_ICHL*NUM_OCHL*BW-1:0]             mm_core_weight_i,
    input wire                                        bias_or_not_i,
    input wire [NUM_OCHL*BW-1:0]                      bias_i,
    input wire [2:0]                                  bias_point_offset_i,

    // input wire                                        layernorm_or_not_i,
    input wire [3:0]                                  accu_result_trunc_select_i,//22bits -> 8bits
    // input wire                                        relu_or_not_i,

    output wire                                       rd_buffer_en_o,// read input buffer、weight buffer
    output wire                                       rd_bias_en_o,//read bias buffer
    output wire [$clog2(INPUT_RAM_DEPTH)-1:0]         input_rd_addr_o,
    output wire [$clog2(WEIGHT_RAM_DEPTH)-1:0]        weight_rd_addr_o,
    output wire [$clog2(BIAS_RAM_DEPTH)-1:0]          bias_rd_addr_o,
    // output wire [2:0]                                 input_rd_select_o,
    // output wire [1:0]                                 weight_rd_select_o,
    output wire                                       rd_buffer_cmp_o,//input matrix one row read complete
    output wire                                       rd_bias_cmp_o,//output one tile's bias read complete

    output wire                                       accu_cmp_pre_o,
    output wire                                       accu_cmp_o,

    output wire [NUM_OCHL*NUM_PATCH*BW-1:0]           mm_result_o,    //matmul + bias 
    output wire                                       mm_result_valid_pre_o,
    output wire                                       mm_result_valid_o     
    // output wire [NUM_PATCH*(BW+5)-1:0]                mean_result_o,  //to layernorm
    // output wire                                       mean_result_valid_o
    // output wire [NUM_PATCH*BW-1:0]                    dmax_result_o,  //to softmax
    // output wire                                       dmax_result_valid_o
    );

reg       bias_or_not_delay             [2:0];
reg [3:0] accu_result_trunc_select_delay[3:0]; 
reg [2:0] bias_point_offset_delay       [2:0];
genvar i;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        bias_or_not_delay[0] <= 1'b0;
        accu_result_trunc_select_delay[0] <= 'd0;
        bias_point_offset_delay[0] <= 'd0;
    end
    else begin
        bias_or_not_delay[0] <= bias_or_not_i;
        accu_result_trunc_select_delay[0] <= accu_result_trunc_select_i;
        bias_point_offset_delay[0] <= bias_point_offset_i;
    end
end
generate
    for ( i=1; i<3; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                bias_or_not_delay[i] <= 1'b0;
                bias_point_offset_delay[i] <= 'd0;
            end
            else begin
                bias_or_not_delay[i] <= bias_or_not_delay[i-1];
                bias_point_offset_delay[i] <= bias_point_offset_delay[i-1];
            end
        end
    end
endgenerate
generate
    for ( i=1; i<4; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                accu_result_trunc_select_delay[i] <= 'd0;
            end
            else begin
                accu_result_trunc_select_delay[i] <= accu_result_trunc_select_delay[i-1];
            end
        end
    end
endgenerate

wire   mm_core_din_valid;
wire   rd_bias_en;
// wire   accu_cmp;

mm_compute_ctrl #(
    .INPUT_LENGTH     ( NUM_ICHL_GROUP   ),
    .OUTPUT_LENGTH    ( NUM_OCHL_GROUP   ),
    .INPUT_RAM_DEPTH  ( INPUT_RAM_DEPTH  ),
    .WEIGHT_RAM_DEPTH ( WEIGHT_RAM_DEPTH ),
    .BIAS_RAM_DEPTH   ( BIAS_RAM_DEPTH   )
)u_mm_compute_ctrl(
    .clk                     ( clk                 ),
    .rstn                    ( rstn                ),
    .num_ichl_group_i        ( num_ichl_group_i    ),
    .num_ochl_group_i        ( num_ochl_group_i    ),
    // .input_rd_select_i       ( input_rd_select_i   ),
    // .weight_rd_select_i      ( weight_rd_select_i  ),
    .input_rd_allowed_i      ( input_rd_allowed_i  ),
    .weight_rd_allowed_i     ( weight_rd_allowed_i ),
    .bias_rd_allowed_i       ( bias_rd_allowed_i   ),
    .bias_or_not_i           ( bias_or_not_delay[1]),
        
    .rd_buffer_en_o          ( rd_buffer_en_o      ),
    .rd_bias_en_o            ( rd_bias_en_o        ),
    .input_rd_addr_o         ( input_rd_addr_o     ),
    .weight_rd_addr_o        ( weight_rd_addr_o    ),
    .bias_rd_addr_o          ( bias_rd_addr_o      ),
    // .input_rd_select_o       ( input_rd_select_o   ),
    // .weight_rd_select_o      ( weight_rd_select_o  ),
    .rd_buffer_cmp_o         ( rd_buffer_cmp_o     ),
    .rd_bias_cmp_o           ( rd_bias_cmp_o       ),
    .mm_core_din_valid_o     ( mm_core_din_valid   ),
    .accu_cmp_pre_o          ( accu_cmp_pre_o      ),
    .accu_cmp_o              ( accu_cmp_o          )
);

mm_core #(
    .NUM_PATCH ( NUM_PATCH  ),
    .NUM_ICHL  ( NUM_ICHL   ),
    .NUM_OCHL  ( NUM_OCHL   ),
    .BW        ( BW         ))
 u_mm_core (
    .clk                        ( clk                 ),
    .rstn                       ( rstn                ),
    .din_valid_i                ( mm_core_din_valid   ),
    .a_i                        ( mm_core_input_i     ),
    .b_i                        ( mm_core_weight_i    ),
    .accu_cmp_i                 ( accu_cmp_o          ),
    .accu_result_trunc_select_i ( accu_result_trunc_select_delay[3]      ),
    .bias_or_not_i              ( bias_or_not_delay[2]       ),
    .bias_i                     ( bias_i              ),
    .bias_point_offset_i        ( bias_point_offset_delay[2] ),
    // .relu_or_not_i              ( relu_or_not_i       ),
   
    .mm_result_o                ( mm_result_o         ),
    .mm_result_valid_pre_o      ( mm_result_valid_pre_o),
    .mm_result_valid_o          ( mm_result_valid_o   )
);


endmodule



