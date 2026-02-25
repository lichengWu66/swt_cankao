`timescale 1ns / 1ps
// `default_nettype none

module relative_pos_bias_buffer #(
    parameter RAM_DEPTH = 'd168,
    parameter RAM_WIDTH = 'd2744,
    parameter BW        = 'd8
)(
    input wire                               clk,
    input wire                               rstn,
           
    
    input wire [392-1:0]                     ddr_re_bias_din_i,
    input wire                               ddr_re_bias_din_valid_i,
           
    input wire                               reshape_rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]       reshape_rd_addr_i,
    input wire                               reshape_rd_cmp_i,
    input wire                               bias_buffer_clear_i,
    input wire [2:0]                         stage_state_i,
    input wire                               relative_bias_rd_cmp_i,

    output wire [RAM_WIDTH-1:0]              bias_dout_o,
    output wire                              buffer_empty_o,
    output wire                              buffer_full_o                                  
);

wire [RAM_WIDTH-1:0]  wt_din_i;
wire                  wt_en_i;
wire                  wt_cmp_i;

//将DDR传进来的512比特转换为2744比特
ddr_in_relative_bias_convert #(
    .DDR_DATA_WIDTH ( 'd392      ),
    .NUM_PATCH      ( 'd7        ),
    .SM_LENGTH      ( 'd49       ),
    .BW             ( BW         ))
 u_ddr_in_relative_bias_convert (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .ddr_din_i               ( ddr_re_bias_din_i        ),
    .ddr_din_valid_i         ( ddr_re_bias_din_valid_i  ),
    .stage_state_i           ( stage_state_i            ),
    .block_compute_cmp_i     ( relative_bias_rd_cmp_i   ),

    .relative_bias_wt_din_o  ( wt_din_i   ),
    .relative_bias_wt_en_o   ( wt_en_i    ),
    .relative_bias_wt_cmp_o  ( wt_cmp_i   )
);


wire                         buffer_wt_en;
wire                         buffer_rd_en;
reg [$clog2(RAM_DEPTH)-1:0]  buffer_wt_addr;

assign buffer_wt_en =  wt_en_i;
assign buffer_rd_en =  reshape_rd_en_i;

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
    else if(reshape_rd_cmp_i)begin
        if(bias_buffer_clear_i)begin
            buffer_rd_addr_base <= 'd0;
        end
        else begin
            buffer_rd_addr_base <= buffer_rd_addr_base + 1'b1 + reshape_rd_addr_i;
        end
    end
end
wire [$clog2(RAM_DEPTH)-1:0] buffer_rd_addr;
assign buffer_rd_addr = buffer_rd_addr_base + reshape_rd_addr_i;

// dsram_2744x168  relative_pos_bias_buffer (
//     .clka                 ( clk                ),   
//     .ena                  ( buffer_wt_en       ),    
//     .wea                  ( buffer_wt_en       ),    
//     .addra                ( buffer_wt_addr     ),
//     .dina                 ( wt_din_i           ),  
//     .clkb                 ( clk                ),  
//     .enb                  ( buffer_rd_en       ),    
//     .addrb                ( buffer_rd_addr     ),
//     .doutb                ( bias_dout_o        ) 
// );

pingpong_bram_relative_bias #(
    .RAM_DEPTH ( RAM_DEPTH ),
    .RAM_WIDTH ( RAM_WIDTH ))
 bias_to_mm_core_buffer (
    .clk                     ( clk                ),
    .rstn                    ( rstn               ),
    .wt_en_i                 ( buffer_wt_en       ),
    .wt_addr_i               ( buffer_wt_addr     ),
    .wt_din_i                ( wt_din_i           ),
    .wt_cmp_i                ( wt_cmp_i           ),
    .rd_en_i                 ( buffer_rd_en       ),
    .rd_addr_i               ( buffer_rd_addr     ),
    .rd_cmp_i                ( relative_bias_rd_cmp_i),

    .rd_dout_o               ( bias_dout_o        ),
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

endmodule //relative_pos_bias_buffer

module pingpong_bram_relative_bias #(
    parameter RAM_DEPTH = 4608,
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


/**********************************ram1*****************************************/
ssram_2744x168 buffer_ping (
  .clka               ( clk            ),
  .ena                ( buffer_0_en    ),
  .wea                ( buffer_0_wt_en ),
  .addra              ( buffer_0_addr  ),
  .dina               ( wt_din_i       ),
  .douta              ( buffer_0_dout  ) 
);

/**********************************ram2*****************************************/

ssram_2744x168 buffer_pong (
  .clka               ( clk           ),
  .ena                ( buffer_1_en   ),
  .wea                ( buffer_1_wt_en),
  .addra              ( buffer_1_addr ),
  .dina               ( wt_din_i      ),
  .douta              ( buffer_1_dout ) 
);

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

endmodule 