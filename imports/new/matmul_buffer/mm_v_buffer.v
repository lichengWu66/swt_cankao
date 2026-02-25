`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 21:22:56
// Design Name: 
// Module Name: mm_kv_buffer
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


module mm_v_buffer#(
    parameter RAM_DEPTH = 'd4,
    parameter RAM_WIDTH = 'd4096,//16*32*8
    parameter BW        = 'd8
)(
    input wire                              clk,
    input wire                              rstn,
    
    input wire                              wt_en_i,
    input wire [RAM_WIDTH-1:0]              wt_din_i,

    input wire                              mm_core_rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]      mm_core_rd_addr_i,
    input wire                              mm_core_rd_cmp_i,
    input wire                              mm_core_buffer_clear_i,//由mm_state_ctrl给出
    input wire                              kv_buffer_pop_valid_i,
    // input wire                              kv_buffer_rd_cmp_i,

    output wire [RAM_WIDTH-1:0]             dout_to_mm_core_o,
    output wire                             buffer_empty_o,
    output wire                             buffer_full_o
    // output wire                             buffer_full_pre_o                   
    );

wire                         buffer_wt_en;
wire                         buffer_rd_en;
reg [$clog2(RAM_DEPTH)-1:0]  buffer_wt_addr;

assign buffer_wt_en = ((!buffer_full_o))? wt_en_i : 1'b0;
assign buffer_rd_en = ((!buffer_empty_o))? mm_core_rd_en_i : 1'b0;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_wt_addr <= 'd0;
    end
    else if(buffer_wt_en)begin
        if(buffer_wt_addr==(RAM_DEPTH-1'b1))begin
            buffer_wt_addr <= 'd0;
        end
        else begin
            buffer_wt_addr <= buffer_wt_addr + 1'b1;
        end
    end
end

reg [$clog2(RAM_DEPTH)-1:0]       buffer_rd_addr_base;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_addr_base <= 'd0;
    end
    else if(mm_core_rd_cmp_i)begin
        if(mm_core_buffer_clear_i)begin
            buffer_rd_addr_base <= 'd0;
        end
        else begin
            buffer_rd_addr_base <= buffer_rd_addr_base + mm_core_rd_addr_i + 1'b1;
        end
    end
end
wire [$clog2(RAM_DEPTH)-1:0] buffer_rd_addr;
assign buffer_rd_addr = buffer_rd_addr_base + mm_core_rd_addr_i;

 dsram_4096x4  v_to_mm_core_buffer (
     .clka                 ( clk                ),   
     .ena                  ( buffer_wt_en       ),    
     .wea                  ( buffer_wt_en       ),    
     .addra                ( buffer_wt_addr     ),
     .dina                 ( wt_din_i           ),  
     .clkb                 ( clk                ),  
     .enb                  ( buffer_rd_en       ),    
     .addrb                ( buffer_rd_addr     ),
     .doutb                ( dout_to_mm_core_o  ) 
 );

/**********************************RAM*****************************************/
//kv_buffer_ceil #(
//    .RAM_DEPTH ( RAM_DEPTH    ),
//    .RAM_WIDTH ( RAM_WIDTH    ))
// v_to_mm_core_buffer (
//    .clk                     ( clk              ),
//    .rstn                    ( rstn             ),
//    .wt_en_i                 ( buffer_wt_en     ),
//    .wt_addr_i               ( buffer_wt_addr   ),
//    .wt_din_i                ( wt_din_i         ),
//    .rd_en_i                 ( buffer_rd_en     ),
//    .rd_addr_i               ( buffer_rd_addr   ),

//    .rd_dout_o               ( dout_to_mm_core_o)
//);

/**********************************RAM*****************************************/

reg [2:0]       buffer_pushed_data;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_pushed_data <= 'd0;
    end
    else begin
        case ({buffer_wt_en,kv_buffer_pop_valid_i})
            'b01: buffer_pushed_data <= 'd0;
            'b10: buffer_pushed_data <= buffer_pushed_data + 1'b1;
            'b11: buffer_pushed_data <= buffer_pushed_data ;
        endcase
    end
end

assign buffer_empty_o = (buffer_pushed_data=='d0)? 1'b1:1'b0;
assign buffer_full_o = (buffer_pushed_data==RAM_DEPTH)? 1'b1:1'b0;
// assign buffer_full_pre_o = (buffer_pushed_data + 'd1==RAM_DEPTH)? 1'b1:1'b0;
endmodule
