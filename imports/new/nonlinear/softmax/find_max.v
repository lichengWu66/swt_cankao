`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/05 11:42:18
// Design Name: 
// Module Name: find_max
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

module find_max#(
    parameter  NUM_DATA    = 49,
    parameter  BW_DATA     = 8
)(
    input wire                           clk,
    input wire                           rstn,
    input wire [NUM_DATA*BW_DATA-1:0]    din_i,        
    input wire                           din_valid_i,                   
      
    output wire [BW_DATA-1:0]            dmax_o,      
    output wire                          dmax_valid_o
    );

genvar m;

// reg [NUM_DATA*BW_DATA-1:0]      din_d1;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         din_d1 <= 'd0;
//     end
//     else if(din_valid_i)begin
//         din_d1 <= din_i;
//     end
//     else begin
//         din_d1 <= 'd0;
//     end
// end

wire [BW_DATA-1:0]     din_split[NUM_DATA-1:0];
generate
    for (m=0; m<NUM_DATA; m=m+1) begin
        assign din_split[m] = din_i[m*BW_DATA+:BW_DATA];
    end
endgenerate

/* ----------------------------------------- compare tree ----------------------------------------- */
wire [BW_DATA-1:0] dmax_s1 [24-1:0];
wire [BW_DATA-1:0] dmax_s2 [12-1:0];
wire [BW_DATA-1:0] dmax_s3 [6-1:0];
wire [BW_DATA-1:0] dmax_s4 [4-1:0];
wire [BW_DATA-1:0] dmax_s5 [2-1:0];
wire [BW_DATA-1:0] dmax_s6 ;


/* --------------------------------- stage1 --------------------------------- */
generate
    for (m = 0; m < 24; m = m + 1) begin
        comparator #(.BW_DATA(BW_DATA)) 
        u_comparator_l1 (
            .clk        ( clk              ),
            .rstn       ( rstn             ),
            .data1      ( din_split[m]     ),
            .data2      ( din_split[m+24]  ),
            .max        ( dmax_s1[m]       )
        );
    end
endgenerate
/* --------------------------------- stage2 --------------------------------- */
generate
    for (m = 0; m < 12; m = m + 1) begin
        comparator #(.BW_DATA(BW_DATA)) 
        u_comparator_l2 (
            .clk        ( clk              ),
            .rstn       ( rstn             ),
            .data1      ( dmax_s1[m]       ),
            .data2      ( dmax_s1[m+12]    ),
            .max        ( dmax_s2[m]       )
        );
    end
endgenerate
/* --------------------------------- stage3 --------------------------------- */
generate
    for (m = 0; m < 6; m = m + 1) begin
        comparator #(.BW_DATA(BW_DATA)) 
        u_comparator_l3 (
            .clk        ( clk              ),
            .rstn       ( rstn             ),
            .data1      ( dmax_s2[m]       ),
            .data2      ( dmax_s2[m+6]     ),
            .max        ( dmax_s3[m]       )
        );
    end
endgenerate

//delay 1 cycle
// reg [BW_DATA-1:0] dmax_s3_d1 [6-1:0];
// generate
//     for (m=0; m<6; m=m+1) begin
//         always @(posedge clk or negedge rstn) begin
//             if(!rstn)begin
//                 dmax_s3_d1[m] <= 'd0;
//             end
//             else begin
//                 dmax_s3_d1[m] <= dmax_s3[m];
//             end
//         end
//     end
// endgenerate

/* --------------------------------- stage4 --------------------------------- */
generate
    for (m = 0; m < 3; m = m + 1) begin
        comparator #(.BW_DATA(BW_DATA)) 
        u_comparator_l4 (
            .clk        ( clk              ),
            .rstn       ( rstn             ),
            .data1      ( dmax_s3[m]       ),
            .data2      ( dmax_s3[m+3]     ),
            .max        ( dmax_s4[m]       )
        );
    end
endgenerate

assign dmax_s4[3] = din_split[NUM_DATA-1];
reg [BW_DATA-1:0] dmax_s4_d1 [4-1:0];
generate
    for (m=0; m<4; m=m+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                dmax_s4_d1[m] <= 'd0;
            end
            else begin
                dmax_s4_d1[m] <= dmax_s4[m];
            end
        end
    end
endgenerate

/* --------------------------------- stage5 --------------------------------- */
generate
    for (m = 0; m < 2; m = m + 1) begin
        comparator #(.BW_DATA(BW_DATA)) 
        u_comparator_l5 (
            .clk        ( clk              ),
            .rstn       ( rstn             ),
            .data1      ( dmax_s4_d1[m]    ),
            .data2      ( dmax_s4_d1[m+2]  ),
            .max        ( dmax_s5[m]       )
        );
    end
endgenerate
/* --------------------------------- stage6 --------------------------------- */
comparator #(.BW_DATA(BW_DATA)) 
u_comparator_l6 (
    .clk        ( clk              ),
    .rstn       ( rstn             ),
    .data1      ( dmax_s5[0]       ),
    .data2      ( dmax_s5[1]       ),
    .max        ( dmax_s6          )
);

// reg [BW_DATA-1:0]  dmax_reg;
reg                dmax_valid;
// reg                dmax_valid_d1;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         dmax_reg <= 'd0;
//     end
//     else if(din_valid_i)begin
//         dmax_reg <= dmax_s6;
//     end
//     else begin
//         dmax_reg <= 'd0;
//     end
// end
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        dmax_valid <= 1'b0;
        // dmax_valid_d1 <= 1'b0;
    end
    else begin
        dmax_valid <= din_valid_i;
        // dmax_valid_d1 <= dmax_valid;
    end
end

assign dmax_o = dmax_s6;
assign dmax_valid_o = dmax_valid;

endmodule
