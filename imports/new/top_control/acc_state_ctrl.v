`timescale 1ns / 1ps

// `default_nettype none

module acc_state_ctrl #(
    parameter NUM_PATCH_GROUP  = 'd7,  // 49/7     max_patch/tile_patch
    parameter NUM_ICHL_GROUP   = 'd96, // 3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP   = 'd48,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_HEAD         = 'd24,
    parameter NUM_PATCH        = 'd7,
    parameter NUM_ICHL         = 'd16,
    parameter NUM_OCHL         = 'd32,
    parameter  BW              = 'd8
)(
    input wire                                    clk,
    input wire                                    rstn,      
    
    input wire                                    m_compute_cmp_i,//one window compute complete
    input wire                                    o_compute_cmp_i,                             
      
    output wire [2:0]                             stage_state_o,
    output wire [2:0]                             block_state_o,  
    output wire                                   block_compute_cmp_o,  
    // output wire                                   merge_compute_cmp_o,
    output wire [1:0]                             mm_compute_state_o, //1:swin block   2:merging block                       

    output wire [$clog2(NUM_PATCH_GROUP)-1:0]     num_patch_group_o,//1 group have 7 patches 
    output wire [$clog2(NUM_ICHL_GROUP)-1:0]      num_ichl_group_o,//1 group have 16 ichal
    output wire [$clog2(NUM_OCHL_GROUP)-1:0]      num_ochl_group_o,//1 group have 32 ochal  
    output wire [$clog2(NUM_HEAD)-1:0]            num_head_o,
         
    output wire [1:0]                             sm_in_point_pos_o,
    output wire [2:0]                             gelu_in_point_pos_o,
    output wire [2:0]                             gelu_out_point_pos_o,

    output wire [2:0]                             attn_point_offset_o,
    output wire [2:0]                             attn_trunc_point_pos_o

    //for test
    // output wire                                   out_test_valid                                                
);

// parameter STATE_IDLE = 'd0;
localparam  STG_ONE    = 'd0;
localparam  STG_TWO    = 'd1;
localparam  STG_THREE  = 'd2;
localparam  STG_FOUR   = 'd3;
// localparam  MERGE_ONE  = 'd4;
// localparam  MERGE_TWO  = 'd5;
// localparam  MERGE_THREE= 'd6;
// localparam  STATE_IDLE = 'd7;

reg [3-1:0]  current_state;
reg [3-1:0]  next_state;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        current_state <= STG_ONE;
        // current_state <= STG_FOUR;       //仿真第二阶段
    end
    else begin
        current_state <= next_state;
    end
end

wire stage_1_cmp;
wire stage_2_cmp;
wire stage_3_cmp;
wire stage_4_cmp;
wire merge_1_cmp;
wire merge_2_cmp;
wire merge_3_cmp;

wire block_compute_cmp;
wire merge_compute_cmp;

// always @( *) begin
//     case (current_state)
//         STG_ONE: begin
//             if(stage_1_cmp) next_state = MERGE_ONE; else next_state = current_state;
//         end
//         MERGE_ONE: begin
//             if(merge_1_cmp) next_state = STG_TWO; else next_state = current_state;
//         end
//         STG_TWO: begin
//             if(stage_2_cmp) next_state = MERGE_TWO; else next_state = current_state;
//         end
//         MERGE_TWO: begin
//             if(merge_2_cmp) next_state = STG_THREE; else next_state = current_state;
//         end
//         STG_THREE: begin
//             if(stage_3_cmp) next_state = MERGE_THREE; else next_state = current_state;
//         end
//         MERGE_THREE: begin
//             if(merge_3_cmp) next_state = STG_FOUR; else next_state = current_state;
//         end
//         STG_FOUR: begin
//             if(stage_4_cmp) next_state = STG_ONE; else next_state = current_state;
//         end
//         default: next_state = current_state;
//     endcase
// end

always @( *) begin
    case (current_state)
        STG_ONE: begin
            if(stage_1_cmp) next_state = STG_TWO; else next_state = current_state;
        end
        STG_TWO: begin
            if(stage_2_cmp) next_state = STG_THREE; else next_state = current_state;
        end
        STG_THREE: begin
            if(stage_3_cmp) next_state = STG_FOUR; else next_state = current_state;
        end
        STG_FOUR: begin
            if(stage_4_cmp) next_state = STG_ONE; else next_state = current_state;
        end
        default: next_state = current_state;
    endcase
end

reg [3-1:0]     cnt_computed_block;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_computed_block <= 'd0;
    end
    else if(block_compute_cmp)begin
        if(((current_state==STG_ONE)&&(cnt_computed_block=='d0))||((current_state==STG_TWO)&&(cnt_computed_block=='d1))||((current_state==STG_THREE)&&(cnt_computed_block=='d1))||((current_state==STG_FOUR)&&(cnt_computed_block=='d0)))begin
            cnt_computed_block <= 'd0;
        end
        else begin
            cnt_computed_block <= cnt_computed_block + 1'b1;
        end
    end
end

assign stage_1_cmp = (block_compute_cmp&&(current_state==STG_ONE)&&(cnt_computed_block=='d0))? 1'b1:1'b0; 
assign stage_2_cmp = (block_compute_cmp&&(current_state==STG_TWO)&&(cnt_computed_block=='d1))? 1'b1:1'b0;
assign stage_3_cmp = (block_compute_cmp&&(current_state==STG_THREE)&&(cnt_computed_block=='d1))? 1'b1:1'b0;
assign stage_4_cmp = (block_compute_cmp&&(current_state==STG_FOUR)&&(cnt_computed_block=='d0))? 1'b1:1'b0;

// assign merge_1_cmp = (merge_compute_cmp&&(current_state==MERGE_ONE))? 1'b1:1'b0;
// assign merge_2_cmp = (merge_compute_cmp&&(current_state==MERGE_TWO))? 1'b1:1'b0;
// assign merge_3_cmp = (merge_compute_cmp&&(current_state==MERGE_THREE))? 1'b1:1'b0;

//cnt window
localparam NUM_WINDOW_STG1 = 'd576;  //168*168
localparam NUM_WINDOW_STG2 = 'd144;  //84*84
localparam NUM_WINDOW_STG3 = 'd36;   //42*42
localparam NUM_WINDOW_STG4 = 'd9;    //21*21

reg [$clog2(NUM_WINDOW_STG1)-1:0]    cnt_computed_window;
// reg [$clog2(NUM_WINDOW_STG2)-1:0]    cnt_computed_window_merge;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_computed_window <= 'd0;
    end
    else if(m_compute_cmp_i)begin
        if(((current_state==STG_ONE)&&(cnt_computed_window==(NUM_WINDOW_STG1-1)))||((current_state==STG_TWO)&&(cnt_computed_window==(NUM_WINDOW_STG2-1)))||((current_state==STG_THREE)&&(cnt_computed_window==(NUM_WINDOW_STG3-1)))||((current_state==STG_FOUR)&&(cnt_computed_window==(NUM_WINDOW_STG4-1))))begin
            cnt_computed_window <= 'd0;
        end
        else begin
            cnt_computed_window <= cnt_computed_window + 1'b1;
        end
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         cnt_computed_window_merge <= 'd0;
//     end
//     else if(m_compute_cmp_i)begin
//         if(((current_state==MERGE_ONE)&&(cnt_computed_window==(NUM_WINDOW_STG2-1)))||((current_state==MERGE_TWO)&&(cnt_computed_window==(NUM_WINDOW_STG3-1)))||((current_state==MERGE_THREE)&&(cnt_computed_window==(NUM_WINDOW_STG4-1))))begin
//             cnt_computed_window_merge <= 'd0;
//         end
//         else begin
//             cnt_computed_window_merge <= cnt_computed_window_merge + 1'b1;
//         end
//     end
// end

assign block_compute_cmp = (m_compute_cmp_i&&(((current_state==STG_ONE)&&(cnt_computed_window==(NUM_WINDOW_STG1-1)))||((current_state==STG_TWO)&&(cnt_computed_window==(NUM_WINDOW_STG2-1)))||((current_state==STG_THREE)&&(cnt_computed_window==(NUM_WINDOW_STG3-1)))||((current_state==STG_FOUR)&&(cnt_computed_window==(NUM_WINDOW_STG4-1)))))? 1'b1:1'b0; 
assign block_compute_cmp_o = block_compute_cmp;
// assign merge_compute_cmp = (m_compute_cmp_i&&((current_state==MERGE_ONE)&&(cnt_computed_window==(NUM_WINDOW_STG2-1)))||((current_state==MERGE_TWO)&&(cnt_computed_window==(NUM_WINDOW_STG3-1)))||((current_state==MERGE_THREE)&&(cnt_computed_window==(NUM_WINDOW_STG4-1))))? 1'b1:1'b0; 
// assign merge_compute_cmp_o = merge_compute_cmp;

assign stage_state_o = current_state;
assign block_state_o = cnt_computed_block;

reg [$clog2(NUM_PATCH_GROUP)-1:0]     num_patch_group;
reg [$clog2(NUM_ICHL_GROUP)-1:0]      num_ichl_group;
reg [$clog2(NUM_OCHL_GROUP)-1:0]      num_ochl_group;
reg [$clog2(NUM_HEAD)-1:0]            num_head;

always @( *) begin
    case (current_state)
        STG_ONE:    begin num_patch_group = 'd7; num_ichl_group = 'd6;  num_ochl_group = 'd3;  num_head = 'd3; end
        STG_TWO:    begin num_patch_group = 'd7; num_ichl_group = 'd12; num_ochl_group = 'd6;  num_head = 'd6; end 
        STG_THREE:  begin num_patch_group = 'd7; num_ichl_group = 'd24; num_ochl_group = 'd12; num_head = 'd12; end
        STG_FOUR:   begin num_patch_group = 'd7; num_ichl_group = 'd48; num_ochl_group = 'd24; num_head = 'd24; end
        // MERGE_ONE:  begin num_patch_group = 'd7; num_ichl_group = 'd12; num_ochl_group = 'd6;  num_head = 'd6; end
        // MERGE_TWO:  begin num_patch_group = 'd7; num_ichl_group = 'd24; num_ochl_group = 'd12;  num_head = 'd12; end
        // MERGE_THREE:begin num_patch_group = 'd7; num_ichl_group = 'd48; num_ochl_group = 'd24; num_head = 'd24; end
        default:    begin num_patch_group = 'd0; num_ichl_group = 'd0;  num_ochl_group = 'd0;  num_head = 'd0; end
    endcase
end

reg [$clog2(NUM_HEAD)-1:0]   num_head_d1;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        num_head_d1 <= 'd0;
    end
    else begin
        num_head_d1 <= num_head; 
    end
end

assign num_patch_group_o = num_patch_group;
assign num_ichl_group_o = num_ichl_group;
assign num_ochl_group_o = num_ochl_group;
assign num_head_o = num_head_d1;

reg [1:0]     mm_compute_state;  // 2代表含merge
// always @( *) begin
//     case (current_state)
//         STG_ONE,STG_TWO,STG_THREE,STG_FOUR: mm_compute_state = 'd1;
//         MERGE_ONE,MERGE_TWO,MERGE_THREE: mm_compute_state = 'd2;
//         default: mm_compute_state = 'd0;
//     endcase
// end 
always @( *) begin
    case ({stage_state_o,block_state_o})
        6'b000000,6'b001001,6'b010001:mm_compute_state = 'd1;
        6'b001000,6'b010000,6'b011000:mm_compute_state = 'd2;
        default: mm_compute_state = 'd0;
    endcase
end
assign mm_compute_state_o = mm_compute_state;

reg [1:0] sm_in_point_pos;
reg [2:0] gelu_in_point_pos;
reg [2:0] gelu_out_point_pos;

reg [2:0] attn_point_offset;
reg [2:0] attn_trunc_point_pos;

always @( *) begin
    case ({stage_state_o,block_state_o})
        6'b000000: begin sm_in_point_pos = 'd1; gelu_in_point_pos = 'd1; gelu_out_point_pos = 'd1; attn_point_offset = 'd4; attn_trunc_point_pos = 'd4; end
        6'b001000: begin sm_in_point_pos = 'd2; gelu_in_point_pos = 'd2; gelu_out_point_pos = 'd3; attn_point_offset = 'd2; attn_trunc_point_pos = 'd2; end
        6'b001001: begin sm_in_point_pos = 'd2; gelu_in_point_pos = 'd2; gelu_out_point_pos = 'd2; attn_point_offset = 'd2; attn_trunc_point_pos = 'd2; end
        6'b010000: begin sm_in_point_pos = 'd3; gelu_in_point_pos = 'd3; gelu_out_point_pos = 'd3; attn_point_offset = 'd0; attn_trunc_point_pos = 'd0; end
        6'b010001: begin sm_in_point_pos = 'd2; gelu_in_point_pos = 'd3; gelu_out_point_pos = 'd3; attn_point_offset = 'd2; attn_trunc_point_pos = 'd2; end
        6'b011000: begin sm_in_point_pos = 'd2; gelu_in_point_pos = 'd0; gelu_out_point_pos = 'd0; attn_point_offset = 'd1; attn_trunc_point_pos = 'd2; end
        default:begin sm_in_point_pos = 'd0; gelu_in_point_pos = 'd0; gelu_out_point_pos = 'd0; attn_point_offset = 'd0; attn_trunc_point_pos = 'd0; end
    endcase
end

assign sm_in_point_pos_o = sm_in_point_pos;
assign gelu_in_point_pos_o = gelu_in_point_pos;
assign gelu_out_point_pos_o = gelu_out_point_pos;

assign attn_point_offset_o = attn_point_offset;
assign attn_trunc_point_pos_o = attn_trunc_point_pos;

// ila_acc_ctrl ila_acc_ctrl_inst (
// 	.clk(clk), // input wire clk

// 	.probe0(current_state), // input wire [0:0]  probe0  
// 	.probe1(block_state_o), // input wire [0:0]  probe1 
// 	.probe2(cnt_computed_window) // input wire [0:0]  probe2 
// );

//for test
// assign out_test_valid = (stage_state_o=='d0)&(block_state_o=='d1);

endmodule //acc_state_ctrl