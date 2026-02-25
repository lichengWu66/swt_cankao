`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 21:21:27
// Design Name: 
// Module Name: mm_input_buffer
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

module mm_o_buffer#(
    parameter NUM_PATCH_GROUP    = 'd7,  // 49/7     max_patch/tile_patch
    parameter NUM_ICHL_GROUP     = 'd192, // 3072/16   max_ichal/tile_ichal
    // parameter NUM_OCHL_GROUP     = 'd96,  // 3072/32   max_ochal/tile_ochal
    parameter RAM_DEPTH  = 'd336,   //swin中49个像素为一组，能划分的最多的tile个数
    parameter RAM_WIDTH  = 'd672,   //一个tile的特征 7*16*12
    parameter BW         = 'd8
)(
    input wire                                  clk,
    input wire                                  rstn,
        
    input wire [$clog2(NUM_PATCH_GROUP)-1:0]    num_patch_group_i,//1 group have 7 patches 
    input wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichl_group_i,//1 group have 16 ichal
    
    input wire                                  wt_en_i,
    input wire [RAM_WIDTH-1:0]                  wt_din_i,
    
    input wire                                  mm_core_rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]          mm_core_rd_addr_i,
    input wire                                  mm_core_rd_cmp_i,
    input wire                                  mm_core_buffer_clear_i,//由mm_state_ctrl给出
    input wire                                  o_buffer_pop_valid_i,

    output wire [RAM_WIDTH-1:0]                 dout_to_mm_core_o,
    output wire                                 buffer_empty_o,
    output wire                                 buffer_full_o,
    output wire                                 compute_allowed_o
    // output wire                                 buffer_full_pre_o                   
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
        if(buffer_wt_addr==(num_patch_group_i*(num_ichl_group_i<<1)-1'b1))begin
            buffer_wt_addr <= 'd0;
        end
        else begin
            buffer_wt_addr <= buffer_wt_addr + 1'b1;
        end
    end
end

assign compute_allowed_o = (buffer_wt_en&&(buffer_wt_addr==(num_patch_group_i*(num_ichl_group_i<<1)-1'b1)))? 1'b1:1'b0;

reg [$clog2(RAM_DEPTH)-1:0]       buffer_rd_addr_base;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_addr_base <= 'd0;
    end
    else if(mm_core_rd_cmp_i)begin
        if((mm_core_buffer_clear_i))begin
            // buffer_rd_addr_base <= 'd0;
            buffer_rd_addr_base <= buffer_rd_addr_base;
        end
        else if(o_buffer_pop_valid_i)begin
            buffer_rd_addr_base <= 'd0;
        end
        else begin
            buffer_rd_addr_base <= buffer_rd_addr_base + 1'b1 + mm_core_rd_addr_i;
        end
    end
end
wire [$clog2(RAM_DEPTH)-1:0] buffer_rd_addr;
assign buffer_rd_addr = buffer_rd_addr_base + mm_core_rd_addr_i;

dsram_896x672  o_to_mm_core_buffer (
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

// localparam DATA_SPLIT = 14;
// localparam DATA_WIDTH = 64;

// genvar i;
// generate
//     for (i =0 ; i<DATA_SPLIT; i=i+1) begin
//         simple_dual_port_uram#(
//             .Write_Width_A ( 64 ),
//             .Addr_Width_A  ( 10 ),
//             .Read_Width_B  ( 64 ),
//             .Addr_Width_B  ( 10 ),
//             .RD_DELAY      ( 1  )
//         )weight_to_mm_core_buffer(
//             .clka          ( clk           ),
//             .ena           ( buffer_wt_en  ),
//             .wea           ( buffer_wt_en  ),
//             .addra         ( buffer_wt_addr),
//             .dina          ( wt_din_i[i*DATA_WIDTH+:DATA_WIDTH] ),
//             .rstb          ( ~rstn         ),
//             .enb           ( buffer_rd_en  ),
//             .addrb         ( buffer_rd_addr),
//             .doutb         ( dout_to_mm_core_o[i*DATA_WIDTH+:DATA_WIDTH])
//         );
//     end
// endgenerate


reg [$clog2(RAM_DEPTH)-1:0]       buffer_pushed_data;


always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_pushed_data <= 'd0;
    end
    else begin
        case ({buffer_wt_en,o_buffer_pop_valid_i})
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
