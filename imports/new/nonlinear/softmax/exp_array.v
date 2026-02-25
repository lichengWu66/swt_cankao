`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/18 19:34:11
// Design Name: 
// Module Name: exp_array_49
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

module exp_array#(
    parameter  NUM_DATA      = 49,
    parameter  BW_SUB        = 9,
    parameter  BW_EXP        = 36 
)(
    input wire                                   clk,
    input wire                                   rstn,
    input wire [NUM_DATA*BW_SUB-1:0]             exp_din_i,
    input wire                                   exp_din_valid_i,

    input wire [1:0]                             sm_in_point_pos_i,
        
    output wire [NUM_DATA*BW_EXP-1:0]            exp_dout_o,
    output wire                                  exp_dout_valid_o                      
    );

reg exp_lut_rd_en_1;
reg exp_lut_rd_en_2;
reg exp_lut_rd_en_3;

always @( *) begin
    case (sm_in_point_pos_i)
        'd1: begin exp_lut_rd_en_1 = 1'b0;           exp_lut_rd_en_2 = exp_din_valid_i;exp_lut_rd_en_3 = 1'b0; end
        'd2: begin exp_lut_rd_en_1 = exp_din_valid_i;exp_lut_rd_en_2 = 1'b0;           exp_lut_rd_en_3 = 1'b0; end
        'd3: begin exp_lut_rd_en_1 = 'd0;            exp_lut_rd_en_2 = 1'b0;           exp_lut_rd_en_3 = exp_din_valid_i; end
        default: begin exp_lut_rd_en_1 = 1'b0;       exp_lut_rd_en_2 = 1'b0;           exp_lut_rd_en_3 = 1'b0; end
    endcase
end

wire [NUM_DATA*BW_EXP-1:0]            exp_dout_1;
wire [NUM_DATA*BW_EXP-1:0]            exp_dout_2;
wire [NUM_DATA*BW_EXP-1:0]            exp_dout_3;

genvar i;
generate
    for ( i=0 ; i<NUM_DATA; i=i+1) begin
        rom_36x256_Q62 softmax_exp_lut_Q62 (
        .clka                ( clk                                      ),    
        .ena                 ( exp_lut_rd_en_1                          ),        
        .addra               ( exp_din_i[(i+1)*BW_SUB-2:i*BW_SUB]       ),    
        .douta               ( exp_dout_1[(i+1)*BW_EXP-1:i*BW_EXP]      )  
        );
    end
endgenerate

generate
    for ( i=0 ; i<NUM_DATA; i=i+1) begin
        rom_36x256_Q71 softmax_exp_lut_Q71 (
        .clka                ( clk                                      ),    
        .ena                 ( exp_lut_rd_en_2                          ),        
        .addra               ( exp_din_i[(i+1)*BW_SUB-2:i*BW_SUB]       ),      
        .douta               ( exp_dout_2[(i+1)*BW_EXP-1:i*BW_EXP]      )  
        );
    end
endgenerate

generate
    for ( i=0 ; i<NUM_DATA; i=i+1) begin
        rom_36x256_Q53 softmax_exp_lut_Q53 (
        .clka                ( clk                                      ),    
        .ena                 ( exp_lut_rd_en_3                          ),        
        .addra               ( exp_din_i[(i+1)*BW_SUB-2:i*BW_SUB]       ),      
        .douta               ( exp_dout_3[(i+1)*BW_EXP-1:i*BW_EXP]      )  
        );
    end
endgenerate

reg [NUM_DATA*BW_EXP-1:0]            exp_dout;
always @( *) begin
    case (sm_in_point_pos_i)
        'd1: exp_dout = exp_dout_2;
        'd2: exp_dout = exp_dout_1;
        'd3: exp_dout = exp_dout_3;
        default: exp_dout = 'd0;
    endcase
end

reg exp_dout_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        exp_dout_valid <= 1'b0;
    end
    else begin
        exp_dout_valid <= exp_din_valid_i;
    end
end
assign exp_dout_o = exp_dout;
assign exp_dout_valid_o = exp_dout_valid;

// wire [BW_EXP-1:0]     data_split[NUM_DATA-1:0];
// generate
//     for (i=0; i<NUM_DATA; i=i+1) begin
//         assign data_split[i] = exp_dout[i*BW_EXP+:BW_EXP];
//     end
// endgenerate


endmodule
