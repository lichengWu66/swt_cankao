`timescale 1ns / 1ps

// `default_nettype none

module top_block #(
    parameter INPUT_RAM_DEPTH    = 'd1344, //max input buffer depth
    parameter WEIGHT_RAM_DEPTH   = 'd3456, //max weight buffer depth
    parameter BIAS_RAM_DEPTH     = 'd72,   //max bias buffer depth
    parameter NUM_PATCH          = 'd7,    // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter NUM_PATCH_GROUP    = 'd7,   // 49/7      max_patch/tile_patch
    parameter NUM_ICHL_GROUP     = 'd96, // 3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP     = 'd48,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_HEAD           = 'd24,  // max head num
    parameter BW                 = 'd8,    //input and output bitwidth
    parameter SM_LENGTH          = 'd49
)(
    input wire                                   clk,
    input wire                                   rstn,

    // input wire                                   compute_start_i,
    // input wire                                   ilb_rd_allowed_i,
    
    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]       block_din_i,
    input wire                                   block_din_valid_i,

    input wire [512-1:0]                         ddr_weight_din_i,
    input wire                                   ddr_weight_din_valid_i,
    input wire [512-1:0]                         ddr_bias_din_i,
    input wire                                   ddr_bias_din_valid_i,
    input wire [392-1:0]                         ddr_re_bias_din_i,
    input wire                                   ddr_re_bias_din_valid_i,
    
    input wire [2:0]                             network_stage_state_i,
    input wire [2:0]                             network_block_state_i,
 
    output wire [2:0]                            stage_state_o,
    output wire [2:0]                            block_state_o,

    output wire                                  one_window_compute_cmp_o,
    
    output wire                                  input_buffer_full_o,
    output wire                                  input_buffer_full_pre_o,
    output wire                                  o_buffer_full_o,
    output wire                                  weight_qkv_full_o, //乒乓buffer的full信号
    output wire                                  weight_e_full_o,
    output wire                                  weight_h_full_o,
    output wire                                  weight_m_full_o,
    output wire                                  weight_o_full_o,
    output wire                                  bias_qkv_full_o,
    output wire                                  bias_e_full_o,
    output wire                                  bias_h_full_o,
    output wire                                  bias_m_full_o,
    output wire                                  bias_o_full_o,
    output wire                                  relative_bias_full_o,

    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]      block_dout_o,
    output wire                                  block_dout_valid_o,

    output wire                                  qkv_compute_cmp_o,
    output wire                                  weight_o_buffer_full_o, 
    output wire                                  bias_o_buffer_full_o
    // output wire                                  block_compute_cmp_o,
    //for test
    // output wire                                  x_dout_valid,
    // output wire [7*32*BW-1:0]      x_dout,     
    // output wire                                  y_dout_valid,
    // output wire [7*16*BW-1:0]                    y_dout,     
    // output wire                                  block_out_test_valid                              
);

wire        m_compute_cmp;
wire        o_compute_cmp;   
wire [2:0]  stage_state;
wire [2:0]  block_state;  
wire [1:0]  mm_compute_state;       
wire [$clog2(NUM_PATCH_GROUP)-1:0]     num_patch_group_top;
wire [$clog2(NUM_ICHL_GROUP)-1:0]      num_ichl_group_top;
wire [$clog2(NUM_OCHL_GROUP)-1:0]      num_ochl_group_top; 
wire [$clog2(NUM_HEAD)-1:0]            num_head_top;
wire [1:0]                             sm_in_point_pos;
wire [2:0]                             gelu_in_point_pos;
wire [2:0]                             gelu_out_point_pos;
wire [2:0]                             attn_point_offset;
wire [2:0]                             attn_trunc_point_pos;
wire                                   block_compute_cmp;
reg                                    merge_compute_cmp;

// assign block_compute_cmp_o = block_compute_cmp;
assign stage_state_o = stage_state;
assign block_state_o = block_state;

acc_state_ctrl #(
    .NUM_PATCH_GROUP ( NUM_PATCH_GROUP   ),
    .NUM_ICHL_GROUP  ( NUM_ICHL_GROUP    ),
    .NUM_OCHL_GROUP  ( NUM_OCHL_GROUP    ),
    .NUM_HEAD        ( NUM_HEAD          ),
    .NUM_PATCH       ( NUM_PATCH         ),
    .NUM_ICHL        ( NUM_ICHL          ),
    .NUM_OCHL        ( NUM_OCHL          ),
    .BW              ( BW                ))
 u_acc_state_ctrl (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),

    // .compute_start_i         ( compute_start_i          ),
    .m_compute_cmp_i         ( m_compute_cmp            ),
    .o_compute_cmp_i         ( o_compute_cmp            ),

    .stage_state_o           ( stage_state              ),
    .block_state_o           ( block_state              ),
    .block_compute_cmp_o     ( block_compute_cmp        ),
    // .merge_compute_cmp_o     ( merge_compute_cmp        ),
    .mm_compute_state_o      ( mm_compute_state         ),
    .num_patch_group_o       ( num_patch_group_top      ),
    .num_ichl_group_o        ( num_ichl_group_top       ),
    .num_ochl_group_o        ( num_ochl_group_top       ),
    .num_head_o              ( num_head_top             ),

    .sm_in_point_pos_o       ( sm_in_point_pos          ),
    .gelu_in_point_pos_o     ( gelu_in_point_pos        ),
    .gelu_out_point_pos_o    ( gelu_out_point_pos       ),
    .attn_point_offset_o     ( attn_point_offset        ),
    .attn_trunc_point_pos_o  ( attn_trunc_point_pos     )

    // .out_test_valid          ( out_test_valid           )
);

assign block_out_test_valid = ((stage_state=='d0))? block_dout_valid_o:1'b0;

always @( *) begin
    case (mm_compute_state)
        'd1: begin merge_compute_cmp = 1'b0; end
        'd2: begin merge_compute_cmp = block_compute_cmp; end  
        default: begin merge_compute_cmp = 1'b0; end
    endcase
end


wire s_buffer_rd_allowed;
wire accu_cmp_pre_o;
wire accu_cmp_o;
wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichal_group;
wire [$clog2(NUM_OCHL_GROUP)-1:0]     num_ochal_group;
wire [2:0]                            input_rd_select;
wire [2:0]                            weight_rd_select;
wire [2:0]                            bias_rd_select;
wire                                  input_buffer_clear;
wire                                  weight_buffer_clear;
wire                                  bias_buffer_clear;
wire                                  input_buffer_pop_valid;
wire                                  weight_buffer_pop_valid;
wire                                  bias_buffer_pop_valid;
wire                                  bias_or_not;
wire [3:0]                            reshape_state;
wire [3:0]                            mm_result_trunc_point_pos;
wire [2:0]                            mm_bias_point_offset;
wire                                  reshape_state_fifo_pop;
wire                                  reshape_state_fifo_empty;
// wire                                  num_ichal_group_to_ru;
wire [$clog2(NUM_OCHL_GROUP)-1:0]     num_ochal_group_to_ru;
wire                                  weight_buffer_rd_cmp;
wire                                  bias_buffer_rd_cmp;
wire                                  d_one_head_compute_cmp;
wire                                  kv_reshape_cmp;
// wire                                  qkv_compute_cmp;                              

wire compute_allowed;
wire merge_compute_allowed;
wire [4-1:0] mm_state;
wire res_buffer_wt_block_allowed;

mm_unit_state_ctrl #(
    .NUM_PATCH              ( NUM_PATCH       ),
    .NUM_ICHL               ( NUM_ICHL        ),
    .NUM_OCHL               ( NUM_OCHL        ),
    .NUM_PATCH_GROUP        ( NUM_PATCH_GROUP ),
    .NUM_ICHL_GROUP         ( NUM_ICHL_GROUP  ),
    .NUM_OCHL_GROUP         ( NUM_OCHL_GROUP  ),
    .NUM_HEAD               ( NUM_HEAD        ),
    .BW                     ( BW              ))
 u_mm_unit_state_ctrl (
    .clk                     ( clk                     ),
    .rstn                    ( rstn                    ),

    .stage_state_i           ( stage_state[1:0]        ),
    .block_state_i           ( block_state             ),

    .block_compute_allowed_i ( compute_allowed         ),  
    .merge_compute_allowed_i ( merge_compute_allowed   ),
    .mm_compute_state_i      ( mm_compute_state        ), 
    .s_buffer_allowed_i      ( s_buffer_rd_allowed     ),
    .accu_cmp_pre_i          ( accu_cmp_pre_o          ),
    .accu_cmp_i              ( accu_cmp_o              ),
    .num_patch_group_i       ( num_patch_group_top     ),
    .num_ichl_group_i        ( num_ichl_group_top      ),
    .num_ochl_group_i        ( num_ochl_group_top      ),
    .num_head_i              ( num_head_top            ),
    .v_reshape_cmp_i         ( kv_reshape_cmp          ),
    .reshape_state_fifo_pop_i( reshape_state_fifo_pop  ),
    
    .mm_state_o              ( mm_state                ),
    .num_ichal_group_o       ( num_ichal_group         ),
    .num_ochal_group_o       ( num_ochal_group         ),
    .input_rd_select_o       ( input_rd_select         ),
    .weight_rd_select_o      ( weight_rd_select        ),
    .bias_rd_select_o        ( bias_rd_select          ),
    .input_buffer_clear_o    ( input_buffer_clear      ),
    .weight_buffer_clear_o   ( weight_buffer_clear     ),
    .bias_buffer_clear_o     ( bias_buffer_clear       ),
    .input_buffer_pop_valid_o( input_buffer_pop_valid  ),
    .weight_buffer_pop_valid_o( weight_buffer_pop_valid),
    .bias_buffer_pop_valid_o ( bias_buffer_pop_valid   ),
    .bias_or_not_o           ( bias_or_not             ),
    .qkv_compute_cmp_o       ( qkv_compute_cmp_o         ),
    .weight_buffer_rd_cmp_o  ( weight_buffer_rd_cmp    ),
    .bias_buffer_rd_cmp_o    ( bias_buffer_rd_cmp      ),

    .mm_result_trunc_point_pos_o(mm_result_trunc_point_pos),
    .mm_bias_point_offset_o  ( mm_bias_point_offset   ),   

    .reshape_state_fifo_empty_o ( reshape_state_fifo_empty),
    .reshape_state_o         ( reshape_state           ),
    // .num_ichal_group_to_ru_o ( num_ichal_group_to_ru   ),
    .num_ochal_group_to_ru_o ( num_ochal_group_to_ru   ),
    .d_one_head_compute_cmp_o( d_one_head_compute_cmp  ),
    .m_compute_cmp_o         ( m_compute_cmp           ),
    .o_compute_cmp_o         ( o_compute_cmp           ),
    .res_buffer_wt_block_allowed_o ( res_buffer_wt_block_allowed)
);

assign one_window_compute_cmp_o =  m_compute_cmp;

// wire [NUM_PATCH*NUM_ICHL*BW-1:0]    q_wt_din;
// wire [49*NUM_ICHL*BW-1:0]           d_wt_din;
wire [NUM_PATCH*NUM_ICHL*BW-1:0]    sm_reshape_dout;
wire [NUM_PATCH*NUM_ICHL*BW-1:0]    gelu_dout;
wire q_wt_en;
wire sm_reshape_dout_valid;
wire d_wt_en;
wire e_wt_en;
wire [NUM_PATCH*NUM_ICHL*BW-1:0]    e_wt_din;
wire gelu_dout_valid;
wire rd_buffer_en_o;
wire rd_buffer_cmp_o;
wire [$clog2(INPUT_RAM_DEPTH)-1:0]   input_rd_addr_o;
wire [NUM_PATCH*NUM_ICHL*BW-1:0]     input_to_mm_core;
wire input_rd_allowed;
// wire input_buffer_full;
// wire input_buffer_full_pre;
wire q_buffer_full_o;
wire s_buffer_full_o;
wire d_buffer_full_o;
wire l_buffer_full_o;
wire e_buffer_full_o;

wire ilb_in_wt_en; 
// wire [NUM_PATCH*NUM_ICHL*BW-1:0]      ilb_in_din;   
wire ilb_in_wt_cmp;
wire [NUM_PATCH*NUM_ICHL*BW-1:0]      mm_result_separate;

// assign x_dout_valid = e_wt_en;
// assign x_dout = e_wt_din;

input_buffer_cluster #(
    .NUM_PATCH_GROUP (NUM_PATCH_GROUP),
    .NUM_ICHL_GROUP  (NUM_ICHL_GROUP),
    .NUM_PATCH       ( NUM_PATCH        ),
    .NUM_ICHL        ( NUM_ICHL         ),
    .NUM_OCHL        ( NUM_OCHL         ),
    .INPUT_RAM_DEPTH ( 'd336  ),
    .INPUT_RAM_WIDTH ( 'd896  ),
    .Q_RAM_DEPTH     ( 'd14   ),
    .S_RAM_DEPTH     ( 'd28   ),
    .D_RAM_DEPTH     ( 'd48   ),
    .L_RAM_DEPTH     ( 'd1344 ),
    .O_RAM_DEPTH     ( 'd672  ),
    .BW              (  BW    ))
 u_input_buffer_cluster (
    .clk                       ( clk                     ),
    .rstn                      ( rstn                    ),
    .num_patch_group_i         ( num_patch_group_top     ),
    .num_ichl_group_i          ( num_ichl_group_top      ),
    .mm_compute_state_i        ( mm_compute_state        ),
    .input_wt_en_i             ( block_din_valid_i       ),
    .input_wt_din_i            ( block_din_i             ),
    .q_wt_en_i                 ( q_wt_en                 ),
    .q_wt_din_i                ( mm_result_separate      ),
    .s_wt_en_i                 ( sm_reshape_dout_valid   ),
    .s_wt_din_i                ( sm_reshape_dout         ),
    .num_head_i                ( num_head_top            ),
    .d_wt_en_i                 ( d_wt_en                 ),
    .d_wt_din_i                ( mm_result_separate      ),
    .l_wt_en_i                 ( gelu_dout_valid         ),
    .l_wt_din_i                ( gelu_dout               ),
    .e_wt_en_i                 ( e_wt_en                 ),
    .e_wt_din_i                ( e_wt_din                ),
    .merged_result_valid_i     ( ilb_in_wt_en            ),
    .merged_result_i           ( mm_result_separate      ),
    // .merged_result_cmp_i       ( ilb_in_wt_cmp           ),
    .mm_core_rd_en_i           ( rd_buffer_en_o          ),
    .mm_core_rd_addr_i         ( input_rd_addr_o         ),
    .mm_core_rd_cmp_i          ( rd_buffer_cmp_o         ),
    .mm_core_buffer_clear_i    ( input_buffer_clear      ),
    .input_buffer_pop_valid_i  ( input_buffer_pop_valid  ),
    .mm_core_rd_select_i       ( input_rd_select         ),
    .d_one_head_compute_cmp_i  ( d_one_head_compute_cmp  ),

    .compute_allowed_o         ( compute_allowed         ),
    .merge_compute_allowed_o   ( merge_compute_allowed   ),
    .dout_to_mm_core_o         ( input_to_mm_core        ),
    .mm_core_rd_allowed_o      ( input_rd_allowed        ),
    .input_buffer_full_o       ( input_buffer_full_o     ),
    .input_buffer_full_pre_o   ( input_buffer_full_pre_o ),
    .q_buffer_full_o           ( q_buffer_full_o         ),
    .s_buffer_full_o           ( s_buffer_full_o         ),
    .d_buffer_full_o           ( d_buffer_full_o         ),
    .l_buffer_full_o           ( l_buffer_full_o         ),
    .e_buffer_full_o           ( e_buffer_full_o         ),
    .o_buffer_full_o           ( o_buffer_full_o         ),
    .s_buffer_rd_allowed_o     ( s_buffer_rd_allowed     )
);

wire [NUM_ICHL*NUM_OCHL*BW-1:0]    k_wt_din;
wire [NUM_ICHL*NUM_OCHL*BW-1:0]    v_wt_din;
wire k_wt_en;
wire v_wt_en;
wire [$clog2(WEIGHT_RAM_DEPTH)-1:0]   weight_rd_addr_o;

wire [NUM_ICHL*NUM_OCHL*BW-1:0]    weight_to_mm_core;
wire weight_rd_allowed;
// wire weight_buffer_full;
wire weight_buffer_full_pre;
wire k_buffer_full_o;
wire v_buffer_full_o;

weight_buffer_cluster #(
    .WEIGHT_QKV_RAM_DEPTH ( 'd3456 ),
    .WEIGHT_E_RAM_DEPTH   ( 'd1152 ),
    .WEIGHT_H_RAM_DEPTH   ( 'd2304 ),
    .WEIGHT_M_RAM_DEPTH   ( 'd2304 ),
    .WEIGHT_O_RAM_DEPTH   ( 'd2304 ),
    .WEIGHT_RAM_WIDTH     ( 'd4096 ),
    .KV_RAM_DEPTH         ( 'd4    ),
    .BW                   ( 'd8    ),
    .NUM_ICHL_GROUP       ( NUM_ICHL_GROUP),
    .NUM_HEAD             ( NUM_HEAD      ))
 u_weight_buffer_cluster (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .num_ichl_group_i        ( num_ichl_group_top       ),
    .num_head_i              ( num_head_top             ),
    .stage_state_i           ( stage_state              ),

    .ddr_weight_din_i        ( ddr_weight_din_i         ),
    .ddr_weight_din_valid_i  ( ddr_weight_din_valid_i   ),
    .block_compute_cmp_i     ( block_compute_cmp        ),
    .k_wt_en_i               ( k_wt_en                  ),
    .k_wt_din_i              ( k_wt_din                 ),
    .v_wt_en_i               ( v_wt_en                  ),
    .v_wt_din_i              ( v_wt_din                 ),
    .mm_core_rd_en_i         ( rd_buffer_en_o           ),
    .mm_core_rd_addr_i       ( weight_rd_addr_o         ),
    .mm_core_rd_cmp_i        ( rd_buffer_cmp_o          ),
    .mm_core_buffer_clear_i  ( weight_buffer_clear      ),
    .weight_buffer_pop_valid_i  ( weight_buffer_pop_valid  ),
    .mm_core_rd_select_i     ( weight_rd_select         ),
    .weight_buffer_rd_cmp_i  ( weight_buffer_rd_cmp     ),

    .weight_qkv_rd_cmp_i     ( block_compute_cmp        ),
    .weight_e_rd_cmp_i       ( block_compute_cmp        ),
    .weight_h_rd_cmp_i       ( block_compute_cmp        ),
    .weight_m_rd_cmp_i       ( block_compute_cmp        ),
    .weight_o_rd_cmp_i       ( merge_compute_cmp        ),

    .dout_to_mm_core_o       ( weight_to_mm_core        ),
    .mm_core_rd_allowed_o    ( weight_rd_allowed        ),
    .weight_qkv_full_o       ( weight_qkv_full_o        ),
    .weight_e_full_o         ( weight_e_full_o          ),
    .weight_h_full_o         ( weight_h_full_o          ),
    .weight_m_full_o         ( weight_m_full_o          ),
    .weight_o_full_o         ( weight_o_full_o          ),
    .k_buffer_full_o         ( k_buffer_full_o          ),
    .v_buffer_full_o         ( v_buffer_full_o          ),
    .weight_o_buffer_full_o  ( weight_o_buffer_full_o   )
);

wire rd_bias_en_o;
wire [$clog2(BIAS_RAM_DEPTH)-1:0]  bias_rd_addr_o;
wire rd_bias_cmp_o;

wire [NUM_OCHL*BW-1:0]             bias_to_mm_core;
wire bias_rd_allowed;

reg [3:0]       block_compute_cmp_delay;
reg [3:0]       merge_compute_cmp_delay;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        block_compute_cmp_delay <= 'd0;
        merge_compute_cmp_delay <= 'd0;
    end
    else begin
        block_compute_cmp_delay <= {block_compute_cmp_delay[2:0], block_compute_cmp};
        merge_compute_cmp_delay <= {merge_compute_cmp_delay[2:0], merge_compute_cmp};
    end
end

bias_buffer_cluster #(
    .BIAS_QKV_RAM_DEPTH ( 'd72  ),
    .BIAS_E_RAM_DEPTH   ( 'd24  ),
    .BIAS_H_RAM_DEPTH   ( 'd48  ),
    .BIAS_M_RAM_DEPTH   ( 'd24  ),
    .BIAS_O_RAM_DEPTH   ( 'd24  ),
    .BIAS_RAM_WIDTH     ( 'd256 ),
    .BW                 ( BW    ),
    .NUM_HEAD           ( NUM_HEAD ))
 u_bias_buffer_cluster (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .num_head_i              ( num_head_top             ),
    .stage_state_i           ( stage_state              ),

    .ddr_bias_din_i          ( ddr_bias_din_i           ),
    .ddr_bias_din_valid_i    ( ddr_bias_din_valid_i     ),
    .block_compute_cmp_i     ( block_compute_cmp_delay[3] ),
    .mm_core_rd_en_i         ( rd_bias_en_o             ),
    .mm_core_rd_addr_i       ( bias_rd_addr_o           ),
    .mm_core_rd_cmp_i        ( rd_bias_cmp_o            ),
    .mm_core_buffer_clear_i  ( bias_buffer_clear        ),
    .bias_buffer_pop_valid_i ( bias_buffer_pop_valid  ),
    .mm_core_rd_select_i     ( bias_rd_select           ),
    .bias_buffer_rd_cmp_i    ( bias_buffer_rd_cmp      ),

    .bias_qkv_rd_cmp_i       ( block_compute_cmp_delay[3] ),
    .bias_e_rd_cmp_i         ( block_compute_cmp_delay[3] ),
    .bias_h_rd_cmp_i         ( block_compute_cmp_delay[3] ),
    .bias_m_rd_cmp_i         ( block_compute_cmp_delay[3] ),
    .bias_o_rd_cmp_i         ( merge_compute_cmp_delay[3] ),

    .dout_to_mm_core_o       ( bias_to_mm_core          ),
    .mm_core_rd_allowed_o    ( bias_rd_allowed          ),
    .bias_qkv_full_o         ( bias_qkv_full_o          ),
    .bias_e_full_o           ( bias_e_full_o            ),
    .bias_h_full_o           ( bias_h_full_o            ),
    .bias_m_full_o           ( bias_m_full_o            ),
    .bias_o_full_o           ( bias_o_full_o            ),
    .bias_o_buffer_full_o    ( bias_o_buffer_full_o   )
);


wire [2:0]                                 input_rd_select_o;
wire [1:0]                                 weight_rd_select_o;

wire [NUM_OCHL*NUM_PATCH*BW-1:0]           mm_result;
wire mm_result_valid_pre;
wire mm_result_valid;

mm_unit #(
    .NUM_ICHL_GROUP   ( NUM_ICHL_GROUP  ),
    .NUM_OCHL_GROUP   ( NUM_OCHL_GROUP   ),
    .INPUT_RAM_DEPTH  ( 'd1344 ),
    .WEIGHT_RAM_DEPTH ( 'd3456 ),
    .BIAS_RAM_DEPTH   ( 'd72   ),
    .NUM_PATCH        ( NUM_PATCH ),
    .NUM_ICHL         ( NUM_ICHL  ),
    .NUM_OCHL         ( NUM_OCHL  ),
    .BW               ( BW        ))
 u_mm_unit (
    .clk                         ( clk                        ),
    .rstn                        ( rstn                       ),
    .num_ichl_group_i            ( num_ichal_group            ),
    .num_ochl_group_i            ( num_ochal_group            ),
    .input_rd_allowed_i          ( input_rd_allowed           ),
    .weight_rd_allowed_i         ( weight_rd_allowed          ),
    .bias_rd_allowed_i           ( bias_rd_allowed            ),
    .mm_core_input_i             ( input_to_mm_core           ),
    .mm_core_weight_i            ( weight_to_mm_core          ),
    .bias_or_not_i               ( bias_or_not                ),
    .bias_i                      ( bias_to_mm_core            ),
    .bias_point_offset_i         ( mm_bias_point_offset       ),
    .accu_result_trunc_select_i  ( mm_result_trunc_point_pos  ),  

    .rd_buffer_en_o              ( rd_buffer_en_o             ),
    .rd_bias_en_o                ( rd_bias_en_o               ),
    .input_rd_addr_o             ( input_rd_addr_o            ),
    .weight_rd_addr_o            ( weight_rd_addr_o           ),
    .bias_rd_addr_o              ( bias_rd_addr_o             ),

    .rd_buffer_cmp_o             ( rd_buffer_cmp_o            ),
    .rd_bias_cmp_o               ( rd_bias_cmp_o              ),
    .accu_cmp_pre_o              ( accu_cmp_pre_o             ),
    .accu_cmp_o                  ( accu_cmp_o                 ),
    .mm_result_o                 ( mm_result                  ),
    .mm_result_valid_pre_o       ( mm_result_valid_pre        ),
    .mm_result_valid_o           ( mm_result_valid            )
);

// assign x_dout_valid = (reshape_state=='d8)? mm_result_valid:1'b0;
// assign x_dout = mm_result;

// reg e_valid;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         e_valid <= 1'b0;
//     end
//     else if((mm_state=='d6))begin
//         e_valid <= 1'b1;
//     end
//     else begin
//         e_valid <= 1'b0;
//     end
// end
// assign x_dout_valid = e_valid;
// assign x_dout = input_to_mm_core;

wire sm_in_fifo_wt_allowed_o;
wire ilb_buffer_full_o;
wire q_wt_cmp;
wire k_wt_cmp;
wire v_wt_cmp;
wire sm_in_valid;
wire sm_in_reshape_cmp;
wire [NUM_PATCH*49*BW-1:0]           sm_in_din;
wire gelu_in_valid;
// wire [NUM_PATCH*NUM_ICHL*BW-1:0]      gelu_in_din;  
wire gelu_in_cmp;  
wire res_em_valid_pre; 
// wire [NUM_PATCH*NUM_ICHL*BW-1:0]      res_em_din;   
wire res_em_wt_cmp;
// wire ilb_in_wt_en; 
// wire [NUM_PATCH*NUM_ICHL*BW-1:0]      ilb_in_din;   
// wire ilb_in_wt_cmp;
wire relative_bias_empty_o;


mm_out_reshape #(
    // .INPUT_BUFFER_DEPTH   ( 'd1344 ),
    .NUM_PATCH_GROUP      ( NUM_PATCH_GROUP ),
    .NUM_ICHL_GROUP       ( NUM_ICHL_GROUP  ),
    .NUM_OCHL_GROUP       ( NUM_OCHL_GROUP  ),
    .NUM_PATCH            ( NUM_PATCH       ),
    .NUM_ICHL             ( NUM_ICHL        ),
    .NUM_OCHL             ( NUM_OCHL        ),
    .BW                   ( 'd8    ),
    .BW_SM                ( 'd8    ),
    .BW_GELU              ( 'd8    ),
    .BW_LN                ( 'd8    ),
    .GELU_IN_LENGTH       ( 'd8    ),
    .SM_IN_LENGTH         ( 'd49   ))
 u_mm_out_reshape (
    .clk                        ( clk                         ),
    .rstn                       ( rstn                        ),
    .stage_state_i              ( stage_state              ),
    .reshape_state_i            ( reshape_state               ),
    .num_patch_group_i          ( 'd7                         ),
    .num_ochl_group_i           ( num_ochal_group_to_ru       ),
    .num_head_i                 ( num_head_top                ),
    .mm_result_i                ( mm_result                   ),
    .mm_result_valid_i          ( mm_result_valid             ),
    .mm_result_valid_pre_i      ( mm_result_valid_pre         ),
    .mm_q_buffer_wt_allowed_i   ( ~q_buffer_full_o            ),
    .mm_k_buffer_wt_allowed_i   ( ~k_buffer_full_o            ),
    .mm_v_buffer_wt_allowed_i   ( ~v_buffer_full_o            ),
    // .mm_d_buffer_wt_allowed_i   ( ~d_buffer_full_o            ),
    .sm_in_buffer_wt_allowed_i  ( sm_in_fifo_wt_allowed_o     ),
    .ilb_wt_allowed_i           ( ~input_buffer_full_o        ),
    .reshape_state_fifo_empty_i ( reshape_state_fifo_empty    ),

    .attn_point_offset_i        ( attn_point_offset           ),
    .attn_trunc_point_pos_i     ( attn_trunc_point_pos        ),
    .ddr_re_bias_din_i          ( ddr_re_bias_din_i           ),
    .ddr_re_bias_din_valid_i    ( ddr_re_bias_din_valid_i     ),
    .relative_bias_rd_cmp_i     ( block_compute_cmp           ),
    
    .reshape_state_fifo_pop_o   ( reshape_state_fifo_pop      ),

    .mm_result_separate_o       ( mm_result_separate          ),
    .mm_q_wt_en_o               ( q_wt_en                     ),
    // .mm_q_din_o                 ( q_wt_din                    ),
    .mm_q_wt_cmp_o              ( q_wt_cmp                    ),
    .mm_k_wt_en_o               ( k_wt_en                     ),
    .mm_k_din_o                 ( k_wt_din                    ),
    .mm_k_wt_cmp_o              ( k_wt_cmp                    ),
    .mm_v_wt_en_o               ( v_wt_en                     ),
    .mm_v_din_o                 ( v_wt_din                    ),
    .mm_v_wt_cmp_o              ( v_wt_cmp                    ),
    .sm_in_valid_o              ( sm_in_valid                 ),
    .sm_in_din_o                ( sm_in_din                   ),
    .sm_in_reshape_cmp_o        ( sm_in_reshape_cmp           ),
    .mm_d_wt_en_o               ( d_wt_en                     ),
    // .mm_d_din_o                 ( d_wt_din                    ),
    .gelu_in_valid_o            ( gelu_in_valid               ),
    // .gelu_in_din_o              ( gelu_in_din                 ),
    .gelu_in_cmp_o              ( gelu_in_cmp                 ),
    .res_em_valid_pre_o         ( res_em_valid_pre            ),
    // .res_em_din_o               ( res_em_din                  ),
    .res_em_wt_cmp_o            ( res_em_wt_cmp               ),
    .ilb_in_wt_en_o             ( ilb_in_wt_en                ),
    // .ilb_in_din_o               ( ilb_in_din                  ),
    .ilb_in_wt_cmp_o            ( ilb_in_wt_cmp               ),
    .kv_reshape_cmp_o           ( kv_reshape_cmp              ),

    .relative_bias_empty_o      ( relative_bias_empty_o       ),
    .relative_bias_full_o       ( relative_bias_full_o        )
    // .a_dout_valid               ( x_dout_valid ),
    // .a_dout                     ( x_dout       )
);

softmax_unit #(
    .FIFO_DEPTH ( 'd7         ),
    .NUM_PATCH  ( NUM_PATCH   ),
    .NUM_ICHL   ( NUM_ICHL    ),
    .NUM_OCHL   ( NUM_OCHL    ),
    .SM_LENGTH  ( 'd49        ),
    .BW         ( BW          ))
 u_softmax_unit (
    .clk                      ( clk                       ),
    .rstn                     ( rstn                      ),
    .sm_din_i                 ( sm_in_din                 ),
    .sm_din_valid_i           ( sm_in_valid               ),
    .sm_in_point_pos_i        ( sm_in_point_pos           ),
    // .mm_result_reshape_cmp_i  ( sm_in_reshape_cmp         ),

    .sm_reshape_dout_o        ( sm_reshape_dout           ),
    .sm_reshape_dout_valid_o  ( sm_reshape_dout_valid     ),
    .sm_in_fifo_wt_allowed_o  ( sm_in_fifo_wt_allowed_o   )
    // .s_dout_valid             ( x_dout_valid),
    // .s_dout                   ( x_dout      )
);

// assign y_dout_valid = gelu_dout_valid;
// assign y_dout = gelu_dout;

wire mm_l_wt_cmp_o;

gelu_unit #(
    .NUM_PATCH   ( NUM_PATCH    ),
    .NUM_ICHL    ( NUM_ICHL   ),
    .NUM_OCHL    ( NUM_OCHL   ),
    .BW_GELU_IN  ( 'd8    ),
    .BW_GELU_OUT ( 'd8    ))
 u_gelu_unit (
    .clk                     ( clk                 ),   
    .rstn                    ( rstn                ),   
    .gelu_din_valid_i        ( gelu_in_valid       ),   
    .gelu_din_i              ( mm_result_separate  ),   
    .mm_l_wt_cmp_i           ( gelu_in_cmp         ),   
    .point_pos_i             ( gelu_in_point_pos   ),
    .trunc_select_i          ( gelu_out_point_pos  ),

    .gelu_dout_o             ( gelu_dout           ),
    .gelu_dout_valid_o       ( gelu_dout_valid     ),
    .mm_l_wt_cmp_o           ( mm_l_wt_cmp_o       )
);

wire [NUM_PATCH*NUM_ICHL*BW-1:0]     res_result;     
wire                                 res_result_valid;

residual_buffer #(
    .RAM_DEPTH       ( 'd336 ),
    .NUM_PATCH_GROUP ( NUM_PATCH_GROUP   ),
    .NUM_ICHL_GROUP  ( NUM_ICHL_GROUP    ),
    .NUM_OCHL_GROUP  ( NUM_OCHL_GROUP    ),
    .NUM_PATCH       ( NUM_PATCH         ),
    .NUM_ICHL        ( NUM_ICHL          ),
    .NUM_OCHL        ( NUM_OCHL          ),
    .BW              ( BW                ))
 u_residual_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),

    .stage_state_i           ( network_stage_state_i    ),
    .block_state_i           ( network_block_state_i    ),
    .num_patch_group_i       ( 'd7                      ),
    // .num_ichl_group_i        ( num_ichl_group_top       ),
    .buffer_din_i            ( input_to_mm_core         ),
    .buffer_din_valid_i      ( res_buffer_wt_block_allowed),
    .mm_reshape_din_i        ( mm_result_separate       ),
    .mm_reshape_din_valid_i  ( res_em_valid_pre         ),
    .mm_reshape_data_cmp_i   ( res_em_wt_cmp            ),
    .reshape_state_i         ( reshape_state            ),

    .dout_to_e_buffer_o      ( e_wt_din                 ),
    .dout_to_e_buffer_valid_o( e_wt_en                  ),
    .dout_to_ilb_o           ( block_dout_o             ),
    .dout_to_ilb_valid_o     ( block_dout_valid_o       )
);


endmodule //top_block