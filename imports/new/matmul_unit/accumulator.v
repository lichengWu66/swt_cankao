`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/21 20:41:05
// Design Name: 
// Module Name: accumulator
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

module accumulator#(
    parameter   NUM_ICHL = 16,
    parameter   BW       = 20,       //after mac,BW+BW+4
    parameter   BW_BIAS  = 8
)(
    input wire                                 clk,
    input wire                                 rstn,

    input wire                                 accu_en_i,
    input wire [BW-1:0]                        accu_din_i,
    input wire                                 accu_cmp_i,  //one output tile compute over signal
    
    input wire [3:0]                           accu_result_trunc_select_i,
    input wire                                 bias_or_not_i,
    input wire [BW_BIAS-1:0]                   bias_i,
    input wire [2:0]                           bias_point_offset_i,
    // input wire                                 relu_or_not_i,

    output wire                                accu_result_valid_pre_o,
    output wire                                accu_result_valid_o,  
    output wire [BW_BIAS-1:0]                  accu_result_o
    );

reg [(4+BW)-1:0]      accu_reg;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_reg <= 'd0;
    end
    else if(accu_cmp_i)begin
        accu_reg <= 'd0;
    end
    else if(accu_en_i)begin
        accu_reg <= accu_reg + {{4{accu_din_i[BW-1]}},accu_din_i};
    end
end

reg [(4+BW)-1:0]      accu_result;     
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_result <= 'd0;
    end
    else if(accu_cmp_i)begin
        accu_result <= accu_reg + {{4{accu_din_i[BW-1]}},accu_din_i};
    end
end         

reg add_bias_en;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        add_bias_en <= 'd0;
    end
    else begin
        add_bias_en <= accu_cmp_i;
    end
end

// add bias
reg [(4+BW)-1:0]      bias_extend;
reg [(5+BW)-1:0]      accu_result_add_bias;
always @( *) begin
    case (bias_point_offset_i)
        'd0: bias_extend = {{16{bias_i[BW_BIAS-1]}},bias_i};
        'd1: bias_extend = {{15{bias_i[BW_BIAS-1]}},bias_i,1'b0};
        'd2: bias_extend = {{14{bias_i[BW_BIAS-1]}},bias_i,2'b0};
        'd3: bias_extend = {{13{bias_i[BW_BIAS-1]}},bias_i,3'b0};
        'd4: bias_extend = {{12{bias_i[BW_BIAS-1]}},bias_i,4'b0};
        'd5: bias_extend = {{11{bias_i[BW_BIAS-1]}},bias_i,5'b0};
        'd6: bias_extend = {{10{bias_i[BW_BIAS-1]}},bias_i,6'b0};
        'd7: bias_extend = {{ 9{bias_i[BW_BIAS-1]}},bias_i,7'b0};
    endcase
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_result_add_bias <= 'd0;
    end
    else if(add_bias_en)begin
        if(bias_or_not_i)begin
            accu_result_add_bias <= {accu_result[(4+BW)-1],accu_result} +  {bias_extend[(4+BW)-1],bias_extend};
        end
        else begin
            accu_result_add_bias <= {accu_result[(4+BW)-1],accu_result};
        end
    end
end

// wire [BW_BIAS-1:0]      accu_result_truncated;
//truncatate: truncatate to 8 bits(向下取整)
// always @( *) begin
//     case (accu_result_trunc_select_i)
//         'd4:  accu_result_truncated =  {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[4+:(BW_BIAS-1)]};
//         'd5:  accu_result_truncated =  {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[5+:(BW_BIAS-1)]};
//         'd6:  accu_result_truncated =  {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[6+:(BW_BIAS-1)]};
//         'd7:  accu_result_truncated =  {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[7+:(BW_BIAS-1)]};
//         'd8:  accu_result_truncated =  {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[8+:(BW_BIAS-1)]};
//         'd9:  accu_result_truncated =  {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[9+:(BW_BIAS-1)]};
//         'd10:  accu_result_truncated = {accu_result_add_bias[(5+BW)-1],accu_result_add_bias[10+:(BW_BIAS-1)]};
//         default: accu_result_truncated = 'd0;
//     endcase
// end

//truncatate: truncatate to 8 bits(四舍五入)
reg carry_bit;    //根据正负和截掉的最高位判断是否进位
always @( *) begin
    case (accu_result_trunc_select_i)
        'd2: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[1]&(|accu_result_add_bias[1:0])) : accu_result_add_bias[1];
        'd4: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[3]&(|accu_result_add_bias[3:0])) : accu_result_add_bias[3];
        'd5: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[4]&(|accu_result_add_bias[4:0])) : accu_result_add_bias[4];
        'd6: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[5]&(|accu_result_add_bias[5:0])) : accu_result_add_bias[5];
        'd7: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[6]&(|accu_result_add_bias[6:0])) : accu_result_add_bias[6];
        'd8: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[7]&(|accu_result_add_bias[7:0])) : accu_result_add_bias[7];
        'd9: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[8]&(|accu_result_add_bias[8:0])) : accu_result_add_bias[8];
        'd10:carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[9]&(|accu_result_add_bias[9:0])) : accu_result_add_bias[9];
        default: carry_bit = 'd0;
    endcase
end

reg carry_bit_1;  //实现python中的round判断（银行家舍入法）
always @( *) begin
    case (accu_result_trunc_select_i)
        'd2: carry_bit_1 = (accu_result_add_bias[2])?  carry_bit : (accu_result_add_bias[1]&(|accu_result_add_bias[0:0]));
        'd4: carry_bit_1 = (accu_result_add_bias[4])?  carry_bit : (accu_result_add_bias[3]&(|accu_result_add_bias[2:0]));
        'd5: carry_bit_1 = (accu_result_add_bias[5])?  carry_bit : (accu_result_add_bias[4]&(|accu_result_add_bias[3:0]));
        'd6: carry_bit_1 = (accu_result_add_bias[6])?  carry_bit : (accu_result_add_bias[5]&(|accu_result_add_bias[4:0]));
        'd7: carry_bit_1 = (accu_result_add_bias[7])?  carry_bit : (accu_result_add_bias[6]&(|accu_result_add_bias[5:0]));
        'd8: carry_bit_1 = (accu_result_add_bias[8])?  carry_bit : (accu_result_add_bias[7]&(|accu_result_add_bias[6:0]));
        'd9: carry_bit_1 = (accu_result_add_bias[9])?  carry_bit : (accu_result_add_bias[8]&(|accu_result_add_bias[7:0]));
        'd10:carry_bit_1 = (accu_result_add_bias[10])? carry_bit : (accu_result_add_bias[9]&(|accu_result_add_bias[8:0]));
        default: carry_bit_1 = 'd0;
    endcase
end

reg [BW_BIAS+1-1:0]   trunc_round;  //进位，并扩展符号位（防止溢出）
always @( *) begin
    case (accu_result_trunc_select_i)
        'd2: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[2+:(BW_BIAS-1)]} + carry_bit_1;
        'd4: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[4+:(BW_BIAS-1)]} + carry_bit_1;
        'd5: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[5+:(BW_BIAS-1)]} + carry_bit_1;
        'd6: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[6+:(BW_BIAS-1)]} + carry_bit_1;
        'd7: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[7+:(BW_BIAS-1)]} + carry_bit_1;
        'd8: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[8+:(BW_BIAS-1)]} + carry_bit_1;
        'd9: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[9+:(BW_BIAS-1)]} + carry_bit_1;
        'd10:trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[10+:(BW_BIAS-1)]}+ carry_bit_1;
        default: trunc_round = 'd0;
    endcase
end
// assign accu_result_truncated = {trunc_round[BW_BIAS+1-1],trunc_round[6:0]};
assign accu_result_o = {trunc_round[BW_BIAS+1-1],trunc_round[6:0]};


reg accu_bias_result_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        accu_bias_result_valid <= 1'b0;
    end
    else begin
        accu_bias_result_valid <= add_bias_en;
    end
end
assign accu_result_valid_o = accu_bias_result_valid;
assign accu_result_valid_pre_o = add_bias_en;

// relu
// assign accu_result_o = accu_result_add_bias[BW_BIAS-1]? 'd0 : accu_result_add_bias;

// assign accu_result_o = accu_result_truncated;

endmodule
