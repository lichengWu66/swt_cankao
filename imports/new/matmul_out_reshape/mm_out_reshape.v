`timescale 1ns / 1ps

// `default_nettype none

module mm_out_reshape #(
    // parameter INPUT_BUFFER_DEPTH = 'd1344, //Buffer中最大的深度,暂定
    parameter NUM_PATCH_GROUP    = 'd7,  //  49/16    max_patch/tile_patch
    parameter NUM_ICHL_GROUP     = 'd192, // 3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP     = 'd96,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_HEAD           = 'd24,
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    // parameter BW_MM_OUT          = 'd22,
    parameter BW                 = 'd8,
    parameter BW_SM              = 'd8,
    parameter BW_GELU            = 'd8, 
    parameter BW_LN              = 'd8,   
    parameter GELU_IN_LENGTH     = 'd8,
    parameter SM_IN_LENGTH       = 'd49
)(
    input wire                                      clk,
    input wire                                      rstn,
    //from top state control 
    input wire [4-1:0]                              reshape_state_i,                
    input wire [$clog2(NUM_PATCH_GROUP)-1:0]        num_patch_group_i,//1 group have 7 patches 
    input wire [$clog2(NUM_OCHL_GROUP)-1:0]         num_ochl_group_i,//1 group have 32 ochal 
    input wire [$clog2(NUM_HEAD)-1:0]               num_head_i,

    //from matmul unit    
    input wire [NUM_PATCH*NUM_OCHL*BW-1:0]          mm_result_i,
    input wire                                      mm_result_valid_i,
    input wire                                      mm_result_valid_pre_i,

    
    input wire                                      mm_q_buffer_wt_allowed_i,
    input wire                                      mm_k_buffer_wt_allowed_i,
    input wire                                      mm_v_buffer_wt_allowed_i,
    input wire                                      mm_d_buffer_wt_allowed_i,
    input wire                                      sm_in_buffer_wt_allowed_i,
    input wire                                      ilb_wt_allowed_i,    

    input wire                                      reshape_state_fifo_empty_i,

    input wire [2:0]                                attn_point_offset_i,
    input wire [2:0]                                attn_trunc_point_pos_i, 

    // from ddr
    input wire [392-1:0]                            ddr_re_bias_din_i,
    input wire                                      ddr_re_bias_din_valid_i,

    input wire [2:0]                                stage_state_i,
    input wire                                      relative_bias_rd_cmp_i,

    output wire                                     reshape_state_fifo_pop_o,                                         
    
    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]         mm_result_separate_o,
    output wire                                     mm_q_wt_en_o,
    // output wire [NUM_PATCH*NUM_ICHL*BW-1:0]         mm_q_din_o,
    output wire                                     mm_q_wt_cmp_o,
    
    output wire                                     mm_k_wt_en_o,
    output wire [NUM_OCHL*NUM_ICHL*BW-1:0]          mm_k_din_o,   
    output wire                                     mm_k_wt_cmp_o,
    
    output wire                                     mm_v_wt_en_o,
    output wire [NUM_OCHL*NUM_ICHL*BW-1:0]          mm_v_din_o,
    output wire                                     mm_v_wt_cmp_o,
    
    // output wire                                     rd_bias_buffer_en_o,//读relative position bias
    // output wire                                     rd_bias_buffer_cmp_o,
    // output wire [$clog2(NUM_PATCH)-1:0]             rd_bias_buffer_addr_o,

    output wire                                     sm_in_valid_o,
    output wire [NUM_PATCH*SM_IN_LENGTH*BW_SM-1:0]  sm_in_din_o,
    output wire                                     sm_in_reshape_cmp_o,     
    
    output wire                                     mm_d_wt_en_o,
    // output wire [49*NUM_ICHL*BW-1:0]                mm_d_din_o,
    // output wire                                     mm_d_wt_cmp_o,                           
        
    output wire                                     gelu_in_valid_o,
    // output wire [NUM_PATCH*NUM_ICHL*BW_GELU-1:0]    gelu_in_din_o,
    output wire                                     gelu_in_cmp_o,

    output wire                                     res_em_valid_pre_o,
    // output wire [NUM_PATCH*NUM_ICHL*BW_LN-1:0]      res_em_din_o,
    output wire                                     res_em_wt_cmp_o,
    
    output wire                                     ilb_in_wt_en_o,     //to inter layer buffer or ddr
    // output wire [NUM_PATCH*NUM_ICHL*BW_LN-1:0]      ilb_in_din_o,
    output wire                                     ilb_in_wt_cmp_o,

    output wire                                     kv_reshape_cmp_o,

    output wire                                     relative_bias_empty_o,
    output wire                                     relative_bias_full_o
    //for test
    // output wire                                     a_dout_valid,
    // output wire [NUM_PATCH*16*BW-1:0]         a_dout

);


genvar i,j;

localparam STATE_IDLE           = 'd0;
localparam STATE_Q_TO_MM_INPUT  = 'd1;
localparam STATE_K_TO_MM_WEIGHT = 'd2;
localparam STATE_V_TO_MM_WEIGHT = 'd3;
localparam STATE_A_TO_SOFTMAX   = 'd4;
localparam STATE_D_TO_MM_INPUT  = 'd5;     //to DL Buffer  
localparam STATE_H_TO_GELU      = 'd6; 
localparam STATE_E_TO_RESIDUAL  = 'd7;
localparam STATE_M_TO_RESIDUAL  = 'd8;
localparam STATE_O_TO_ILB       = 'd9;


// assign reshape_state_fifo_pop_o = mm_result_valid_pre_i;
wire  kv_reshape_cmp;
assign kv_reshape_cmp_o = kv_reshape_cmp;

reg combine_reg_valid_d1;
reg                                                   mm_result_reshape_cmp;
reg [$clog2(NUM_PATCH_GROUP*NUM_OCHL_GROUP)-1:0]      cnt_mm_result;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_mm_result <= 'd0;
    end
    else if(mm_result_reshape_cmp)begin
        cnt_mm_result <= 'd0;
    end
    else if(mm_result_valid_i)begin
        cnt_mm_result <= cnt_mm_result + 1'b1;
    end
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_result_reshape_cmp <= 1'b0;
    end
    else if((cnt_mm_result==(num_patch_group_i*num_ochl_group_i-1))&&mm_result_valid_i)begin
        mm_result_reshape_cmp <= 1'b1;
    end
    else begin
        mm_result_reshape_cmp <= 1'b0;
    end
end

assign reshape_state_fifo_pop_o = (((reshape_state_i==STATE_K_TO_MM_WEIGHT)&&kv_reshape_cmp)||
                                   ((reshape_state_i==STATE_V_TO_MM_WEIGHT)&&kv_reshape_cmp)||
                                   ((reshape_state_i==STATE_Q_TO_MM_INPUT)&&mm_result_reshape_cmp)||
                                   ((reshape_state_i==STATE_A_TO_SOFTMAX)&&mm_result_reshape_cmp)||
                                   ((reshape_state_i==STATE_D_TO_MM_INPUT)&&combine_reg_valid_d1)||
                                   ((reshape_state_i==STATE_H_TO_GELU)&&mm_result_reshape_cmp)||
                                   ((reshape_state_i==STATE_E_TO_RESIDUAL)&&mm_result_reshape_cmp)||
                                   ((reshape_state_i==STATE_M_TO_RESIDUAL)&&mm_result_reshape_cmp)||
                                   ((reshape_state_i==STATE_O_TO_ILB)&&mm_result_reshape_cmp));

wire [NUM_OCHL*BW-1:0]      mm_result_split[NUM_PATCH-1:0];
generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        assign mm_result_split[i] = mm_result_i[i*NUM_OCHL*BW+:NUM_OCHL*BW];
    end
endgenerate

reg [NUM_OCHL*BW-1:0]      mm_result_split_d1[NUM_PATCH-1:0];
generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                mm_result_split_d1[i] <= 'd0;
            end
            else begin
                mm_result_split_d1[i] <= mm_result_split[i];
            end
        end
    end
endgenerate

//to softmax
assign sm_in_reshape_cmp_o = (reshape_state_i==STATE_A_TO_SOFTMAX)? mm_result_reshape_cmp:'d0;

wire sm_din_combine_flag;
reg [49*BW_SM-1:0]     sm_din_combine[NUM_PATCH-1:0];

reg      cnt_mm_result_sm;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_mm_result_sm <= 'd0;
    end
    else if(mm_result_reshape_cmp)begin
        cnt_mm_result_sm <= 'd0;
    end
    else if(mm_result_valid_i)begin
        cnt_mm_result_sm <= cnt_mm_result_sm + 1'b1;
    end
end
assign sm_din_combine_flag = ((reshape_state_i==STATE_A_TO_SOFTMAX)&&mm_result_valid_i&&(cnt_mm_result_sm==1))? 1'b1:1'b0;

generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        always @( *) begin
            if((reshape_state_i==STATE_A_TO_SOFTMAX)&mm_result_valid_i)begin
                case (sm_din_combine_flag)
                    1'b0: begin sm_din_combine[i][32*BW_SM-1:0] =  mm_result_split[i];   sm_din_combine[i][49*BW_SM-1:32*BW_SM] =  mm_result_split[i]; end
                    1'b1: begin sm_din_combine[i][32*BW_SM-1:0] =  mm_result_split_d1[i];sm_din_combine[i][49*BW_SM-1:32*BW_SM] =  mm_result_split[i][17*BW_SM-1:0]; end //因为K矩阵补零了，这里将补零去除
                    default: begin sm_din_combine[i][32*BW_SM-1:0] = 'd0;             sm_din_combine[i][49*BW_SM-1:32*BW_SM] = 'd0; end
                endcase
            end
            else begin
                sm_din_combine[i] = 'd0;
            end
        end
    end
endgenerate

wire [NUM_PATCH*SM_IN_LENGTH*BW_SM-1:0]   attn_reshaped;
assign attn_reshaped = (sm_din_combine_flag)? {sm_din_combine[6],sm_din_combine[5],sm_din_combine[4],sm_din_combine[3],sm_din_combine[2],sm_din_combine[1],sm_din_combine[0]}:'d0; 

//先加上relative pos bias
//bias的读使能和读地址生成
wire                                     rd_bias_buffer_en;
wire                                     rd_bias_buffer_cmp;
// wire [$clog2(NUM_PATCH)-1:0]             rd_bias_buffer_addr;
assign rd_bias_buffer_en = ((reshape_state_i==STATE_A_TO_SOFTMAX)&&mm_result_valid_i&&(~sm_din_combine_flag))? 1'b1:1'b0;   //在reshape结果有效的前一个周期读bias

reg [$clog2(NUM_PATCH)-1:0]      bias_rd_addr;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        bias_rd_addr <= 'd0;
    end
    else if(rd_bias_buffer_cmp)begin
        bias_rd_addr <= 'd0;
    end
    else if(rd_bias_buffer_en)begin
        bias_rd_addr <= bias_rd_addr + 1'b1;
    end
end
assign rd_bias_buffer_cmp = (rd_bias_buffer_en&&(bias_rd_addr==(NUM_PATCH-1)))? 1'b1:1'b0;

reg [$clog2(NUM_HEAD)-1:0]      a_computed_head;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        a_computed_head <= 'd0;
    end
    else if(rd_bias_buffer_cmp)begin
        if(a_computed_head==(num_head_i-1))begin
            a_computed_head <= 'd0;
        end
        else begin
            a_computed_head <= a_computed_head + 1'b1;
        end
    end
end
wire bias_buffer_clear;
assign bias_buffer_clear = (rd_bias_buffer_cmp&&(a_computed_head==(num_head_i-1)))? 1'b1:1'b0;

wire [NUM_PATCH*SM_IN_LENGTH*BW-1:0]      relative_pos_bias;
relative_pos_bias_buffer #(
    .RAM_DEPTH ( 'd168  ),
    .RAM_WIDTH ( 'd2744 ),
    .BW        ( BW     ))
 u_relative_pos_bias_buffer (
    .clk                     ( clk                   ),
    .rstn                    ( rstn                  ),
    .ddr_re_bias_din_i       ( ddr_re_bias_din_i     ),
    .ddr_re_bias_din_valid_i ( ddr_re_bias_din_valid_i),
    .reshape_rd_en_i         ( rd_bias_buffer_en     ),
    .reshape_rd_addr_i       ( {5'd0,bias_rd_addr}   ),
    .reshape_rd_cmp_i        ( rd_bias_buffer_cmp    ),
    .bias_buffer_clear_i     ( bias_buffer_clear     ),
    .stage_state_i           ( stage_state_i         ),
    .relative_bias_rd_cmp_i  ( relative_bias_rd_cmp_i),

    .bias_dout_o             ( relative_pos_bias     ),
    .buffer_empty_o          ( relative_bias_empty_o ),
    .buffer_full_o           ( relative_bias_full_o  )
);


//将bias的小数点与attn对齐
//全部扩展到11位
localparam BW_ATTN = 'd13;
reg [NUM_PATCH*SM_IN_LENGTH*BW_ATTN-1:0]     attn_exend;
reg [NUM_PATCH*SM_IN_LENGTH*BW_ATTN-1:0]     bias_exend;

generate
    for (i=0; i<NUM_PATCH*SM_IN_LENGTH; i=i+1) begin
        always @( *) begin
            case (attn_point_offset_i)
                'd0: begin 
                        attn_exend[i*BW_ATTN+:BW_ATTN] = {{5{attn_reshaped[(i+1)*BW_SM-1]}},attn_reshaped[i*BW_SM+:BW_SM]};
                        bias_exend[i*BW_ATTN+:BW_ATTN] = {{5{relative_pos_bias[(i+1)*BW_SM-1]}},relative_pos_bias[i*BW_SM+:BW_SM]};
                        end
                'd1: begin 
                        attn_exend[i*BW_ATTN+:BW_ATTN] = {{4{attn_reshaped[(i+1)*BW_SM-1]}},attn_reshaped[i*BW_SM+:BW_SM],1'b0};
                        bias_exend[i*BW_ATTN+:BW_ATTN] = {{5{relative_pos_bias[(i+1)*BW_SM-1]}},relative_pos_bias[i*BW_SM+:BW_SM]};
                        end
                'd2: begin 
                        attn_exend[i*BW_ATTN+:BW_ATTN] = {{3{attn_reshaped[(i+1)*BW_SM-1]}},attn_reshaped[i*BW_SM+:BW_SM],2'b0};
                        bias_exend[i*BW_ATTN+:BW_ATTN] = {{5{relative_pos_bias[(i+1)*BW_SM-1]}},relative_pos_bias[i*BW_SM+:BW_SM]};
                     end
                'd4: begin 
                        attn_exend[i*BW_ATTN+:BW_ATTN] = {{1{attn_reshaped[(i+1)*BW_SM-1]}},attn_reshaped[i*BW_SM+:BW_SM],4'b0};
                        bias_exend[i*BW_ATTN+:BW_ATTN] = {{5{relative_pos_bias[(i+1)*BW_SM-1]}},relative_pos_bias[i*BW_SM+:BW_SM]};
                     end
                default: begin attn_exend[i*BW_ATTN+:BW_ATTN] = 'd0; bias_exend[i*BW_ATTN+:BW_ATTN] = 'd0; end
        endcase
        end
    end
endgenerate

reg [NUM_PATCH*SM_IN_LENGTH*BW_ATTN-1:0]     attn_reshaped_add_bias;
wire [NUM_PATCH*SM_IN_LENGTH*BW-1:0]          attn_truncated;
generate
    for (i=0; i<NUM_PATCH*SM_IN_LENGTH; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                attn_reshaped_add_bias[i*BW_ATTN+:BW_ATTN] <= 'd0;
            end
            else if(sm_din_combine_flag)begin
                attn_reshaped_add_bias[i*BW_ATTN+:BW_ATTN] <= attn_exend[i*BW_ATTN+:BW_ATTN] + bias_exend[i*BW_ATTN+:BW_ATTN];
            end
            else begin
                attn_reshaped_add_bias[i*BW_ATTN+:BW_ATTN] <= 'd0;
            end
        end
    end
endgenerate

//截位（向下取整）
// generate
//     for (i=0; i<NUM_PATCH*SM_IN_LENGTH; i=i+1) begin
//         always @( *) begin
//             case (attn_trunc_point_pos_i)
//                 'd0:attn_truncated[i*BW+:BW] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+0)+:(BW-1)]};
//                 'd1:attn_truncated[i*BW+:BW] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+1)+:(BW-1)]};
//                 'd2:attn_truncated[i*BW+:BW] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+2)+:(BW-1)]};
//             endcase
//         end
//     end
// endgenerate

//截位（四舍五入）
reg carry_bit[NUM_PATCH*SM_IN_LENGTH-1:0];
reg carry_bit_1[NUM_PATCH*SM_IN_LENGTH-1:0];
reg [NUM_PATCH*SM_IN_LENGTH*(BW+1)-1:0] trunc_round;
generate
    for (i=0; i<NUM_PATCH*SM_IN_LENGTH; i=i+1) begin
        always @( *) begin
            case (attn_trunc_point_pos_i)
                // 'd0:carry_bit[i] = attn_reshaped_add_bias[(i+1)*BW_ATTN-1]? attn_reshaped_add_bias[(i*BW_ATTN+0)+:(BW-1)];
                'd1:carry_bit[i] = attn_reshaped_add_bias[(i+1)*BW_ATTN-1]? (attn_reshaped_add_bias[i*BW_ATTN+0]&(|attn_reshaped_add_bias[i*BW_ATTN+0])) : attn_reshaped_add_bias[i*BW_ATTN+0];
                'd2:carry_bit[i] = attn_reshaped_add_bias[(i+1)*BW_ATTN-1]? (attn_reshaped_add_bias[i*BW_ATTN+1]&(|attn_reshaped_add_bias[i*BW_ATTN+1:i*BW_ATTN])) : attn_reshaped_add_bias[i*BW_ATTN+1];
                'd3:carry_bit[i] = attn_reshaped_add_bias[(i+1)*BW_ATTN-1]? (attn_reshaped_add_bias[i*BW_ATTN+2]&(|attn_reshaped_add_bias[i*BW_ATTN+2:i*BW_ATTN])) : attn_reshaped_add_bias[i*BW_ATTN+2];
                'd4:carry_bit[i] = attn_reshaped_add_bias[(i+1)*BW_ATTN-1]? (attn_reshaped_add_bias[i*BW_ATTN+3]&(|attn_reshaped_add_bias[i*BW_ATTN+3:i*BW_ATTN])) : attn_reshaped_add_bias[i*BW_ATTN+3];
                default: carry_bit[i] = 1'b0;
            endcase
        end
        always @( *) begin
            case (attn_trunc_point_pos_i)
                // 'd0:carry_bit[i] = attn_reshaped_add_bias[(i+1)*BW_ATTN-1]? attn_reshaped_add_bias[(i*BW_ATTN+0)+:(BW-1)];
                'd1:carry_bit_1[i] = attn_reshaped_add_bias[i*BW_ATTN+1]?  carry_bit[i]: 'd0;
                'd2:carry_bit_1[i] = attn_reshaped_add_bias[i*BW_ATTN+2]?  carry_bit[i]: (attn_reshaped_add_bias[i*BW_ATTN+1]&(|attn_reshaped_add_bias[i*BW_ATTN]));
                'd3:carry_bit_1[i] = attn_reshaped_add_bias[i*BW_ATTN+3]?  carry_bit[i]: (attn_reshaped_add_bias[i*BW_ATTN+2]&(|attn_reshaped_add_bias[i*BW_ATTN+1:i*BW_ATTN]));
                'd4:carry_bit_1[i] = attn_reshaped_add_bias[i*BW_ATTN+4]?  carry_bit[i]: (attn_reshaped_add_bias[i*BW_ATTN+3]&(|attn_reshaped_add_bias[i*BW_ATTN+2:i*BW_ATTN]));
                default: carry_bit_1[i] = 1'b0;
            endcase
        end
        always @( *) begin
            case (attn_trunc_point_pos_i)
                'd0:trunc_round[i*(BW+1)+:(BW+1)] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+0)+:(BW-1)]};
                'd1:trunc_round[i*(BW+1)+:(BW+1)] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+1)+:(BW-1)]}+carry_bit_1[i];
                'd2:trunc_round[i*(BW+1)+:(BW+1)] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+2)+:(BW-1)]}+carry_bit_1[i];
                'd3:trunc_round[i*(BW+1)+:(BW+1)] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+3)+:(BW-1)]}+carry_bit_1[i];
                'd4:trunc_round[i*(BW+1)+:(BW+1)] = {attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i+1)*BW_ATTN-1],attn_reshaped_add_bias[(i*BW_ATTN+4)+:(BW-1)]}+carry_bit_1[i];
                default: trunc_round[i*(BW+1)+:(BW+1)] = 'd0;
            endcase
        end
        assign attn_truncated[i*BW+:BW] = {trunc_round[(i+1)*(BW+1)-1],trunc_round[i*(BW+1)+:7]};
    end
endgenerate

reg sm_in_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        sm_in_valid <= 1'b0;
    end
    else begin
        sm_in_valid <= sm_din_combine_flag;
    end
end

assign sm_in_din_o = attn_truncated;
assign sm_in_valid_o = sm_in_valid;

//KVD reshape
reg [NUM_OCHL*BW-1:0]       combine_reg[49-1:0];

// wire  kv_reshape_cmp;
// reg combine_reg_valid_d1;
generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                combine_reg[i+0*NUM_PATCH] <= 'd0;
                combine_reg[i+1*NUM_PATCH] <= 'd0;
                combine_reg[i+2*NUM_PATCH] <= 'd0;
                combine_reg[i+3*NUM_PATCH] <= 'd0;
                combine_reg[i+4*NUM_PATCH] <= 'd0;
                combine_reg[i+5*NUM_PATCH] <= 'd0;
                combine_reg[i+6*NUM_PATCH] <= 'd0;
            end
            else if(mm_result_valid_i&&((reshape_state_i==STATE_K_TO_MM_WEIGHT)||(reshape_state_i==STATE_V_TO_MM_WEIGHT)||(reshape_state_i==STATE_D_TO_MM_INPUT)))begin
                case (cnt_mm_result)
                    'd0:  combine_reg[i+0*NUM_PATCH] <= mm_result_split[i];
                    'd1:  combine_reg[i+1*NUM_PATCH] <= mm_result_split[i];    
                    'd2:  combine_reg[i+2*NUM_PATCH] <= mm_result_split[i];
                    'd3:  combine_reg[i+3*NUM_PATCH] <= mm_result_split[i];
                    'd4:  combine_reg[i+4*NUM_PATCH] <= mm_result_split[i];
                    'd5:  combine_reg[i+5*NUM_PATCH] <= mm_result_split[i];
                    'd6:  combine_reg[i+6*NUM_PATCH] <= mm_result_split[i];
                endcase
            end
            // else if(kv_reshape_cmp||combine_reg_valid_d1)begin
            //     combine_reg[i+0*NUM_PATCH] <= 'd0;
            //     combine_reg[i+1*NUM_PATCH] <= 'd0;
            //     combine_reg[i+2*NUM_PATCH] <= 'd0;
            //     combine_reg[i+3*NUM_PATCH] <= 'd0;
            //     combine_reg[i+4*NUM_PATCH] <= 'd0;
            //     combine_reg[i+5*NUM_PATCH] <= 'd0;
            //     combine_reg[i+6*NUM_PATCH] <= 'd0;
            // end
        end
    end
endgenerate
//实现矩阵转置
reg [49*BW-1:0]   transpose_reg[NUM_OCHL-1:0];
generate
    for (i = 0; i < NUM_OCHL; i = i + 1) begin: row_loop
        for (j = 0; j < 49; j = j + 1) begin: col_loop
            always @(*) begin
                if(reshape_state_i==STATE_V_TO_MM_WEIGHT)begin
                    transpose_reg[i][j*BW +: BW] = combine_reg[j][i*BW +: BW];
                end
                else begin
                    transpose_reg[i][j*BW +: BW] = 'd0;
                end
            end
        end
    end
endgenerate

reg kv_reshape_en;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        kv_reshape_en <= 1'b0;
    end
    else if(mm_result_valid_i&&((reshape_state_i==STATE_K_TO_MM_WEIGHT)||(reshape_state_i==STATE_V_TO_MM_WEIGHT))&&(cnt_mm_result==6))begin
        kv_reshape_en <= 1'b1;
    end
    else if(kv_reshape_cmp)begin
        kv_reshape_en <= 1'b0;
    end
end

reg [1:0]    cnt_kv_reshape;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_kv_reshape <= 'd0;
    end
    else if(kv_reshape_en)begin
        if(cnt_kv_reshape=='d3)begin
            cnt_kv_reshape <= 'd0;
        end
        else begin
            cnt_kv_reshape <= cnt_kv_reshape + 1'b1;
        end
    end
end

assign kv_reshape_cmp = (kv_reshape_en&&(cnt_kv_reshape=='d3))? 1'b1:1'b0;

reg [NUM_OCHL*NUM_ICHL*BW-1:0]          mm_v_din;
reg [NUM_OCHL*NUM_ICHL*BW-1:0]          mm_k_din;
// always @( *) begin
//     if(kv_reshape_en)begin
//         if(reshape_state_i==STATE_V_TO_MM_WEIGHT)begin
//             case ({cnt_kv_reshape})
//                 'd0: mm_v_din = {combine_reg[15],combine_reg[14],combine_reg[13],combine_reg[12],combine_reg[11],combine_reg[10],combine_reg[9],combine_reg[8],combine_reg[7],combine_reg[6],combine_reg[5],combine_reg[4],combine_reg[3],combine_reg[2],combine_reg[1],combine_reg[0]};
//                 'd1: mm_v_din = {combine_reg[31],combine_reg[30],combine_reg[29],combine_reg[28],combine_reg[27],combine_reg[26],combine_reg[25],combine_reg[24],combine_reg[23],combine_reg[22],combine_reg[21],combine_reg[20],combine_reg[19],combine_reg[18],combine_reg[17],combine_reg[16]};
//                 'd2: mm_v_din = {combine_reg[47],combine_reg[46],combine_reg[45],combine_reg[44],combine_reg[43],combine_reg[42],combine_reg[41],combine_reg[40],combine_reg[39],combine_reg[38],combine_reg[37],combine_reg[36],combine_reg[35],combine_reg[34],combine_reg[33],combine_reg[32]};
//                 'd3: mm_v_din = {120'b0,combine_reg[48]};
//             endcase
//         end
//         else if(reshape_state_i==STATE_K_TO_MM_WEIGHT)begin
//             case ({cnt_kv_reshape})
//                 'd0: mm_k_din = {transpose_reg[15][32*BW-1:0],transpose_reg[14][32*BW-1:0],transpose_reg[13][32*BW-1:0],transpose_reg[12][32*BW-1:0],transpose_reg[11][32*BW-1:0],transpose_reg[10][32*BW-1:0],transpose_reg[9][32*BW-1:0],transpose_reg[8][32*BW-1:0],transpose_reg[7][32*BW-1:0],transpose_reg[6][32*BW-1:0],transpose_reg[5][32*BW-1:0],transpose_reg[4][32*BW-1:0],transpose_reg[3][32*BW-1:0],transpose_reg[2][32*BW-1:0],transpose_reg[1][32*BW-1:0],transpose_reg[0][31:0]};
//                 'd1: mm_k_din = {transpose_reg[31][32*BW-1:0],transpose_reg[30][32*BW-1:0],transpose_reg[29][32*BW-1:0],transpose_reg[28][32*BW-1:0],transpose_reg[27][32*BW-1:0],transpose_reg[26][32*BW-1:0],transpose_reg[25][32*BW-1:0],transpose_reg[24][32*BW-1:0],transpose_reg[23][32*BW-1:0],transpose_reg[22][32*BW-1:0],transpose_reg[21][32*BW-1:0],transpose_reg[20][32*BW-1:0],transpose_reg[19][32*BW-1:0],transpose_reg[18][32*BW-1:0],transpose_reg[17][32*BW-1:0],transpose_reg[16][31:0]};
//                 'd2: mm_k_din = {120'b0,transpose_reg[15][49*BW-1:32*BW],120'b0,transpose_reg[14][49*BW-1:32*BW],120'b0,transpose_reg[13][49*BW-1:32*BW],120'b0,transpose_reg[12][49*BW-1:32*BW],120'b0,transpose_reg[11][49*BW-1:32*BW],120'b0,transpose_reg[10][49*BW-1:32*BW],120'b0,transpose_reg[9][49*BW-1:32*BW],120'b0,transpose_reg[8][49*BW-1:32*BW],120'b0,transpose_reg[7][49*BW-1:32*BW],120'b0,transpose_reg[6][49*BW-1:32*BW],120'b0,transpose_reg[5][49*BW-1:32*BW],120'b0,transpose_reg[4][49*BW-1:32*BW],120'b0,transpose_reg[3][49*BW-1:32*BW],120'b0,transpose_reg[2][49*BW-1:32*BW],120'b0,transpose_reg[1][49*BW-1:32*BW],120'b0,transpose_reg[0][49*BW-1:32*BW]};
//                 'd3: mm_k_din = {120'b0,transpose_reg[31][49*BW-1:32*BW],120'b0,transpose_reg[30][49*BW-1:32*BW],120'b0,transpose_reg[29][49*BW-1:32*BW],120'b0,transpose_reg[28][49*BW-1:32*BW],120'b0,transpose_reg[27][49*BW-1:32*BW],120'b0,transpose_reg[26][49*BW-1:32*BW],120'b0,transpose_reg[25][49*BW-1:32*BW],120'b0,transpose_reg[24][49*BW-1:32*BW],120'b0,transpose_reg[23][49*BW-1:32*BW],120'b0,transpose_reg[22][49*BW-1:32*BW],120'b0,transpose_reg[21][49*BW-1:32*BW],120'b0,transpose_reg[20][49*BW-1:32*BW],120'b0,transpose_reg[19][49*BW-1:32*BW],120'b0,transpose_reg[18][49*BW-1:32*BW],120'b0,transpose_reg[17][49*BW-1:32*BW],120'b0,transpose_reg[16][49*BW-1:32*BW]};
//             endcase
//         end
//     end
// end

always @( *) begin
    if(kv_reshape_en)begin
        if(reshape_state_i==STATE_V_TO_MM_WEIGHT)begin
            case ({cnt_kv_reshape})
                'd0: begin mm_k_din = 'd0;mm_v_din = {transpose_reg[31][16*BW-1: 0*BW],transpose_reg[30][16*BW-1: 0*BW],transpose_reg[29][16*BW-1: 0*BW],transpose_reg[28][16*BW-1: 0*BW],transpose_reg[27][16*BW-1: 0*BW],transpose_reg[26][16*BW-1: 0*BW],transpose_reg[25][16*BW-1: 0*BW],transpose_reg[24][16*BW-1: 0*BW],transpose_reg[23][16*BW-1: 0*BW],transpose_reg[22][16*BW-1: 0*BW],transpose_reg[21][16*BW-1: 0*BW],transpose_reg[20][16*BW-1: 0*BW],transpose_reg[19][16*BW-1: 0*BW],transpose_reg[18][16*BW-1: 0*BW],transpose_reg[17][16*BW-1: 0*BW],transpose_reg[16][16*BW-1: 0*BW],transpose_reg[15][16*BW-1: 0*BW],transpose_reg[14][16*BW-1: 0*BW],transpose_reg[13][16*BW-1: 0*BW],transpose_reg[12][16*BW-1: 0*BW],transpose_reg[11][16*BW-1: 0*BW],transpose_reg[10][16*BW-1: 0*BW],transpose_reg[9][16*BW-1: 0*BW],transpose_reg[8][16*BW-1: 0*BW],transpose_reg[7][16*BW-1: 0*BW],transpose_reg[6][16*BW-1: 0*BW],transpose_reg[5][16*BW-1: 0*BW],transpose_reg[4][16*BW-1: 0*BW],transpose_reg[3][16*BW-1: 0*BW],transpose_reg[2][16*BW-1: 0*BW],transpose_reg[1][16*BW-1: 0*BW],transpose_reg[0][16*BW-1: 0*BW]}; end
                'd1: begin mm_k_din = 'd0;mm_v_din = {transpose_reg[31][32*BW-1:16*BW],transpose_reg[30][32*BW-1:16*BW],transpose_reg[29][32*BW-1:16*BW],transpose_reg[28][32*BW-1:16*BW],transpose_reg[27][32*BW-1:16*BW],transpose_reg[26][32*BW-1:16*BW],transpose_reg[25][32*BW-1:16*BW],transpose_reg[24][32*BW-1:16*BW],transpose_reg[23][32*BW-1:16*BW],transpose_reg[22][32*BW-1:16*BW],transpose_reg[21][32*BW-1:16*BW],transpose_reg[20][32*BW-1:16*BW],transpose_reg[19][32*BW-1:16*BW],transpose_reg[18][32*BW-1:16*BW],transpose_reg[17][32*BW-1:16*BW],transpose_reg[16][32*BW-1:16*BW],transpose_reg[15][32*BW-1:16*BW],transpose_reg[14][32*BW-1:16*BW],transpose_reg[13][32*BW-1:16*BW],transpose_reg[12][32*BW-1:16*BW],transpose_reg[11][32*BW-1:16*BW],transpose_reg[10][32*BW-1:16*BW],transpose_reg[9][32*BW-1:16*BW],transpose_reg[8][32*BW-1:16*BW],transpose_reg[7][32*BW-1:16*BW],transpose_reg[6][32*BW-1:16*BW],transpose_reg[5][32*BW-1:16*BW],transpose_reg[4][32*BW-1:16*BW],transpose_reg[3][32*BW-1:16*BW],transpose_reg[2][32*BW-1:16*BW],transpose_reg[1][32*BW-1:16*BW],transpose_reg[0][32*BW-1:16*BW]}; end
                'd2: begin mm_k_din = 'd0;mm_v_din = {transpose_reg[31][48*BW-1:32*BW],transpose_reg[30][48*BW-1:32*BW],transpose_reg[29][48*BW-1:32*BW],transpose_reg[28][48*BW-1:32*BW],transpose_reg[27][48*BW-1:32*BW],transpose_reg[26][48*BW-1:32*BW],transpose_reg[25][48*BW-1:32*BW],transpose_reg[24][48*BW-1:32*BW],transpose_reg[23][48*BW-1:32*BW],transpose_reg[22][48*BW-1:32*BW],transpose_reg[21][48*BW-1:32*BW],transpose_reg[20][48*BW-1:32*BW],transpose_reg[19][48*BW-1:32*BW],transpose_reg[18][48*BW-1:32*BW],transpose_reg[17][48*BW-1:32*BW],transpose_reg[16][48*BW-1:32*BW],transpose_reg[15][48*BW-1:32*BW],transpose_reg[14][48*BW-1:32*BW],transpose_reg[13][48*BW-1:32*BW],transpose_reg[12][48*BW-1:32*BW],transpose_reg[11][48*BW-1:32*BW],transpose_reg[10][48*BW-1:32*BW],transpose_reg[9][48*BW-1:32*BW],transpose_reg[8][48*BW-1:32*BW],transpose_reg[7][48*BW-1:32*BW],transpose_reg[6][48*BW-1:32*BW],transpose_reg[5][48*BW-1:32*BW],transpose_reg[4][48*BW-1:32*BW],transpose_reg[3][48*BW-1:32*BW],transpose_reg[2][48*BW-1:32*BW],transpose_reg[1][48*BW-1:32*BW],transpose_reg[0][48*BW-1:32*BW]}; end
                'd3: begin mm_k_din = 'd0;mm_v_din = {120'b0,transpose_reg[31][48*BW+:BW],120'b0,transpose_reg[30][48*BW+:BW],120'b0,transpose_reg[29][48*BW+:BW],120'b0,transpose_reg[28][48*BW+:BW],120'b0,transpose_reg[27][48*BW+:BW],120'b0,transpose_reg[26][48*BW+:BW],120'b0,transpose_reg[25][48*BW+:BW],120'b0,transpose_reg[24][48*BW+:BW],120'b0,transpose_reg[23][48*BW+:BW],120'b0,transpose_reg[22][48*BW+:BW],120'b0,transpose_reg[21][48*BW+:BW],120'b0,transpose_reg[20][48*BW+:BW],120'b0,transpose_reg[19][48*BW+:BW],120'b0,transpose_reg[18][48*BW+:BW],120'b0,transpose_reg[17][48*BW+:BW],120'b0,transpose_reg[16][48*BW+:BW],120'b0,transpose_reg[15][48*BW+:BW],120'b0,transpose_reg[14][48*BW+:BW],120'b0,transpose_reg[13][48*BW+:BW],120'b0,transpose_reg[12][48*BW+:BW],120'b0,transpose_reg[11][48*BW+:BW],120'b0,transpose_reg[10][48*BW+:BW],120'b0,transpose_reg[9][48*BW+:BW],120'b0,transpose_reg[8][48*BW+:BW],120'b0,transpose_reg[7][48*BW+:BW],120'b0,transpose_reg[6][48*BW+:BW],120'b0,transpose_reg[5][48*BW+:BW],120'b0,transpose_reg[4][48*BW+:BW],120'b0,transpose_reg[3][48*BW+:BW],120'b0,transpose_reg[2][48*BW+:BW],120'b0,transpose_reg[1][48*BW+:BW],120'b0,transpose_reg[0][48*BW+:BW]}; end
                default:begin mm_v_din = 'd0; mm_k_din = 'd0; end
            endcase
        end
        else if(reshape_state_i==STATE_K_TO_MM_WEIGHT)begin
            case ({cnt_kv_reshape})
                'd0: begin mm_v_din = 'd0;mm_k_din = {combine_reg[31][16*BW-1: 0*BW],combine_reg[30][16*BW-1: 0*BW],combine_reg[29][16*BW-1: 0*BW],combine_reg[28][16*BW-1: 0*BW],combine_reg[27][16*BW-1: 0*BW],combine_reg[26][16*BW-1: 0*BW],combine_reg[25][16*BW-1: 0*BW],combine_reg[24][16*BW-1: 0*BW],combine_reg[23][16*BW-1: 0*BW],combine_reg[22][16*BW-1: 0*BW],combine_reg[21][16*BW-1: 0*BW],combine_reg[20][16*BW-1: 0*BW],combine_reg[19][16*BW-1: 0*BW],combine_reg[18][16*BW-1: 0*BW],combine_reg[17][16*BW-1: 0*BW],combine_reg[16][16*BW-1: 0*BW],combine_reg[15][16*BW-1: 0*BW],combine_reg[14][16*BW-1: 0*BW],combine_reg[13][16*BW-1: 0*BW],combine_reg[12][16*BW-1: 0*BW],combine_reg[11][16*BW-1: 0*BW],combine_reg[10][16*BW-1: 0*BW],combine_reg[9][16*BW-1: 0*BW],combine_reg[8][16*BW-1: 0*BW],combine_reg[7][16*BW-1: 0*BW],combine_reg[6][16*BW-1: 0*BW],combine_reg[5][16*BW-1: 0*BW],combine_reg[4][16*BW-1: 0*BW],combine_reg[3][16*BW-1: 0*BW],combine_reg[2][16*BW-1: 0*BW],combine_reg[1][16*BW-1: 0*BW],combine_reg[0][16*BW-1: 0*BW]}; end
                'd1: begin mm_v_din = 'd0;mm_k_din = {combine_reg[31][32*BW-1:16*BW],combine_reg[30][32*BW-1:16*BW],combine_reg[29][32*BW-1:16*BW],combine_reg[28][32*BW-1:16*BW],combine_reg[27][32*BW-1:16*BW],combine_reg[26][32*BW-1:16*BW],combine_reg[25][32*BW-1:16*BW],combine_reg[24][32*BW-1:16*BW],combine_reg[23][32*BW-1:16*BW],combine_reg[22][32*BW-1:16*BW],combine_reg[21][32*BW-1:16*BW],combine_reg[20][32*BW-1:16*BW],combine_reg[19][32*BW-1:16*BW],combine_reg[18][32*BW-1:16*BW],combine_reg[17][32*BW-1:16*BW],combine_reg[16][32*BW-1:16*BW],combine_reg[15][32*BW-1:16*BW],combine_reg[14][32*BW-1:16*BW],combine_reg[13][32*BW-1:16*BW],combine_reg[12][32*BW-1:16*BW],combine_reg[11][32*BW-1:16*BW],combine_reg[10][32*BW-1:16*BW],combine_reg[9][32*BW-1:16*BW],combine_reg[8][32*BW-1:16*BW],combine_reg[7][32*BW-1:16*BW],combine_reg[6][32*BW-1:16*BW],combine_reg[5][32*BW-1:16*BW],combine_reg[4][32*BW-1:16*BW],combine_reg[3][32*BW-1:16*BW],combine_reg[2][32*BW-1:16*BW],combine_reg[1][32*BW-1:16*BW],combine_reg[0][32*BW-1:16*BW]}; end
                'd2: begin mm_v_din = 'd0;mm_k_din = {1920'b0,combine_reg[48][16*BW-1: 0*BW],combine_reg[47][16*BW-1: 0*BW],combine_reg[46][16*BW-1: 0*BW],combine_reg[45][16*BW-1: 0*BW],combine_reg[44][16*BW-1: 0*BW],combine_reg[43][16*BW-1: 0*BW],combine_reg[42][16*BW-1: 0*BW],combine_reg[41][16*BW-1: 0*BW],combine_reg[40][16*BW-1: 0*BW],combine_reg[39][16*BW-1: 0*BW],combine_reg[38][16*BW-1: 0*BW],combine_reg[37][16*BW-1: 0*BW],combine_reg[36][16*BW-1: 0*BW],combine_reg[35][16*BW-1: 0*BW],combine_reg[34][16*BW-1: 0*BW],combine_reg[33][16*BW-1: 0*BW],combine_reg[32][16*BW-1: 0*BW]}; end
                'd3: begin mm_v_din = 'd0;mm_k_din = {1920'b0,combine_reg[48][32*BW-1:16*BW],combine_reg[47][32*BW-1:16*BW],combine_reg[46][32*BW-1:16*BW],combine_reg[45][32*BW-1:16*BW],combine_reg[44][32*BW-1:16*BW],combine_reg[43][32*BW-1:16*BW],combine_reg[42][32*BW-1:16*BW],combine_reg[41][32*BW-1:16*BW],combine_reg[40][32*BW-1:16*BW],combine_reg[39][32*BW-1:16*BW],combine_reg[38][32*BW-1:16*BW],combine_reg[37][32*BW-1:16*BW],combine_reg[36][32*BW-1:16*BW],combine_reg[35][32*BW-1:16*BW],combine_reg[34][32*BW-1:16*BW],combine_reg[33][32*BW-1:16*BW],combine_reg[32][32*BW-1:16*BW]}; end
                default:begin mm_v_din = 'd0; mm_k_din = 'd0; end
            endcase
        end
        else begin
            mm_v_din = 'd0;
            mm_k_din = 'd0;
        end
    end
    else begin
        mm_v_din = 'd0;
        mm_k_din = 'd0;
    end
end

assign mm_v_wt_en_o = ((reshape_state_i==STATE_V_TO_MM_WEIGHT)&&mm_v_buffer_wt_allowed_i)? kv_reshape_en:1'b0;
assign mm_k_wt_en_o = ((reshape_state_i==STATE_K_TO_MM_WEIGHT)&&mm_k_buffer_wt_allowed_i)? kv_reshape_en:1'b0;
assign mm_v_din_o = mm_v_din;
assign mm_k_din_o = mm_k_din;
assign mm_v_wt_cmp_o = (reshape_state_i==STATE_V_TO_MM_WEIGHT)? kv_reshape_cmp:1'b0;
assign mm_k_wt_cmp_o = (reshape_state_i==STATE_K_TO_MM_WEIGHT)? kv_reshape_cmp:1'b0;

reg combine_reg_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        combine_reg_valid <= 1'b0;
    end
    else if(mm_result_valid_i&&(reshape_state_i==STATE_D_TO_MM_INPUT)&&(cnt_mm_result==6))begin
        combine_reg_valid <= 1'b1;
    end
    else begin
        combine_reg_valid <= 1'b0;
    end
end

// reg combine_reg_valid_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        combine_reg_valid_d1 <= 1'b0;
    end
    else begin
        combine_reg_valid_d1 <= combine_reg_valid;
    end
end

// reg [NUM_ICHL*BW-1:0]      mm_d_din[49-1:0];
// generate
//     for (i=0; i<49; i=i+1) begin
//         always @( *) begin
//             if(combine_reg_valid)begin
//                 mm_d_din[i] <= combine_reg[i][0+:NUM_ICHL*BW];
//             end
//             else if(combine_reg_valid_d1)begin
//                 mm_d_din[i] <= combine_reg[i][(NUM_ICHL*BW)+:NUM_ICHL*BW];
//             end
//             else begin
//                 mm_d_din[i] <= 'd0;
//             end
//         end
//     end
// endgenerate

// generate
//     for (i=0; i<49; i=i+1) begin
//         assign mm_d_din_o[i*NUM_ICHL*BW +: NUM_ICHL*BW] = mm_d_din[i];
//     end
// endgenerate

// assign mm_d_wt_en_o = (reshape_state_i==STATE_D_TO_MM_INPUT)? (combine_reg_valid|combine_reg_valid_d1):'d0;

//QDHEMO reshape 直接将7*32拆成两个7*16
reg mm_result_valid_d1;
wire mm_result_separate_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_result_valid_d1 <= 1'b0;
    end
    else begin
        mm_result_valid_d1 <= mm_result_valid_i;
    end
end
assign mm_result_separate_valid = (mm_result_valid_i||mm_result_valid_d1)? 1'b1:1'b0;

reg [NUM_PATCH*NUM_OCHL*BW-1:0]      mm_result_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_result_d1 <= 'd0;
    end
    else begin
        mm_result_d1 <= mm_result_i;
    end
end

reg [NUM_PATCH*NUM_ICHL*BW-1:0]      mm_result_separate;// 7x32 -> 7x16
generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        always @( *) begin
            if(mm_result_valid_i)begin
                mm_result_separate[i*NUM_ICHL*BW+:NUM_ICHL*BW] = mm_result_i[i*NUM_OCHL*BW+:NUM_ICHL*BW];
            end
            else if(mm_result_valid_d1)begin
                mm_result_separate[i*NUM_ICHL*BW+:NUM_ICHL*BW] = mm_result_d1[(i*NUM_OCHL+NUM_ICHL)*BW+:NUM_ICHL*BW];
            end
            else begin
                mm_result_separate[i*NUM_ICHL*BW+:NUM_ICHL*BW] = 'd0;
            end
        end       
    end
endgenerate

assign mm_result_separate_o = mm_result_separate;

assign mm_q_wt_en_o = ((reshape_state_i==STATE_Q_TO_MM_INPUT)&&mm_q_buffer_wt_allowed_i)? mm_result_separate_valid:'d0;
// assign mm_q_din_o = (reshape_state_i==STATE_Q_TO_MM_INPUT)? mm_result_separate:'d0;
assign mm_q_wt_cmp_o = (reshape_state_i==STATE_Q_TO_MM_INPUT)? mm_result_reshape_cmp:'d0;

assign mm_d_wt_en_o = (reshape_state_i==STATE_D_TO_MM_INPUT)? mm_result_separate_valid:'d0;
// assign mm_d_din_o = (reshape_state_i==STATE_D_TO_MM_INPUT)? mm_result_separate:'d0;
// assign mm_d_wt_cmp_o = (reshape_state_i==STATE_D_TO_MM_INPUT)? mm_result_reshape_cmp:'d0;

assign gelu_in_valid_o = ((reshape_state_i==STATE_H_TO_GELU))? mm_result_separate_valid:'d0;
// assign gelu_in_din_o = (reshape_state_i==STATE_H_TO_GELU)? mm_result_separate:'d0;
assign gelu_in_cmp_o = (reshape_state_i==STATE_H_TO_GELU)? mm_result_reshape_cmp:'d0;

assign res_em_valid_pre_o = ((reshape_state_i==STATE_E_TO_RESIDUAL)||(reshape_state_i==STATE_M_TO_RESIDUAL))? (mm_result_valid_pre_i|mm_result_valid_i):'d0;
// assign res_em_valid_o = ((reshape_state_i==STATE_EM_TO_RESIDUAL))? mm_result_separate_valid:'d0;
// assign res_em_din_o = ((reshape_state_i==STATE_E_TO_RESIDUAL)||(reshape_state_i==STATE_M_TO_RESIDUAL))? mm_result_separate:'d0;
assign res_em_wt_cmp_o = ((reshape_state_i==STATE_E_TO_RESIDUAL)||(reshape_state_i==STATE_M_TO_RESIDUAL))? mm_result_reshape_cmp:'d0;

assign ilb_in_wt_en_o = ((reshape_state_i==STATE_O_TO_ILB)&&ilb_wt_allowed_i)? mm_result_separate_valid:'d0;
// assign ilb_in_din_o = (reshape_state_i==STATE_O_TO_ILB)? mm_result_separate:'d0;
assign ilb_in_wt_cmp_o = (reshape_state_i==STATE_O_TO_ILB)? mm_result_reshape_cmp:'d0;



// assign a_dout_valid = (reshape_state_i==STATE_M_TO_RESIDUAL)? mm_result_separate_valid:'d0;
// assign a_dout = mm_result_separate_o;
endmodule //mm_out_reshape