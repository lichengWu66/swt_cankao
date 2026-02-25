`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 21:22:21
// Design Name: 
// Module Name: mm_weight_buffer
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

module mm_weight_h_buffer#(
    parameter RAM_DEPTH = 'd2304,
    parameter RAM_WIDTH = 'd4096, 
    parameter BW        = 'd8
)(
    input wire                              clk,
    input wire                              rstn,
    
    input wire                              wt_en_i,
    input wire [RAM_WIDTH-1:0]              wt_din_i,
    input wire                              wt_cmp_i,

    input wire                              mm_core_rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]      mm_core_rd_addr_i,
    input wire                              mm_core_rd_cmp_i,
    input wire                              mm_core_buffer_clear_i,//由mm_state_ctrl给出
    input wire                              h_buffer_rd_cmp_i,//一个Block的权重用完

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
        if(wt_cmp_i)begin
            buffer_wt_addr <= 'd0;
        end
        else begin
            buffer_wt_addr <= buffer_wt_addr + 1'b1;
        end
    end
end

//temporary
// reg wt_cmp;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         wt_cmp <= 1'b0;
//     end
//     else if(buffer_wt_en&&(buffer_wt_addr==71))begin
//         wt_cmp <= 1'b1;
//     end
//     else begin
//         wt_cmp <= 1'b0;
//     end
// end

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
            buffer_rd_addr_base <= buffer_rd_addr_base + 1'b1 + mm_core_rd_addr_i;
        end
    end
end
wire [$clog2(RAM_DEPTH)-1:0] buffer_rd_addr;
assign buffer_rd_addr = buffer_rd_addr_base + mm_core_rd_addr_i;

// dsram_4096x4608  weight_to_mm_core_buffer (
//     .clka                 ( clk                ),   
//     .ena                  ( buffer_wt_en       ),    
//     .wea                  ( buffer_wt_en       ),    
//     .addra                ( buffer_wt_addr     ),
//     .dina                 ( wt_din_i           ),  
//     .clkb                 ( clk                ),  
//     .enb                  ( buffer_rd_en       ),    
//     .addrb                ( buffer_rd_addr     ),
//     .doutb                ( dout_to_mm_core_o  ) 
// );

weight_pingpong_uram #(
    .RAM_DEPTH ( RAM_DEPTH ),
    .RAM_WIDTH ( RAM_WIDTH ))
 weight_to_mm_core_buffer (
    .clk                     ( clk              ),
    .rstn                    ( rstn             ),
    .wt_en_i                 ( buffer_wt_en     ),
    .wt_addr_i               ( buffer_wt_addr   ),
    .wt_din_i                ( wt_din_i         ),
    .wt_cmp_i                ( wt_cmp_i         ),
    .rd_en_i                 ( buffer_rd_en     ),
    .rd_addr_i               ( buffer_rd_addr   ),
    .rd_cmp_i                ( h_buffer_rd_cmp_i),

    .rd_dout_o               ( dout_to_mm_core_o),
    .buffer_empty_o          ( buffer_empty_o   ),
    .buffer_full_o           ( buffer_full_o    )
);

// reg [$clog2(RAM_DEPTH)-1:0]       buffer_pushed_data;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_pushed_data <= 'd0;
//     end
//     else begin
//         case ({buffer_wt_en,h_buffer_rd_cmp_i})
//             'b01: buffer_pushed_data <= 'd0;
//             'b10: buffer_pushed_data <= buffer_pushed_data + 1'b1;
//             'b11: buffer_pushed_data <= buffer_pushed_data ;
//         endcase
//     end
// end

// assign buffer_empty_o = (buffer_pushed_data=='d0)? 1'b1:1'b0;
// assign buffer_full_o = (buffer_pushed_data==RAM_DEPTH)? 1'b1:1'b0;
// assign buffer_full_pre_o = (buffer_pushed_data + 'd1==RAM_DEPTH)? 1'b1:1'b0;
endmodule
