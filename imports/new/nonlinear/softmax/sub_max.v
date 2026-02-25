`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/07 12:44:34
// Design Name: 
// Module Name: sub_max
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

module sub_max#(
    parameter  NUM_DATA    = 49,
    parameter  BW_DATA     = 8,
    parameter  BW_SUB      = 9
)(
    input wire                                  clk,
    input wire                                  rstn,
    input wire [NUM_DATA*BW_DATA-1:0]           sm_din_i,   //signed Q6.2 Q7.1 
    input wire [BW_DATA-1:0]                    dmax_i,     //signed
    input wire                                  dmax_valid_i,
     
    output wire [NUM_DATA*BW_SUB-1:0]           sub_max_dout_o,      //unsigned
    output wire                                 sub_max_dout_valid_o
    );

reg [NUM_DATA*BW_SUB-1:0]     sub_max_dout;

genvar i;

//for test
// wire [BW_DATA-1:0]     din_split[NUM_DATA-1:0];
// generate
//     for (i=0; i<NUM_DATA; i=i+1) begin
//         assign din_split[i] = sm_din_i[i*BW_DATA+:BW_DATA];
//     end
// endgenerate

generate
    for ( i=0 ; i<NUM_DATA; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                sub_max_dout[BW_SUB*(i+1)-1:BW_SUB*i] <= 'd0;
            end
            else if(dmax_valid_i)begin
                sub_max_dout[BW_SUB*(i+1)-1:BW_SUB*i] <= {sm_din_i[BW_DATA*(i+1)-1],sm_din_i[BW_DATA*(i+1)-1:BW_DATA*i]} - {dmax_i[BW_DATA-1],dmax_i};
            end
            else begin
                sub_max_dout[BW_SUB*(i+1)-1:BW_SUB*i] <= 'd0;
            end
        end
    end
endgenerate
assign sub_max_dout_o = sub_max_dout;

//for test
// wire [BW_SUB-1:0]     dout_split[NUM_DATA-1:0];
// generate
//     for (i=0; i<NUM_DATA; i=i+1) begin
//         assign dout_split[i] = sub_max_dout[i*BW_SUB+:BW_SUB];
//     end
// endgenerate

// genvar i;
// generate
//     for ( i=0 ; i<NUM_DATA; i=i+1) begin
//     sub_signed_8b  u_sub_signed_8b (
//         .clk                     ( clk                                       ),
//         .rstn                    ( rstn                                      ),
//         .data1_i                 ( sm_din_i[BW_DATA*(i+1)-1:BW_DATA*i]       ),
//         .data2_i                 ( dmax_i                                    ),
//         .din_valid_i             ( dmax_valid_i                              ),

//         .sub_o                   ( sub_max_dout_o[BW_DATA*(i+1)-1:BW_DATA*i] )
//     );
//     end
// endgenerate

//delay 1 cycle
reg sub_max_dout_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        sub_max_dout_valid <= 1'b0;
    end
    else begin
        sub_max_dout_valid <= dmax_valid_i;
    end
end
assign sub_max_dout_valid_o = sub_max_dout_valid;

endmodule
