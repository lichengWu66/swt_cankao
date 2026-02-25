`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/07 19:40:19
// Design Name: 
// Module Name: exp_sum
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

module exp_sum#(
    parameter  NUM_DATA    = 49,
    parameter  BW_EXP      = 36,    
    parameter  BW_SUM      = 16     //Q6.10
)(
    input wire                             clk,
    input wire                             rstn,
    input wire [NUM_DATA*BW_EXP-1:0]       exp_din_i,            
    input wire                             exp_din_valid_i,

    output wire [BW_SUM-1:0]               sum_dout_o,
    output wire                            sum_dout_valid_o
    );

localparam BW_SUM_S1 = BW_EXP + 1;
localparam BW_SUM_S2 = BW_EXP + 2;
localparam BW_SUM_S3 = BW_EXP + 3;
localparam BW_SUM_S4 = BW_EXP + 4;
localparam BW_SUM_S5 = BW_EXP + 5;
localparam BW_SUM_S6 = BW_EXP + 6;

wire [BW_EXP-1:0]     exp_din_split[NUM_DATA-1:0];

genvar m;
generate
    for (m=0; m<NUM_DATA; m=m+1) begin
        assign exp_din_split[m] = exp_din_i[m*BW_EXP+:BW_EXP];
    end
endgenerate

/* ----------------------------------------- adder tree ----------------------------------------- */
wire [BW_SUM_S1-1:0] dsum_s1 [24-1:0];   //Q2.35
wire [BW_SUM_S2-1:0] dsum_s2 [12-1:0];   //Q3.35
wire [BW_SUM_S3-1:0] dsum_s3 [6-1:0];    //Q4.35
wire [BW_SUM_S4-1:0] dsum_s4 [4-1:0];    //Q5.35
wire [BW_SUM_S5-1:0] dsum_s5 [2-1:0];    //Q6.35
wire [BW_SUM_S6-1:0] dsum_s6 ;           //Q7.35
reg                dsum_valid;

/* --------------------------------- stage1 --------------------------------- */
generate
    for ( m=0 ; m<24; m=m+1) begin
        assign dsum_s1[m] = exp_din_split[m] + exp_din_split[m+24];
    end
endgenerate
/* --------------------------------- stage2 --------------------------------- */
generate
    for ( m=0 ; m<12; m=m+1) begin
        assign dsum_s2[m] = dsum_s1[m] + dsum_s1[m+12];
    end
endgenerate
/* --------------------------------- stage3 --------------------------------- */
generate
    for ( m=0 ; m<6; m=m+1) begin
        assign dsum_s3[m] = dsum_s2[m] + dsum_s2[m+6];
    end
endgenerate

reg [BW_SUM_S3-1:0] dsum_s3_1 [6-1:0];
generate
    for ( m=0 ; m<6; m=m+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                dsum_s3_1[m] <= 'd0;
            end
            else begin
                dsum_s3_1[m] <= dsum_s3[m];
            end
        end
    end
endgenerate

/* --------------------------------- stage4 --------------------------------- */
generate
    for ( m=0 ; m<3; m=m+1) begin
        assign dsum_s4[m] = dsum_s3_1[m] + dsum_s3_1[m+3];
    end
endgenerate

reg [BW_SUM_S4-1:0]   deum_s4_3_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        deum_s4_3_d1 <= 'd0; 
    end
    else begin
        deum_s4_3_d1 <= {4'b0,exp_din_split[NUM_DATA-1]};
    end
end
// assign dsum_s4[3] = {4'b0,exp_din_split[NUM_DATA-1]};

/* --------------------------------- stage5 --------------------------------- */
// generate
//     for ( m=0 ; m<2; m=m+1) begin
//         assign dsum_s5[m] = dsum_s4[m] + dsum_s4[m+2];
//     end
// endgenerate
assign dsum_s5[0] = (dsum_valid)? (dsum_s4[0] + dsum_s4[2]):'d0;
assign dsum_s5[1] = (dsum_valid)? (dsum_s4[1] + deum_s4_3_d1):'d0;

/* --------------------------------- stage6 --------------------------------- */
assign dsum_s6 = dsum_s5[0] + dsum_s5[1];


// reg [BW_SUM_S6-1:0]  dsum_reg;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         dsum_reg <= 'd0;
//     end
//     else if(exp_din_valid_i)begin
//         dsum_reg <= dsum_s6;
//     end
//     else begin
//         dsum_reg <= 'd0;
//     end
// end
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        dsum_valid <= 1'b0;
    end
    else begin
        dsum_valid <= exp_din_valid_i;
    end
end

// assign sum_dout_o = dsum_reg[40:25];   //由Q7.35截位到Q6.10  (整数部分不超过49，因此6比特)
// assign sum_dout_o = dsum_reg[24]?  (dsum_reg[40:25]+1'b1) : dsum_reg[40:25];   //由Q7.35截位到Q6.10  (整数部分不超过49，因此6比特)   四舍五入
assign sum_dout_o = dsum_s6[24]?  (dsum_s6[40:25]+1'b1) : dsum_s6[40:25];   //由Q7.35截位到Q6.10  (整数部分不超过49，因此6比特)   四舍五入
assign sum_dout_valid_o = dsum_valid;

endmodule
