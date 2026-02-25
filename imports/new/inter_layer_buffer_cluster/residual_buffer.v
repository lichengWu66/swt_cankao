`timescale 1ns / 1ps

//`default_nettype none

module residual_buffer #(
    parameter RAM_DEPTH          = 'd336, 
    parameter NUM_PATCH_GROUP    = 'd7,  // 49/7     max_patch/tile_patch
    parameter NUM_ICHL_GROUP     = 'd192, // 3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP     = 'd96,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter BW                 = 'd8
)(
    input wire                                  clk,
    input wire                                  rstn,

    input wire [2:0]                            stage_state_i,
    input wire [2:0]                            block_state_i,
    
    input wire [$clog2(NUM_PATCH_GROUP)-1:0]    num_patch_group_i,//1 group have 7 patches
    // input wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichl_group_i,//1 group have 16 ichals

    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]      buffer_din_i,       //from ILB
    input wire                                  buffer_din_valid_i, //from ILB
    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]      mm_reshape_din_i,   //from mm_out_reshape
    input wire                                  mm_reshape_din_valid_i, //from mm_out_reshape
    // input wire [$clog2(RAM_DEPTH)-1:0]          mm_rashape_data_addr_i, //from mm_out_reshape  
    input wire                                  mm_reshape_data_cmp_i,  //from mm_out_reshape   

    input wire [3:0]                            reshape_state_i,
                 

    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]     dout_to_e_buffer_o,        //to e buffer
    output wire                                 dout_to_e_buffer_valid_o,  //to e buffer
    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]     dout_to_ilb_o,            //to ILB
    output wire                                 dout_to_ilb_valid_o       //to ILB
    // output wire                                 buffer_dout_cmp_o     //to ILB
);

reg [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichl_group;
always @( *) begin
    case ({stage_state_i,block_state_i})
        6'b001000,6'b001001: num_ichl_group = 'd6;
        6'b010000,6'b010001: num_ichl_group = 'd12;
        6'b011000,6'b011001,6'b011010,6'b011011,6'b011100,6'b011101: num_ichl_group = 'd24;
        6'b100000,6'b100001: num_ichl_group = 'd48;
        default: num_ichl_group = 'd0;
    endcase
end

reg [3:0]  reshape_state_d1;
reg [3:0]  reshape_state_d2;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        reshape_state_d1 <= 'd0;
        reshape_state_d2 <= 'd0;
    end
    else begin
        reshape_state_d1 <= reshape_state_i;
        reshape_state_d2 <= reshape_state_d1;
    end
end

reg [2:0]    point_offset;//最高位代表正负
reg [1:0]    trunc_point_pos;

always @( *) begin
    case ({stage_state_i,block_state_i})
        6'b001000:begin
            case (reshape_state_d1)
                'd7: begin trunc_point_pos = 'd0; point_offset = 'd1; end
                'd8: begin trunc_point_pos = 'd3; point_offset = 'd7; end
                default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
            endcase

        end
        6'b010000:begin
            case (reshape_state_d1)
                'd7: begin trunc_point_pos = 'd2; point_offset = 'd2; end
                'd8: begin trunc_point_pos = 'd1; point_offset = 'd1; end
                default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
            endcase
        end
        6'b010001:begin
            case (reshape_state_d1)
                'd7: begin trunc_point_pos = 'd2; point_offset = 'd2; end
                'd8: begin trunc_point_pos = 'd1; point_offset = 'd1; end
                default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
            endcase
        end
        6'b011000:begin
            case (reshape_state_d1)
                'd7: begin trunc_point_pos = 'd2; point_offset = 'd1; end
                'd8: begin trunc_point_pos = 'd1; point_offset = 'd2; end
                default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
            endcase
        end
        6'b011001:begin
            case (reshape_state_d1)
                'd7: begin trunc_point_pos = 'd2; point_offset = 'd1; end
                'd8: begin trunc_point_pos = 'd1; point_offset = 'd1; end
                default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
            endcase
        end
        6'b100000:begin
            case (reshape_state_d1)
                'd7: begin trunc_point_pos = 'd1; point_offset = 'd1; end
                'd8: begin trunc_point_pos = 'd2; point_offset = 'd5; end
                default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
            endcase
        end
        default: begin trunc_point_pos = 'd0; point_offset = 'd0; end
    endcase
end

wire                          buffer_wt_en;
reg [$clog2(RAM_DEPTH)-1:0]   buffer_wt_addr;
reg                                 dout_valid;//delay 1 cycle
reg [NUM_PATCH*NUM_ICHL*BW-1:0]     buffer_wt_din;

assign buffer_wt_en = (buffer_din_valid_i||(dout_valid&&(reshape_state_d1=='d7)))? 1'b1:1'b0;
always @( *) begin
    if(buffer_din_valid_i)begin
        buffer_wt_din = buffer_din_i;
    end
    else if(dout_valid)begin
        buffer_wt_din = dout_to_e_buffer_o;
    end
    else begin
        buffer_wt_din = 'd0;
    end
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_wt_addr <= 'd0;
    end
    else if(buffer_wt_en)begin
        if(buffer_wt_addr==(7*num_ichl_group-1))begin
            buffer_wt_addr <= 'd0;
        end
        else begin
            buffer_wt_addr <= buffer_wt_addr + 1'b1;
        end
    end
end

wire                           buffer_rd_en;
reg [$clog2(RAM_DEPTH)-1:0]    buffer_rd_addr;

assign buffer_rd_en = mm_reshape_din_valid_i;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_rd_addr <= 'd0;
    end
    else if(buffer_rd_en)begin
        if(buffer_rd_addr==(7*num_ichl_group-1))begin
            buffer_rd_addr <= 'd0;
        end
        else begin
            buffer_rd_addr <= buffer_rd_addr + 1'b1;
        end
    end
end

reg [$clog2(RAM_DEPTH)-1:0]   buffer_addr;
always @( *) begin
    case ({buffer_wt_en,buffer_rd_en})
        2'b10: buffer_addr = buffer_wt_addr;
        2'b01: buffer_addr = buffer_rd_addr;
        default: buffer_addr = 'd0;
    endcase
end

wire [NUM_PATCH*NUM_ICHL*BW-1:0]     buffer_dout;

ssram_896x336 residual_buffer (
  .clka               (clk                          ),   
  .ena                (buffer_wt_en|buffer_rd_en    ),     
  .wea                (buffer_wt_en|(~buffer_rd_en) ),     
  .addra              (buffer_addr                  ), 
  .dina               (buffer_wt_din                ),   
  .douta              (buffer_dout                  )  
);


reg buffer_dout_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        buffer_dout_valid <= 1'b0;
    end
    else begin
        buffer_dout_valid <= buffer_rd_en;
    end
end


//全部扩展到12位
localparam BW_RES = 'd13;
reg [NUM_PATCH*NUM_ICHL*BW_RES-1:0]     mm_reshape_din_exend;
reg [NUM_PATCH*NUM_ICHL*BW_RES-1:0]     shortcut_exend;

genvar i;
generate
    for (i=0; i<NUM_PATCH*NUM_ICHL; i=i+1) begin
        always @( *) begin
            if((point_offset[2]==1'b0)&&(point_offset!='d0))begin  //矩阵乘法结果的小数点位数更多
                case (point_offset)
                    'd1: begin 
                            shortcut_exend[i*BW_RES+:BW_RES] = {{4{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW],1'b0};
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{5{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW]};
                         end
                    'd2: begin 
                            shortcut_exend[i*BW_RES+:BW_RES] = {{3{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW],2'b0};
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{5{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW]};
                         end
                    'd3: begin 
                            shortcut_exend[i*BW_RES+:BW_RES] = {{2{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW],3'b0};
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{5{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW]};
                         end
                    'd4: begin 
                            shortcut_exend[i*BW_RES+:BW_RES] = {{1{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW],4'b0};
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{5{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW]};
                         end
                    default: begin mm_reshape_din_exend[i*BW_RES+:BW_RES] = 'd0; shortcut_exend[i*BW_RES+:BW_RES] = 'd0; end
                endcase
            end
            else if((point_offset[2]==1'b1)&&(point_offset!='d0))begin  //shortcut的小数点位数更多
                case (point_offset)
                    'd5: begin 
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{4{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW],1'b0};
                            shortcut_exend[i*BW_RES+:BW_RES] = {{5{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW]};
                         end
                    'd6: begin 
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{3{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW],2'b0};
                            shortcut_exend[i*BW_RES+:BW_RES] = {{5{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW]};
                         end
                    'd7: begin 
                            mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{2{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW],3'b0};
                            shortcut_exend[i*BW_RES+:BW_RES] = {{5{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW]};
                         end
                    default: begin mm_reshape_din_exend[i*BW_RES+:BW_RES] = 'd0; shortcut_exend[i*BW_RES+:BW_RES] = 'd0; end
                endcase
            end
            else if(point_offset=='d0)begin    //两个数小数点位数一样多
                mm_reshape_din_exend[i*BW_RES+:BW_RES] = {{5{mm_reshape_din_i[(i+1)*BW-1]}},mm_reshape_din_i[i*BW+:BW]};
                shortcut_exend[i*BW_RES+:BW_RES] = {{5{buffer_dout[(i+1)*BW-1]}},buffer_dout[i*BW+:BW]};
            end
            else begin
                mm_reshape_din_exend[i*BW_RES+:BW_RES] = 'd0;
                shortcut_exend[i*BW_RES+:BW_RES] = 'd0;
            end
        end
    end
endgenerate

reg [NUM_PATCH*NUM_ICHL*BW_RES-1:0]     residual_added;

generate
    for (i=0; i<NUM_PATCH*NUM_ICHL; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                residual_added[i*BW_RES+:BW_RES] <= 'd0;
            end
            else if(buffer_dout_valid)begin
                residual_added[i*BW_RES+:BW_RES] <= mm_reshape_din_exend[i*BW_RES+:BW_RES] + shortcut_exend[i*BW_RES+:BW_RES];
            end
            else begin
                residual_added[i*BW_RES+:BW_RES] <= 'd0;
            end
        end
    end
endgenerate

//截位（向下取整）
// reg [NUM_PATCH*NUM_ICHL*BW-1:0]     residual_added_truncted;
// generate
//     for (i=0; i<NUM_PATCH*NUM_ICHL; i=i+1) begin
//         always @( *) begin
//             case (trunc_point_pos)
//                 'd0: residual_added_truncted[i*BW+:BW] = {residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+0)+:(BW-1)]};
//                 'd1: residual_added_truncted[i*BW+:BW] = {residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+1)+:(BW-1)]};
//                 'd2: residual_added_truncted[i*BW+:BW] = {residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+2)+:(BW-1)]};
//                 'd3: residual_added_truncted[i*BW+:BW] = {residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+3)+:(BW-1)]};
//                 default:residual_added_truncted[i*BW+:BW] = 'd0;
//             endcase
//         end
//     end
// endgenerate

//截位（四舍五入）
wire [NUM_PATCH*NUM_ICHL*BW-1:0]     residual_added_truncted;
reg carry_bit[NUM_PATCH*NUM_ICHL-1:0];
reg carry_bit_1[NUM_PATCH*NUM_ICHL-1:0];
reg [NUM_PATCH*NUM_ICHL*(BW+1)-1:0] trunc_round;
generate
    for (i=0; i<NUM_PATCH*NUM_ICHL; i=i+1) begin
        always @( *) begin
            case (trunc_point_pos)
                // 'd0:carry_bit[i] = residual_added[(i+1)*BW_RES-1]? residual_added[(i*BW_RES+0)+:(BW-1)];
                'd1:carry_bit[i] = residual_added[(i+1)*BW_RES-1]? (residual_added[i*BW_RES+0]&(|residual_added[i*BW_RES+0])) : residual_added[i*BW_RES+0];
                'd2:carry_bit[i] = residual_added[(i+1)*BW_RES-1]? (residual_added[i*BW_RES+1]&(|residual_added[i*BW_RES+1:i*BW_RES])) : residual_added[i*BW_RES+1];
                'd3:carry_bit[i] = residual_added[(i+1)*BW_RES-1]? (residual_added[i*BW_RES+2]&(|residual_added[i*BW_RES+2:i*BW_RES])) : residual_added[i*BW_RES+2];
                default: carry_bit[i] = 1'b0;
            endcase
        end
        always @( *) begin
            case (trunc_point_pos)
                // 'd0:carry_bit[i] = residual_added[(i+1)*BW_RES-1]? residual_added[(i*BW_RES+0)+:(BW-1)];
                'd1:carry_bit_1[i] = residual_added[i*BW_RES+1]? carry_bit[i] : 'd0;
                'd2:carry_bit_1[i] = residual_added[i*BW_RES+2]? carry_bit[i] : (residual_added[i*BW_RES+1]&(|residual_added[i*BW_RES]));
                'd3:carry_bit_1[i] = residual_added[i*BW_RES+3]? carry_bit[i] : (residual_added[i*BW_RES+2]&(|residual_added[i*BW_RES+1:i*BW_RES]));
                default: carry_bit_1[i] = 1'b0;
            endcase
        end
        always @( *) begin
            case (trunc_point_pos)
                'd0:trunc_round[i*(BW+1)+:(BW+1)] = {residual_added[(i+1)*BW_RES-1],residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+0)+:(BW-1)]};
                'd1:trunc_round[i*(BW+1)+:(BW+1)] = {residual_added[(i+1)*BW_RES-1],residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+1)+:(BW-1)]}+carry_bit_1[i];
                'd2:trunc_round[i*(BW+1)+:(BW+1)] = {residual_added[(i+1)*BW_RES-1],residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+2)+:(BW-1)]}+carry_bit_1[i];
                'd3:trunc_round[i*(BW+1)+:(BW+1)] = {residual_added[(i+1)*BW_RES-1],residual_added[(i+1)*BW_RES-1],residual_added[(i*BW_RES+3)+:(BW-1)]}+carry_bit_1[i];
                default: trunc_round[i*(BW+1)+:(BW+1)] = 'd0;
            endcase
        end
        assign residual_added_truncted[i*BW+:BW] = {trunc_round[(i+1)*(BW+1)-1],trunc_round[i*(BW+1)+:7]};
    end
endgenerate

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        dout_valid <= 1'b0;
    end
    else begin
        dout_valid <= buffer_dout_valid;
    end
end

assign dout_to_e_buffer_o = (reshape_state_d2=='d7)? residual_added_truncted:'d0;
assign dout_to_e_buffer_valid_o = (reshape_state_d2=='d7)? dout_valid:'d0;
assign dout_to_ilb_o = (reshape_state_d2=='d8)? residual_added_truncted:'d0;
assign dout_to_ilb_valid_o = (reshape_state_d2=='d8)? dout_valid:'d0;

endmodule //residual_buffer