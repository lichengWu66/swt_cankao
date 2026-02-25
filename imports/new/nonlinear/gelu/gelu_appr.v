`timescale 1ns / 1ps
//`default_nettype none
module gelu_appr#(
    parameter BW_GELU_IN        = 'd8,  
    parameter BW_GELU_OUT       = 'd8
)(
    input wire                                            clk,
    input wire                                            rstn,
    input wire [BW_GELU_IN-1:0]                           gelu_din_i, 
    input wire                                            gelu_din_valid_i,   
    input wire [2:0]                                      point_pos_i, //0 1 3; 
    input wire [2:0]                                      trunc_select_i,//1 2 3 4 0      
                          
    output wire [BW_GELU_OUT-1:0]                         gelu_dout_o 
    // output wire                                           gelu_dout_valid_o 

    );
localparam _00_2266 = 25'b00_00111010000000100111010;
localparam _10_0982 = 25'b11_11100110110111000101111;
localparam _10_0414 = 25'b11_11110101011001101101000;
localparam _00_6914 = 25'b00_10110000111111111001011;
localparam _01_0617 = 25'b01_00001111110010111001001;
localparam _10_0373 = 25'b11_11110110011011100000001;
localparam _10_1700 = 25'b11_11010100011110101110001;
localparam _00_3457 = 25'b00_01011000011111111100101;
wire [BW_GELU_IN-1:0]    gelu_din_original;
assign gelu_din_original=(gelu_din_i[BW_GELU_IN-1]==0)?gelu_din_i:{gelu_din_i[BW_GELU_IN-1],~gelu_din_i[BW_GELU_IN-1-1:0]+1'b1};

//comparator
reg [BW_GELU_IN+4+1-1:0] mul_a_after_compare;
reg [24:0] mul_b_select;
always @(*) begin 
    if (gelu_din_valid_i) begin
       case (point_pos_i)
        'd0 : begin 
            if (gelu_din_original[BW_GELU_IN-1]) begin //<0
                if ((gelu_din_original[BW_GELU_IN-1-1:0] >= 'd3)||(gelu_din_original[BW_GELU_IN-1-1:0] == 'd0)) begin 
                    mul_a_after_compare = 'd0;
                    mul_b_select = 'd0;
                end else begin
                    mul_a_after_compare = {{1{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:0],{5{1'b0}}} + {{6{1'b0}}, 2'b10, 5'b00011};
                    mul_b_select = _10_0982;
                end
            end else begin
                if (gelu_din_original[BW_GELU_IN-1-1:0] >= 'd3) begin //>3
                    mul_a_after_compare = {{1{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{5{1'b0}}};
                    // mul_b_select = 'd1;
                    mul_b_select = 'd8388608;
                end else if (gelu_din_original[BW_GELU_IN-1-1:0] == 'd0) begin
                    mul_a_after_compare = 'd0;
                    mul_b_select = 'd0;
                end else begin
                    // mul_a_after_compare = {{1{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{5{1'b0}}}; 
                    // mul_b_select = _00_6914;
                    mul_a_after_compare = {{1{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{5{1'b0}}} + {{8{1'b1}},5'b10000};
                    mul_b_select = _01_0617;
                end
            end
        end
        
        'd1 : begin 
            if (gelu_din_original[BW_GELU_IN-1]) begin //<0
                if (gelu_din_original[BW_GELU_IN-1-1:1] >= 'd3) begin 
                    mul_a_after_compare = 'd0;
                    mul_b_select = 'd0;
                end else if (gelu_din_original[BW_GELU_IN-1-1:1] == 'd0) begin
                    mul_a_after_compare = {{2{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:1], gelu_din_i[0], {4{1'b0}}} + {{8{1'b0}}, 5'b11000};
                    mul_b_select = _00_2266;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:1] == 'd1) || (gelu_din_original[BW_GELU_IN-1-1:1] == 'd2 && gelu_din_original[0] == 'd0)) begin
                    mul_a_after_compare = {{2{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:1], gelu_din_i[0], {4{1'b0}}} + {{6{1'b0}}, 2'b10, 5'b00011};
                    mul_b_select = _10_0982;
                end else begin
                    mul_a_after_compare = {{2{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:1], gelu_din_i[0], {4{1'b0}}} + {{6{1'b0}}, 2'b11, 5'b00000};
                    mul_b_select = _10_0414;
                end
            end else begin
                if (gelu_din_original[BW_GELU_IN-1-1:1] >= 'd3) begin //>3
                    mul_a_after_compare = {{2{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{4{1'b0}}};
                    // mul_b_select = 'd1;
                    mul_b_select = 'd8388608;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:1] == 'd0)&&gelu_din_original[0]=='d1||(gelu_din_original[BW_GELU_IN-1-1:1] >= 'd1)) begin
                    mul_a_after_compare = {{2{1'b0}},gelu_din_i[BW_GELU_IN-1-1:1],gelu_din_i[0],{4{1'b0}}} + {{8{1'b1}},5'b10000};
                    mul_b_select = _01_0617;
                end else begin
                    mul_a_after_compare = {{2{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{4{1'b0}}}; 
                    mul_b_select = _00_6914;
                end
            end
        end

        'd2 : begin
            if (gelu_din_original[BW_GELU_IN-1]) begin //<0
                if (gelu_din_original[BW_GELU_IN-1-1:2] >= 'd3) begin 
                    mul_a_after_compare = 'd0;
                    mul_b_select = 'd0;
                end else if (gelu_din_original[BW_GELU_IN-1-1:2] == 'd0) begin
                    mul_a_after_compare = {{3{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:2], gelu_din_i[1:0],{3{1'b0}}} + {{8{1'b0}}, 5'b11000};
                    mul_b_select = _00_2266;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:2] == 'd1) || (gelu_din_original[BW_GELU_IN-1-1:2] == 'd2 && gelu_din_i[1:0] == 'd0)) begin
                    mul_a_after_compare = {{3{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:2], gelu_din_i[1:0],{3{1'b0}}} + {{6{1'b0}}, 2'b10, 5'b00011};
                    mul_b_select = _10_0982;
                end else begin
                    mul_a_after_compare = {{3{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:2], gelu_din_i[1:0],{3{1'b0}}} + {{6{1'b0}}, 2'b11, 5'b00000};
                    mul_b_select = _10_0414;
                end
            end else begin
                if (gelu_din_original[BW_GELU_IN-1-1:2] >= 'd3) begin //>3
                    mul_a_after_compare = {{3{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{3{1'b0}}};
                    // mul_b_select = 'd1;
                    mul_b_select = 'd8388608;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:2] == 'd0)&&(gelu_din_original[1:0]>='d2)||(gelu_din_original[BW_GELU_IN-1-1:2] >= 'd1)) begin
                    mul_a_after_compare = {{3{1'b0}},gelu_din_i[BW_GELU_IN-1-1:2],gelu_din_i[1:0],{3{1'b0}}} + {{8{1'b1}},5'b10000};
                    mul_b_select = _01_0617;
                end else begin
                    mul_a_after_compare = {{3{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],{3{1'b0}}}; 
                    mul_b_select = _00_6914;
                end
            end
        end

        'd3 : begin
            if (gelu_din_original[BW_GELU_IN-1]) begin //<0
                if (gelu_din_original[BW_GELU_IN-1-1:3] >= 'd3) begin 
                    mul_a_after_compare = 'd0;
                    mul_b_select = 'd0;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:3] == 'd0)&&(gelu_din_original[2:0]<='d6)) begin
                    mul_a_after_compare = {{4{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:3], gelu_din_i[2:0],2'b0} + {{8{1'b0}}, 5'b11000};
                    mul_b_select = _00_2266;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:3] == 'd1) || (gelu_din_original[BW_GELU_IN-1-1:3] == 'd2 && gelu_din_original[2:0] =='d0)||(gelu_din_original[BW_GELU_IN-1-1:3] == 'd0 && gelu_din_original[2:0]>'d6)) begin
                    mul_a_after_compare = {{4{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:3], gelu_din_i[2:0],2'b0} + {{6{1'b0}}, 2'b10, 5'b00011};
                    mul_b_select = _10_0982;
                end else begin
                    mul_a_after_compare = {{4{1'b1}}, gelu_din_i[BW_GELU_IN-1-1:3], gelu_din_i[2:0],2'b0} + {{6{1'b0}}, 2'b11, 5'b00000};
                    mul_b_select = _10_0414;
                end
            end else begin
                if (gelu_din_original[BW_GELU_IN-1-1:3] >= 'd3) begin //>3
                    mul_a_after_compare = {{4{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],2'b0};
                    // mul_b_select = 'd1;
                    mul_b_select = 'd8388608;
                end else if ((gelu_din_original[BW_GELU_IN-1-1:3] == 'd0)&&(gelu_din_original[2:0]>='d4)||(gelu_din_original[BW_GELU_IN-1-1:3] >= 'd1)) begin
                    mul_a_after_compare = {{4{1'b0}},gelu_din_i[BW_GELU_IN-1-1:4],gelu_din_i[3:0],2'b0} + {{8{1'b1}},5'b10000};
                    mul_b_select = _01_0617;
                end else begin
                    mul_a_after_compare = {{4{1'b0}},gelu_din_i[BW_GELU_IN-1-1:0],2'b0}; 
                    mul_b_select = _00_6914;
                end
            end
        end
        default: begin
            mul_a_after_compare = 'd0;
            mul_b_select        = 'd0;
        end
    endcase 
    end
    else begin
        mul_a_after_compare = 'd0;
        mul_b_select        = 'd0;
    end
end

wire [37:0] mul_out; //5+23 
mult_25x13 mult_25x13_inst (
  .CLK(clk),  // input wire CLK
  .A(mul_b_select),      // input wire [24 : 0] A
  .B(mul_a_after_compare),      // input wire [12 : 0] B
  .CE(gelu_din_valid_i),    // input wire CE
  .P(mul_out)      // output wire [37 : 0] P
);
reg gelu_din_valid_d1;
// reg gelu_din_valid_d0;
reg [BW_GELU_IN-1:0] gelu_din_original_d1;
// reg [BW_GELU_IN-1:0] gelu_din_original_d0;
reg [2:0] point_pos_d1;
// reg [2:0] point_pos_d0;
reg [37:0] mul_out_minus;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        gelu_din_valid_d1 <= 'd0;
        // gelu_din_valid_d0 <= 'd0;
    end
    else begin
        // gelu_din_valid_d0 <= gelu_din_valid_i;
        gelu_din_valid_d1 <= gelu_din_valid_i;
    end
end
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        gelu_din_original_d1 <= 'd0;
        // gelu_din_original_d0 <= 'd0;
    end
    else begin
        // gelu_din_original_d0 <= gelu_din_original;
        gelu_din_original_d1 <= gelu_din_original;
    end
end
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        point_pos_d1 <= 'd0;
        // point_pos_d0 <= 'd0;
    end
    else begin
        // point_pos_d0 <= point_pos_i;
        point_pos_d1 <= point_pos_i;
    end
end
always @(*) begin 
    if (gelu_din_valid_d1) begin
       case (point_pos_d1)
        'd0 : begin 
            if (gelu_din_original_d1[BW_GELU_IN-1]) begin //<0
                if ((gelu_din_original_d1[BW_GELU_IN-1-1:0] >= 'd3)||(gelu_din_original_d1[BW_GELU_IN-1-1:0] == 'd0)) begin 
                    mul_out_minus = 'd0;
                end else begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_0373,5'b0};
                end
            end else begin
                if (gelu_din_original_d1[BW_GELU_IN-1-1:0] >= 'd3) begin //>3
                    mul_out_minus = mul_out;
                end else if (gelu_din_original_d1[BW_GELU_IN-1-1:0] == 'd0) begin
                    mul_out_minus = 'd0;
                end else begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b0}},_00_3457,5'b0};
                end
            end
        end
        
        'd1 : begin 
            if (gelu_din_original_d1[BW_GELU_IN-1]) begin //<0
                if (gelu_din_original_d1[BW_GELU_IN-1-1:1] >= 'd3) begin 
                    mul_out_minus = 'd0;
                end else if (gelu_din_original_d1[BW_GELU_IN-1-1:1] == 'd0) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_1700,5'b0};
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:1] == 'd1) || (gelu_din_original_d1[BW_GELU_IN-1-1:1] == 'd2 && gelu_din_original_d1[0] == 'd0)) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_0373,5'b0};
                end else begin
                    mul_out_minus = mul_out;
                end
            end else begin
                if (gelu_din_original_d1[BW_GELU_IN-1-1:1] >= 'd3) begin //>3
                     mul_out_minus = mul_out;
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:1] == 'd0)&&gelu_din_original_d1[0]=='d1||(gelu_din_original_d1[BW_GELU_IN-1-1:1] >= 'd1)) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b0}},_00_3457,5'b0};
                end else begin
                    mul_out_minus = mul_out;
                end
            end
        end

        'd2 : begin 
            if (gelu_din_original_d1[BW_GELU_IN-1]) begin //<0
                if (gelu_din_original_d1[BW_GELU_IN-1-1:2] >= 'd3) begin 
                    mul_out_minus = 'd0;
                end else if (gelu_din_original_d1[BW_GELU_IN-1-1:2] == 'd0) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_1700,5'b0};
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:2] == 'd1) || (gelu_din_original_d1[BW_GELU_IN-1-1:2] == 'd2 && gelu_din_original_d1[1:0] == 'd0)) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_0373,5'b0};
                end else begin
                    mul_out_minus = mul_out;
                end
            end else begin
                if (gelu_din_original_d1[BW_GELU_IN-1-1:2] >= 'd3) begin //>3
                     mul_out_minus = mul_out;
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:2] == 'd0)&&gelu_din_original_d1[1:0]>='d2||(gelu_din_original_d1[BW_GELU_IN-1-1:2] >= 'd1)) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b0}},_00_3457,5'b0};
                end else begin
                    mul_out_minus = mul_out;
                end
            end
        end

        'd3 : begin
            if (gelu_din_original_d1[BW_GELU_IN-1]) begin //<0
                if (gelu_din_original_d1[BW_GELU_IN-1-1:3] >= 'd3) begin 
                    mul_out_minus = 'd0;
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:3] == 'd0)&&(gelu_din_original_d1[2:0]<='d6)) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_1700,5'b0};
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:3] == 'd1) || (gelu_din_original_d1[BW_GELU_IN-1-1:3] == 'd2 && gelu_din_original_d1[2:0] =='d0)||(gelu_din_original_d1[BW_GELU_IN-1-1:3] == 'd0 && gelu_din_original_d1[2:0]>'d6)) begin
                     mul_out_minus = mul_out + {{(38-25-5){1'b1}},_10_0373,5'b0};
                end else begin
                     mul_out_minus = mul_out;
                end
            end else begin
                if (gelu_din_original_d1[BW_GELU_IN-1-1:3] >= 'd3) begin //>3
                    mul_out_minus = mul_out;
                end else if ((gelu_din_original_d1[BW_GELU_IN-1-1:3] == 'd0)&&(gelu_din_original_d1[2:0]>='d4)||(gelu_din_original_d1[BW_GELU_IN-1-1:3] >= 'd1)) begin
                    mul_out_minus = mul_out + {{(38-25-5){1'b0}},_00_3457,5'b0};
                end else begin
                    mul_out_minus = mul_out;
                end
            end
        end
        default: begin
            mul_out_minus =  'd0;
        end
    endcase 
    end
    else begin
        mul_out_minus =  'd0;
    end
end
reg [BW_GELU_OUT-1:0]  gelu_out;
// reg                    gelu_out_valid;

reg [2:0] trunc_select_d1;
// reg trunc_select_d0;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        trunc_select_d1 <= 'd0;
        // trunc_select_d0 <= 'd0;
    end
    else begin
        // trunc_select_d0 <= trunc_select_i;
        trunc_select_d1 <= trunc_select_i;
    end
end

reg carry_bit;
reg carry_bit_1;
//没有扩展符号位
always @(*) begin
    case (trunc_select_d1)
    'd0: begin
        carry_bit   = mul_out_minus[37]?(mul_out_minus[27]&(|mul_out_minus[27:0])):mul_out_minus[27];
        carry_bit_1 = mul_out_minus[28]?carry_bit:(mul_out_minus[27]&(|mul_out_minus[26:0]));
        gelu_out    = {mul_out_minus[37],mul_out_minus[28+:7]}+carry_bit_1;
    end
    'd1: begin
        carry_bit   = mul_out_minus[37]?(mul_out_minus[26]&(|mul_out_minus[26:0])):mul_out_minus[26];
        carry_bit_1 = mul_out_minus[27]?carry_bit:(mul_out_minus[26]&(|mul_out_minus[25:0]));
        gelu_out    = {mul_out_minus[37],mul_out_minus[28+:6],mul_out_minus[27-:1]}+carry_bit_1;
    end
    'd2: begin
        carry_bit   = mul_out_minus[37]?(mul_out_minus[25]&(|mul_out_minus[25:0])):mul_out_minus[25];
        carry_bit_1 = mul_out_minus[26]?carry_bit:(mul_out_minus[25]&(|mul_out_minus[24:0]));
        gelu_out    = {mul_out_minus[37],mul_out_minus[28+:5],mul_out_minus[27-:2]}+carry_bit_1;
    end
    'd3: begin
        carry_bit   = mul_out_minus[37]?(mul_out_minus[24]&(|mul_out_minus[24:0])):mul_out_minus[24];
        carry_bit_1 = mul_out_minus[25]?carry_bit:(mul_out_minus[24]&(|mul_out_minus[23:0]));
        gelu_out    = {mul_out_minus[37],mul_out_minus[28+:4],mul_out_minus[27-:3]}+carry_bit_1;
    end
    'd4: begin
        carry_bit   = mul_out_minus[37]?(mul_out_minus[23]&(|mul_out_minus[23:0])):mul_out_minus[23];
        carry_bit_1 = mul_out_minus[24]?carry_bit:(mul_out_minus[23]&(|mul_out_minus[22:0]));
        gelu_out    = {mul_out_minus[37],mul_out_minus[28+:3],mul_out_minus[27-:4]}+carry_bit_1;
    end
    default: begin
        carry_bit = 'd0;
        carry_bit_1 = 'd0;
        gelu_out = 'd0;
    end
    endcase
end
assign gelu_dout_o = gelu_out;
// assign gelu_dout_valid_o = gelu_din_valid_d1;

// //truncatate: truncatate to 8 bits(四舍五入)
// reg carry_bit;    //根据正负和截掉的最高位判断是否进位
// always @( *) begin
//     case (accu_result_trunc_select_i)
//         'd4: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[3]&(|accu_result_add_bias[3:0])) : accu_result_add_bias[3];
//         'd5: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[4]&(|accu_result_add_bias[4:0])) : accu_result_add_bias[4];
//         'd6: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[5]&(|accu_result_add_bias[5:0])) : accu_result_add_bias[5];
//         'd7: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[6]&(|accu_result_add_bias[6:0])) : accu_result_add_bias[6];
//         'd8: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[7]&(|accu_result_add_bias[7:0])) : accu_result_add_bias[7];
//         'd9: carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[8]&(|accu_result_add_bias[8:0])) : accu_result_add_bias[8];
//         'd10:carry_bit = accu_result_add_bias[(5+BW)-1]? (accu_result_add_bias[9]&(|accu_result_add_bias[9:0])) : accu_result_add_bias[9];
//         default: carry_bit = 'd0;
//     endcase
// end

// reg [BW_BIAS+1-1:0]   trunc_round;  //进位，并扩展符号位（防止溢出）
// always @( *) begin
//     case (accu_result_trunc_select_i)
//         'd4: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[4+:(BW_BIAS-1)]} + carry_bit;
//         'd5: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[5+:(BW_BIAS-1)]} + carry_bit;
//         'd6: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[6+:(BW_BIAS-1)]} + carry_bit;
//         'd7: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[7+:(BW_BIAS-1)]} + carry_bit;
//         'd8: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[8+:(BW_BIAS-1)]} + carry_bit;
//         'd9: trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[9+:(BW_BIAS-1)]} + carry_bit;
//         'd10:trunc_round = {accu_result_add_bias[(5+BW)-1], accu_result_add_bias[(5+BW)-1], accu_result_add_bias[10+:(BW_BIAS-1)]}+ carry_bit;
//         default: trunc_round = 'd0;
//     endcase
// end
// assign accu_result_truncated = {trunc_round[BW_BIAS+1-1],trunc_round[6:0]};

endmodule
