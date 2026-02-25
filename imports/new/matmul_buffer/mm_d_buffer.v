`timescale 1ns / 1ps

// `default_nettype none

module mm_d_buffer #(
    parameter NUM_PATCH_GROUP    = 'd7,  // 49/7     max_patch/tile_patch
    parameter NUM_ICHL_GROUP     = 'd192, // 3072/16   max_ichal/tile_ichal
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter BW                 = 'd8,
    parameter RAM_DEPTH          = 'd48,
    parameter NUM_RAM_BANK       = 'd7
)(
    input wire                                  clk,
    input wire                                  rstn,
    
    input wire [$clog2(NUM_PATCH_GROUP)-1:0]    num_patch_group_i,//1 group have 7 patches 
    input wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichl_group_i,//1 group have 16 ichal
    //buffer write control
    input wire [4:0]                            num_head_i,
    input wire                                  mm_d_wt_en_i,
    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]      mm_d_wt_din_i,
    //buffer read control
    input wire                                  mm_core_rd_en_i,
    input wire [$clog2(RAM_DEPTH)-1:0]          mm_core_rd_addr_i,
    input wire                                  mm_core_rd_cmp_i,
    input wire                                  mm_core_buffer_clear_i,
    input wire                                  d_buffer_pop_valid_i,

    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]     dout_to_mm_core_o,
    output wire                                 buffer_empty_o,
    output wire                                 buffer_full_o     
);

genvar i;

wire                         buffer_wt_allow;
// reg [$clog2(RAM_DEPTH)-1:0]  buffer_wt_addr;

assign buffer_wt_allow = ((!buffer_full_o))? mm_d_wt_en_i : 1'b0;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_wt_addr <= 'd0;
//     end
//     else if(buffer_wt_en)begin
//         if(buffer_wt_addr==((num_head_i<<1)-1))begin
//             buffer_wt_addr <= 'd0;
//         end
//         else begin
//             buffer_wt_addr <= buffer_wt_addr + 1'b1;
//         end
//     end
// end

reg [$clog2(7*RAM_DEPTH)-1:0]       buffer_rd_addr_base;
// reg [$clog2(7*RAM_DEPTH)-1:0]       buffer_rd_addr_base_d1;
// reg [$clog2(RAM_DEPTH)-1:0]          mm_core_rd_addr_i_d1;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         buffer_rd_addr_base_d1 <= 'd0;
//         mm_core_rd_addr_i_d1 <= 'd0;
//     end
//     else begin
//         buffer_rd_addr_base_d1 <= buffer_rd_addr_base;
//         mm_core_rd_addr_i_d1 <= mm_core_rd_addr_i;
//     end
// end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_addr_base <= 'd0;
    end
    else if(mm_core_rd_cmp_i)begin
        if(mm_core_buffer_clear_i)begin
            buffer_rd_addr_base <= buffer_rd_addr_base;
        end
        // else if(d_buffer_pop_valid_i)begin
        //     buffer_rd_addr_base <= 'd0;
        // end
        else begin
            buffer_rd_addr_base <= buffer_rd_addr_base + mm_core_rd_addr_i + 1'b1;
        end
    end
    else if(buffer_rd_addr_base==(num_patch_group_i*num_ichl_group_i))begin
        buffer_rd_addr_base <= 'd0;
    end
end
wire [$clog2(7*RAM_DEPTH)-1:0] buffer_rd_addr_total;
assign buffer_rd_addr_total = buffer_rd_addr_base + mm_core_rd_addr_i;

reg [3:0]    cnt_d_in_tile;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_d_in_tile <= 'd0;
    end
    else if(mm_d_wt_en_i)begin
        if(cnt_d_in_tile=='d13)begin
            cnt_d_in_tile <= 'd0;
        end
        else begin
            cnt_d_in_tile <= cnt_d_in_tile + 1'b1;
        end
    end
end

reg                          buffer_wt_en[NUM_RAM_BANK-1:0];
reg [$clog2(RAM_DEPTH)-1:0]  buffer_wt_addr[NUM_RAM_BANK-1:0];
always @( *) begin
    if(buffer_wt_allow)begin
        case (cnt_d_in_tile)
            'd0,'d1:   begin buffer_wt_en[0] = 1'b1; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
            'd2,'d3:   begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b1; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
            'd4,'d5:   begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b1; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
            'd6,'d7:   begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b1; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
            'd8,'d9:   begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b1; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
            'd10,'d11: begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b1; buffer_wt_en[6] = 1'b0; end
            'd12,'d13: begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b1; end
            default:   begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
        endcase
    end
    else begin buffer_wt_en[0] = 1'b0; buffer_wt_en[1] = 1'b0; buffer_wt_en[2] = 1'b0; buffer_wt_en[3] = 1'b0; buffer_wt_en[4] = 1'b0; buffer_wt_en[5] = 1'b0; buffer_wt_en[6] = 1'b0; end
end

generate
    for (i=0; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_wt_addr[i] <= 'd0;
            end
            else if(buffer_wt_en[i])begin
                if(buffer_wt_addr[i]==((num_head_i<<1)-1))begin
                    buffer_wt_addr[i] <= 'd0;
                end
                else begin
                    buffer_wt_addr[i] <= buffer_wt_addr[i] + 1'b1;
                end
            end
        end
    end
endgenerate


// wire [NUM_ICHL*BW-1:0]       din_split[49-1:0];
// generate
//     for (i=0; i<49; i=i+1) begin
//         assign din_split[i] = mm_d_wt_din_i[i*NUM_ICHL*BW+:NUM_ICHL*BW];
//     end
// endgenerate

// wire [NUM_PATCH*NUM_ICHL*BW-1:0]       buffer_wt_din[NUM_RAM_BANK-1:0];
// generate
//     for (i=0; i<NUM_RAM_BANK; i=i+1) begin
//         assign buffer_wt_din[i] = {din_split[6+i*NUM_RAM_BANK],din_split[5+i*NUM_RAM_BANK],din_split[4+i*NUM_RAM_BANK],din_split[3+i*NUM_RAM_BANK],din_split[2+i*NUM_RAM_BANK],din_split[1+i*NUM_RAM_BANK],din_split[0+i*NUM_RAM_BANK]};
//     end
// endgenerate

reg                                 buffer_rd_en[NUM_RAM_BANK-1:0];    
reg [$clog2(RAM_DEPTH)-1:0]         buffer_rd_addr[NUM_RAM_BANK-1:0];  
wire [NUM_PATCH*NUM_ICHL*BW-1:0]    buffer_rd_dout[NUM_RAM_BANK-1:0]; 

generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        always @( *) begin
            // if(mm_core_rd_en_i&&((i*num_head_i*2)<mm_core_rd_addr_i<(i*num_head_i*2+num_head_i*2-1)))begin
            if(mm_core_rd_en_i&&(buffer_rd_addr_total>=(i*(num_head_i<<1)))&&(buffer_rd_addr_total<=(i*(num_head_i<<1)+(num_head_i<<1)-1)))begin
                buffer_rd_en[i] = 1'b1;
            end
            else begin
                buffer_rd_en[i] = 1'b0;
            end
        end
    end
endgenerate

// generate
//     for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
//         // assign buffer_rd_addr[i] = (buffer_rd_en[i])? (buffer_rd_addr_total%(2*num_head_i)):'d0;
//         assign buffer_rd_addr[i] = (buffer_rd_en[i])? (buffer_rd_addr_total-i*(num_head_i<<1)):'d0;
//     end
// endgenerate

generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_rd_addr[i] <= 'd0;
            end
            else if(buffer_rd_en[i])begin
                if(buffer_rd_addr[i]==((num_head_i<<1)-1))begin
                    buffer_rd_addr[i] <= 'd0;
                end
                else begin
                    buffer_rd_addr[i] <= buffer_rd_addr[i] + 1'b1;
                end
            end
            else begin
                buffer_rd_addr[i] <= 'd0;
            end
        end
    end
endgenerate


localparam RAM_WIDTH = 'd896;

generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        dsram_896x48  d_to_mm_core_buffer (
            .clka                 ( clk                ),   
            .ena                  ( buffer_wt_en[i]    ),    
            .wea                  ( buffer_wt_en[i]    ),    
            .addra                ( buffer_wt_addr[i]  ),
            .dina                 ( mm_d_wt_din_i      ),  
            .clkb                 ( clk                ),  
            .enb                  ( buffer_rd_en[i]    ),    
            .addrb                ( buffer_rd_addr[i]  ),
            .doutb                ( buffer_rd_dout[i]  ) 
        );
        // d_buffer_ceil #(
        //     .RAM_DEPTH ( RAM_DEPTH    ),
        //     .RAM_WIDTH ( RAM_WIDTH    ))
        // d_to_mm_core_buffer (
        //     .clk                     ( clk              ),
        //     .rstn                    ( rstn             ),
        //     .num_head_i              ( num_head_i       ),
        //     .wt_en_i                 ( buffer_wt_en[i]  ),
        //     .wt_addr_i               ( buffer_wt_addr[i]),
        //     .wt_din_i                ( mm_d_wt_din_i    ),
        //     .rd_en_i                 ( buffer_rd_en[i]  ),
        //     // .rd_addr_i               ( buffer_rd_addr[i]),

        //     .rd_dout_o               ( buffer_rd_dout[i])
        // );
    end
endgenerate

// reg         buffer_rd_en_d1[NUM_RAM_BANK-1:0];
// generate
//     for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
//         always @(posedge clk or negedge rstn) begin
//             if(!rstn)begin
//                 buffer_rd_en_d1[i] <= 1'b0;
//             end
//             else begin
//                 buffer_rd_en_d1[i] <= buffer_rd_en[i];
//             end
//         end
//     end
// endgenerate

reg [NUM_RAM_BANK-1:0]    sel_buf_rd_en_d1;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        sel_buf_rd_en_d1 <= 7'b0000000;
    end
    else begin
        sel_buf_rd_en_d1 <= {buffer_rd_en[0],buffer_rd_en[1],buffer_rd_en[2],buffer_rd_en[3],buffer_rd_en[4],buffer_rd_en[5],buffer_rd_en[6]};
    end
end

reg [NUM_PATCH*NUM_ICHL*BW-1:0]     dout_to_mm_core;
always @( *) begin
    case (sel_buf_rd_en_d1)
        7'b1000000: dout_to_mm_core = buffer_rd_dout[0];
        7'b0100000: dout_to_mm_core = buffer_rd_dout[1];
        7'b0010000: dout_to_mm_core = buffer_rd_dout[2];
        7'b0001000: dout_to_mm_core = buffer_rd_dout[3];
        7'b0000100: dout_to_mm_core = buffer_rd_dout[4];
        7'b0000010: dout_to_mm_core = buffer_rd_dout[5];
        7'b0000001: dout_to_mm_core = buffer_rd_dout[6];
        default: dout_to_mm_core = 'd0;
    endcase
end
assign dout_to_mm_core_o = dout_to_mm_core;

//
reg [$clog2(RAM_DEPTH)-1:0]       buffer_pushed_data[NUM_RAM_BANK-1:0];
wire                              buffer_empty[NUM_RAM_BANK-1:0];
wire                              buffer_full[NUM_RAM_BANK-1:0];
generate
    for ( i=0 ; i<NUM_RAM_BANK; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                buffer_pushed_data[i] <= 'd0;
            end
            else begin
                case ({buffer_wt_en[i],(d_buffer_pop_valid_i&buffer_rd_en[i])})
                    'b01: buffer_pushed_data[i] <= 'd0;
                    'b10: buffer_pushed_data[i] <= buffer_pushed_data[i] + 1'b1;
                    'b11: buffer_pushed_data[i] <= buffer_pushed_data[i];
                endcase
            end
        end
        assign buffer_empty[i] = (buffer_pushed_data[i]=='d0)? 1'b1:1'b0;
        assign buffer_full[i] = (buffer_pushed_data[i]==RAM_DEPTH)? 1'b1:1'b0;
    end
endgenerate

assign buffer_empty_o = buffer_empty[0]&buffer_empty[1]&buffer_empty[2]&buffer_empty[3]&buffer_empty[4]&buffer_empty[5]&buffer_empty[6];
assign buffer_full_o = buffer_full[0]&buffer_full[1]&buffer_full[2]&buffer_full[3]&buffer_full[4]&buffer_full[5]&buffer_full[6];

endmodule //mm_d_buffer