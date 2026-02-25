`timescale 1ns / 1ps

//`default_nettype none

module sm_in_fifo #(
    parameter FIFO_DEPTH = 'd7,
    parameter NUM_PATCH  = 'd7, 
    parameter NUM_ICHL   = 'd16,
    parameter NUM_OCHL   = 'd32,
    parameter BW         = 'd8
)(
    input wire                               clk,
    input wire                               rstn,
    
    input wire [NUM_PATCH*49*BW-1:0]         sm_din_i,
    input wire                               sm_din_valid_i,
    input wire                               patch_group_compute_cmp_i,
    // input wire                               mm_result_reshape_cmp_i,
   
    output wire                              fifo_full_o,
    output wire                              fifo_empty_o,
    output wire [NUM_PATCH*49*BW-1:0]        sm_dout_o,
    output wire                              sm_dout_valid_o
);

reg [$clog2(FIFO_DEPTH)-1:0]    fifo_pop_addr;
reg [$clog2(FIFO_DEPTH)-1:0]    fifo_push_addr;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        fifo_push_addr <= 'd0;
    end
    else if(sm_din_valid_i)begin
        if(fifo_push_addr==(FIFO_DEPTH-1'b1))begin
        // if(mm_result_reshape_cmp_i)begin
            fifo_push_addr <= 'd0;
        end
        else begin
            fifo_push_addr <= fifo_push_addr + 1'b1;
        end
    end
end

wire fifo_rd_en;
reg fifo_pop;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        fifo_pop <= 1'b1;
    end
    else if(fifo_rd_en)begin
        fifo_pop <= 1'b0;
    end
    else if(patch_group_compute_cmp_i)begin
        fifo_pop <= 1'b1;
    end
end
assign fifo_rd_en = ((!fifo_empty_o)&&fifo_pop)? 1'b1:1'b0;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        fifo_pop_addr <= 'd0;
    end
    else if(fifo_rd_en)begin
        if(fifo_pop_addr==(FIFO_DEPTH-1'b1))begin
        // if(mm_result_reshape_cmp_i)begin
            fifo_pop_addr <= 'd0;
        end
        else begin
            fifo_pop_addr <= fifo_pop_addr + 1'b1;
        end
    end
end

reg [$clog2(FIFO_DEPTH)-1:0]    pushed_data;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        pushed_data <= 'd0;
    end
    else begin
        case ({sm_din_valid_i,fifo_rd_en})
            2'b01:begin pushed_data <= pushed_data - 1'b1; end
            2'b10:begin pushed_data <= pushed_data + 1'b1; end
            default:pushed_data <= pushed_data;
        endcase
    end
end

dsram_2744x7  sm_in_buffer (
    .clka                 ( clk                ),   
    .ena                  ( (!fifo_full_o)&&sm_din_valid_i ),    
    .wea                  ( 1'b1               ),    
    .addra                ( fifo_push_addr     ),
    .dina                 ( sm_din_i           ),  
    .clkb                 ( clk                ),  
    .enb                  ( fifo_rd_en         ),    
    .addrb                ( fifo_pop_addr      ),
    .doutb                ( sm_dout_o          ) 
);

// localparam FIFO_WIDTH = 'd2744;

// sm_in_buffer_ceil #(
//     .RAM_DEPTH ( FIFO_DEPTH    ),
//     .RAM_WIDTH ( FIFO_WIDTH     ))
//  sm_in_buffer (
//     .clk                     ( clk              ),
//     .rstn                    ( rstn             ),
//     .wt_en_i                 ( (!fifo_full_o)&&sm_din_valid_i     ),
//     .wt_addr_i               ( fifo_push_addr   ),
//     .wt_din_i                ( sm_din_i         ),
//     .rd_en_i                 ( fifo_rd_en       ),
//     .rd_addr_i               ( fifo_pop_addr    ),

//     .rd_dout_o               ( sm_dout_o        )
// );

assign fifo_full_o = (pushed_data==FIFO_DEPTH)? 1'b1:1'b0;
assign fifo_empty_o = (pushed_data==0)? 1'b1:1'b0;

// reg fifo_first_dout_valid;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         fifo_first_dout_valid <= 'd0;
//     end
//     else if(sm_din_valid_i&&fifo_empty_o)begin
//         fifo_first_dout_valid <= 'd1;
//     end
//     else begin
//         fifo_first_dout_valid <= 'd0;
//     end
// end


reg sm_dout_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        sm_dout_valid <= 1'b0;
    end
    else begin
        sm_dout_valid <= fifo_rd_en;
    end
end
assign sm_dout_valid_o = sm_dout_valid;

endmodule //sm_in_buffer