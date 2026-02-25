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

module mm_weight_qkv_buffer#(
    parameter RAM_DEPTH = 'd3456,
    parameter RAM_WIDTH = 'd4096, 
    parameter BW        = 'd8,
    parameter NUM_ICHL_GROUP     = 'd192,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_HEAD           = 'd24  // max head num        
)(
    input wire                              clk,
    input wire                              rstn,
    input wire [$clog2(NUM_ICHL_GROUP)-1:0] num_ichl_group_i,
    input wire [$clog2(NUM_HEAD)-1:0]       num_head_i,
    
    input wire                              wt_en_i,
    input wire [RAM_WIDTH-1:0]              wt_din_i,
    input wire                              wt_cmp_i,

    input wire                              mm_core_rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]      mm_core_rd_addr_i,
    input wire                              mm_core_rd_cmp_i,
    input wire                              mm_core_buffer_clear_i,////由mm_state_ctrl给出
    input wire                              qkv_buffer_pop_valid_i,
    input wire                              qkv_buffer_rd_cmp_i,//一个Block的权重用完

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

reg [$clog2(RAM_DEPTH)-1:0]       buffer_rd_addr_base;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_addr_base <= 'd0;
    end
    else if(mm_core_rd_cmp_i)begin
        if(mm_core_buffer_clear_i)begin
            buffer_rd_addr_base <= buffer_rd_addr_base;
        end
        else begin
            buffer_rd_addr_base <= buffer_rd_addr_base + mm_core_rd_addr_i + 1'b1;
        end
    end
    else if(buffer_rd_addr_base==(num_ichl_group_i*3*num_head_i))begin
        buffer_rd_addr_base <= 'd0;
    end
end
wire [$clog2(RAM_DEPTH)-1:0] buffer_rd_addr;
// assign buffer_rd_addr = buffer_rd_addr_base + mm_core_rd_addr_i;
assign buffer_rd_addr = (buffer_rd_en)? (buffer_rd_addr_base + mm_core_rd_addr_i):mm_core_rd_addr_i;

// dsram_4096x3456  weight_to_mm_core_buffer (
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

// pingpong_bram_qkv_weight #(
//     .RAM_DEPTH ( RAM_DEPTH ),
//     .RAM_WIDTH ( RAM_WIDTH ))
//  weight_to_mm_core_buffer (
//     .clk                     ( clk                ),
//     .rstn                    ( rstn               ),
//     .wt_en_i                 ( buffer_wt_en       ),
//     .wt_addr_i               ( buffer_wt_addr     ),
//     .wt_din_i                ( wt_din_i           ),
//     .wt_cmp_i                ( wt_cmp_i           ),
//     .rd_en_i                 ( buffer_rd_en       ),
//     .rd_addr_i               ( buffer_rd_addr     ),
//     .rd_cmp_i                ( qkv_buffer_rd_cmp_i),

//     .rd_dout_o               ( dout_to_mm_core_o  ),
//     .buffer_empty_o          ( buffer_empty_o     ),
//     .buffer_full_o           ( buffer_full_o      ) 
// );

weight_qkv_pingpong_uram #(
    .RAM_DEPTH ( RAM_DEPTH ),
    .RAM_WIDTH ( RAM_WIDTH ))
 weight_to_mm_core_buffer (
    .clk                     ( clk                ),
    .rstn                    ( rstn               ),
    .wt_en_i                 ( buffer_wt_en       ),
    .wt_addr_i               ( buffer_wt_addr     ),
    .wt_din_i                ( wt_din_i           ),
    .wt_cmp_i                ( wt_cmp_i           ),
    .rd_en_i                 ( buffer_rd_en       ),
    .rd_addr_i               ( buffer_rd_addr     ),
    .rd_cmp_i                ( qkv_buffer_rd_cmp_i),

    .rd_dout_o               ( dout_to_mm_core_o  ),
    .buffer_empty_o          ( buffer_empty_o     ),
    .buffer_full_o           ( buffer_full_o      ) 
);

// reg [$clog2(RAM_DEPTH)-1:0]       buffer_pushed_data;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_pushed_data <= 'd0;
//     end
//     else begin
//         case ({buffer_wt_en,qkv_buffer_pop_valid_i})
//             'b01: buffer_pushed_data <= buffer_pushed_data - (mm_core_rd_addr_i+1'b1);
//             'b10: buffer_pushed_data <= buffer_pushed_data + 1'b1;
//             'b11: buffer_pushed_data <= buffer_pushed_data - (mm_core_rd_addr_i+1'b1) + 1'b1;
//         endcase
//     end
// end

// assign buffer_empty_o = (buffer_pushed_data=='d0)? 1'b1:1'b0;
// assign buffer_full_o = (buffer_pushed_data==RAM_DEPTH)? 1'b1:1'b0;
// assign buffer_full_pre_o = (buffer_pushed_data + 'd1==RAM_DEPTH)? 1'b1:1'b0;



endmodule

// `timescale 1ns / 1ps

// module pingpong_bram_qkv_weight #(
//     parameter RAM_DEPTH = 4608,
//     parameter RAM_WIDTH = 4096
// )(
//     input wire                              clk,
//     input wire                              rstn,

//     input wire                              wt_en_i,
//     input wire [$clog2(RAM_DEPTH)-1:0]      wt_addr_i,
//     input wire [RAM_WIDTH-1:0]              wt_din_i,
//     input wire                              wt_cmp_i,

//     input wire                              rd_en_i,
//     input wire [$clog2(RAM_DEPTH)-1:0]      rd_addr_i,
//     input wire                              rd_cmp_i,

//     output wire [RAM_WIDTH-1:0]             rd_dout_o,
//     output wire                             buffer_empty_o,
//     output wire                             buffer_full_o
// );


// /**********************************ram1/2 select control*****************************************/

// reg buffer_wt_select;
// reg buffer_rd_select;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_wt_select <= 1'b0;
//     end
//     else if(wt_cmp_i)begin
//         buffer_wt_select <= ~buffer_wt_select;
//     end
// end
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_rd_select <= 1'b0;
//     end
//     else if(rd_cmp_i)begin
//         buffer_rd_select <= ~buffer_rd_select;
//     end
// end

// reg buffer_0_wted;
// reg buffer_1_wted;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_0_wted <= 1'b0;
//     end
//     else if(!buffer_0_wted)begin
//         if(wt_cmp_i)begin
//             if(!buffer_wt_select)begin
//                 buffer_0_wted <= 1'b1;
//             end
//         end
//     end
//     else begin
//         if(rd_cmp_i)begin
//             if(!buffer_rd_select)begin
//                 buffer_0_wted <= 1'b0;
//             end
//         end
//     end
// end
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_1_wted <= 1'b0;
//     end
//     else if(!buffer_1_wted)begin
//         if(wt_cmp_i)begin
//             if(buffer_wt_select)begin
//                 buffer_1_wted <= 1'b1;
//             end
//         end
//     end
//     else begin
//         if(rd_cmp_i)begin
//             if(buffer_rd_select)begin
//                 buffer_1_wted <= 1'b0;
//             end
//         end
//     end
// end

// assign buffer_full_o = ({buffer_0_wted,buffer_1_wted}==2'b11)? 1'b1:1'b0;
// assign buffer_empty_o = ({buffer_0_wted,buffer_1_wted}==2'b00)? 1'b1:1'b0;

// reg buffer_0_en;
// reg buffer_1_en;
// reg buffer_0_wt_en;
// reg buffer_1_wt_en;
// reg [$clog2(RAM_DEPTH)-1:0]    buffer_0_addr;
// reg [$clog2(RAM_DEPTH)-1:0]    buffer_1_addr;

// always @( *) begin
//     if(!buffer_0_wted)begin
//         if(!buffer_wt_select)begin
//             buffer_0_en = wt_en_i;
//         end
//         else begin
//             buffer_0_en = 1'b0;
//         end
//         buffer_0_wt_en = 1'b1;
//         buffer_0_addr = wt_addr_i;
//     end
//     else begin
//         if(!buffer_rd_select)begin
//             buffer_0_en = rd_en_i;
//         end
//         else begin
//             buffer_0_en = 1'b0;
//         end
//         buffer_0_wt_en = 1'b0;
//         buffer_0_addr = rd_addr_i;
//     end
// end
// always @( *) begin
//     if(!buffer_1_wted)begin
//         if(buffer_wt_select)begin
//             buffer_1_en = wt_en_i;
//         end
//         else begin
//             buffer_1_en = 1'b0;
//         end
//         buffer_1_wt_en = 1'b1;
//         buffer_1_addr = wt_addr_i;
//     end
//     else begin
//         if(buffer_rd_select)begin
//             buffer_1_en = rd_en_i;
//         end
//         else begin
//             buffer_1_en = 1'b0;
//         end
//         buffer_1_wt_en = 1'b0;
//         buffer_1_addr = rd_addr_i;
//     end
// end

// wire [RAM_WIDTH-1:0]    buffer_0_dout;
// wire [RAM_WIDTH-1:0]    buffer_1_dout;


// /**********************************ram1*****************************************/
// ssram_4096x3456 buffer_ping (
//   .clka               ( clk            ),
//   .ena                ( buffer_0_en    ),
//   .wea                ( buffer_0_wt_en ),
//   .addra              ( buffer_0_addr  ),
//   .dina               ( wt_din_i       ),
//   .douta              ( buffer_0_dout  ) 
// );

// /**********************************ram2*****************************************/

// ssram_4096x3456 buffer_pong (
//   .clka               ( clk           ),
//   .ena                ( buffer_1_en   ),
//   .wea                ( buffer_1_wt_en),
//   .addra              ( buffer_1_addr ),
//   .dina               ( wt_din_i      ),
//   .douta              ( buffer_1_dout ) 
// );

// /**********************************output select*****************************************/

// reg buffer_rd_select_d1;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_rd_select_d1 <=1'b0;
//     end
//     else begin
//         buffer_rd_select_d1 <= buffer_rd_select;
//     end
// end

// assign rd_dout_o = buffer_rd_select_d1? buffer_1_dout:buffer_0_dout;

// endmodule 


module weight_qkv_pingpong_uram #(
    parameter RAM_DEPTH = 3456,
    parameter RAM_WIDTH = 4096
)(
    input wire                              clk,
    input wire                              rstn,

    input wire                              wt_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]      wt_addr_i,
    input wire [RAM_WIDTH-1:0]              wt_din_i,
    input wire                              wt_cmp_i,

    input wire                              rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]      rd_addr_i,
    input wire                              rd_cmp_i,

    output wire [RAM_WIDTH-1:0]             rd_dout_o,
    output wire                             buffer_empty_o,
    output wire                             buffer_full_o
);

localparam DATA_SPLIT = 64;
localparam DATA_WIDTH = 64;

/**********************************ram1/2 select control*****************************************/

reg buffer_wt_select;
reg buffer_rd_select;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_wt_select <= 1'b0;
    end
    else if(wt_cmp_i)begin
        buffer_wt_select <= ~buffer_wt_select;
    end
end
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_select <= 1'b0;
    end
    else if(rd_cmp_i)begin
        buffer_rd_select <= ~buffer_rd_select;
    end
end

reg buffer_0_wted;
reg buffer_1_wted;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_0_wted <= 1'b0;
    end
    else if(!buffer_0_wted)begin
        if(wt_cmp_i)begin
            if(!buffer_wt_select)begin
                buffer_0_wted <= 1'b1;
            end
        end
    end
    else begin
        if(rd_cmp_i)begin
            if(!buffer_rd_select)begin
                buffer_0_wted <= 1'b0;
            end
        end
    end
end
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_1_wted <= 1'b0;
    end
    else if(!buffer_1_wted)begin
        if(wt_cmp_i)begin
            if(buffer_wt_select)begin
                buffer_1_wted <= 1'b1;
            end
        end
    end
    else begin
        if(rd_cmp_i)begin
            if(buffer_rd_select)begin
                buffer_1_wted <= 1'b0;
            end
        end
    end
end

assign buffer_full_o = ({buffer_0_wted,buffer_1_wted}==2'b11)? 1'b1:1'b0;
assign buffer_empty_o = ({buffer_0_wted,buffer_1_wted}==2'b00)? 1'b1:1'b0;

reg buffer_0_en;
reg buffer_1_en;
reg buffer_0_wt_en;
reg buffer_1_wt_en;
reg [$clog2(RAM_DEPTH)-1:0]    buffer_0_addr;
reg [$clog2(RAM_DEPTH)-1:0]    buffer_1_addr;

always @( *) begin
    if(!buffer_0_wted)begin
        if(!buffer_wt_select)begin
            buffer_0_en = wt_en_i;
        end
        else begin
            buffer_0_en = 1'b0;
        end
        buffer_0_wt_en = 1'b1;
        buffer_0_addr = wt_addr_i;
    end
    else begin
        if(!buffer_rd_select)begin
            buffer_0_en = rd_en_i;
        end
        else begin
            buffer_0_en = 1'b0;
        end
        buffer_0_wt_en = 1'b0;
        buffer_0_addr = rd_addr_i;
    end
end
always @( *) begin
    if(!buffer_1_wted)begin
        if(buffer_wt_select)begin
            buffer_1_en = wt_en_i;
        end
        else begin
            buffer_1_en = 1'b0;
        end
        buffer_1_wt_en = 1'b1;
        buffer_1_addr = wt_addr_i;
    end
    else begin
        if(buffer_rd_select)begin
            buffer_1_en = rd_en_i;
        end
        else begin
            buffer_1_en = 1'b0;
        end
        buffer_1_wt_en = 1'b0;
        buffer_1_addr = rd_addr_i;
    end
end

wire [RAM_WIDTH-1:0]    buffer_0_dout;
wire [RAM_WIDTH-1:0]    buffer_1_dout;

genvar i;
generate
    for (i =0 ; i<DATA_SPLIT; i=i+1) begin
        /**********************************ram1*****************************************/
        single_port_uram#(
            .Write_Width_A ( 64 ),
            .Read_Width_A  ( 64 ),
            .Addr_Width_A  ( 12 ),
            .RD_DELAY      ( 1  )
        )weight_buffer_ping(
            .clka          ( clk              ),
            .rsta          ( ~rstn            ),
            .ena           ( buffer_0_en      ),
            .wea           ( buffer_0_wt_en   ),
            .addra         ( buffer_0_addr    ),
            .dina          ( wt_din_i[i*DATA_WIDTH+:DATA_WIDTH]      ),
            .douta         ( buffer_0_dout[i*DATA_WIDTH+:DATA_WIDTH] )
        );

        /**********************************ram2*****************************************/
        single_port_uram#(
            .Write_Width_A ( 64 ),
            .Read_Width_A  ( 64 ),
            .Addr_Width_A  ( 12 ),
            .RD_DELAY      ( 1  )
        )weight_buffer_pong(
            .clka          ( clk              ),
            .rsta          ( ~rstn            ),
            .ena           ( buffer_1_en      ),
            .wea           ( buffer_1_wt_en   ),
            .addra         ( buffer_1_addr    ),
            .dina          ( wt_din_i[i*DATA_WIDTH+:DATA_WIDTH]      ),
            .douta         ( buffer_1_dout[i*DATA_WIDTH+:DATA_WIDTH] )
        );
    end
endgenerate

/**********************************output select*****************************************/

reg buffer_rd_select_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_select_d1 <=1'b0;
    end
    else begin
        buffer_rd_select_d1 <= buffer_rd_select;
    end
end

assign rd_dout_o = buffer_rd_select_d1? buffer_1_dout:buffer_0_dout;

endmodule //weight_pingpang_buffer
