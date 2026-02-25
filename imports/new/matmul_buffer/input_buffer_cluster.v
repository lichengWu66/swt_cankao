`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 21:19:48
// Design Name: 
// Module Name: input_buffer_cluster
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

module input_buffer_cluster#(
    parameter NUM_PATCH_GROUP    = 'd7, // 3072/16   max_ichal/tile_ichal
    parameter NUM_ICHL_GROUP     = 'd192,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter INPUT_RAM_DEPTH    = 'd336,
    parameter INPUT_RAM_WIDTH    = 'd896,
    parameter Q_RAM_DEPTH        = 'd14,  
    parameter S_RAM_DEPTH        = 'd28, 
    parameter D_RAM_DEPTH        = 'd48,
    parameter L_RAM_DEPTH        = 'd1344,
    parameter O_RAM_DEPTH        = 'd672,
    parameter BW                 = 'd8
)(
    input wire                                        clk,
    input wire                                        rstn,

    input wire [$clog2(NUM_PATCH_GROUP)-1:0]          num_patch_group_i,//1 group have 7 patches 
    input wire [$clog2(NUM_ICHL_GROUP)-1:0]           num_ichl_group_i,//1 group have 16 ichal
    input wire [1:0]                                  mm_compute_state_i,
    
    input wire                                        input_wt_en_i,//from uram in convert
    input wire [INPUT_RAM_WIDTH-1:0]                  input_wt_din_i,//from uram in convert

    input wire                                        q_wt_en_i,//from reshape unit
    input wire [INPUT_RAM_WIDTH-1:0]                  q_wt_din_i,//from reshape unit
    // input wire [$clog2(Q_RAM_DEPTH)-1:0]              q_wt_addr_i,

    input wire                                        s_wt_en_i,//from softmax core
    input wire [INPUT_RAM_WIDTH-1:0]                  s_wt_din_i,//from softmax core    

    input wire [4:0]                                  num_head_i,
    input wire                                        d_wt_en_i,
    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]            d_wt_din_i,

    input wire                                        l_wt_en_i,
    input wire [INPUT_RAM_WIDTH-1:0]                  l_wt_din_i,
    // input wire [$clog2(L_RAM_DEPTH)-1:0]              l_wt_addr_i, 

    input wire                                        e_wt_en_i,//from residual buffer
    input wire [INPUT_RAM_WIDTH-1:0]                  e_wt_din_i,//from residual buffer 
    
    input wire                                        merged_result_valid_i,//patch merging result,to input buffer
    input wire [NUM_PATCH*NUM_ICHL*BW-1:0]            merged_result_i, //patch merging result,to input buffer                                  

    input wire                                        mm_core_rd_en_i,//from matmul compute control
    input wire [$clog2(L_RAM_DEPTH)-1:0]              mm_core_rd_addr_i,//from matmul compute control
    input wire                                        mm_core_rd_cmp_i,//from matmul compute control
    input wire                                        mm_core_buffer_clear_i,//from matmul state control
    input wire [2:0]                                  mm_core_rd_select_i,//from matmul compute control,select which buffer to read
    input wire                                        input_buffer_pop_valid_i,

    input wire                                        d_one_head_compute_cmp_i,

    output wire                                       compute_allowed_o,
    output wire                                       merge_compute_allowed_o, 

    output wire [INPUT_RAM_WIDTH-1:0]                 dout_to_mm_core_o,
    output wire                                       mm_core_rd_allowed_o,
    output wire                                       input_buffer_full_o,
    output wire                                       input_buffer_full_pre_o,
    output wire                                       q_buffer_full_o,
    output wire                                       s_buffer_full_o,
    output wire                                       d_buffer_full_o,
    output wire                                       l_buffer_full_o,
    output wire                                       e_buffer_full_o,
    output wire                                       o_buffer_full_o,
    output wire                                       s_buffer_rd_allowed_o                                                   
    );

//uram输入写进input/o选择
reg                          uram_to_block_din_valid;
reg                          uram_to_merge_din_valid;
reg [INPUT_RAM_WIDTH-1:0]    uram_to_block_din;
reg [INPUT_RAM_WIDTH-1:0]    uram_to_merge_din;
always @( *) begin
    case (mm_compute_state_i)
        'd1: begin uram_to_block_din_valid = input_wt_en_i; uram_to_block_din = input_wt_din_i; uram_to_merge_din_valid = 1'b0; uram_to_merge_din = 'd0; end
        'd2: begin uram_to_merge_din_valid = input_wt_en_i; uram_to_merge_din = input_wt_din_i; uram_to_block_din_valid = 1'b0; uram_to_block_din = 'd0; end  
        default: begin uram_to_block_din_valid = 1'b0; uram_to_block_din = 'd0; uram_to_merge_din_valid = 1'b0; uram_to_merge_din = 'd0; end
    endcase
end

//input buffer写选择，from uram/patch merge result
reg                          input_buffer_din_valid;
reg [INPUT_RAM_WIDTH-1:0]    input_buffer_din;
always @( *) begin
    case (mm_compute_state_i)
        'd1: begin input_buffer_din_valid = uram_to_block_din_valid; input_buffer_din = uram_to_block_din; end
        'd2: begin input_buffer_din_valid = merged_result_valid_i; input_buffer_din = merged_result_i;  end  
        default: begin input_buffer_din_valid = 1'b0; input_buffer_din = 'd0;  end  
    endcase
end

localparam READ_INPUT = 3'd1;
localparam READ_QUERY = 3'd2;
localparam READ_SCORE = 3'd3;
localparam READ_D     = 3'd4;
localparam READ_L     = 3'd5;
localparam READ_E     = 3'd6;
localparam READ_O     = 3'd7;

reg                               input_buffer_mm_core_rd_en;
reg [$clog2(INPUT_RAM_DEPTH)-1:0] input_buffer_mm_core_rd_addr;
reg                               input_buffer_mm_core_rd_cmp;
reg                               input_buffer_mm_core_buffer_clear;
reg                               input_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_INPUT)begin
        input_buffer_mm_core_rd_en = mm_core_rd_en_i;
        input_buffer_mm_core_rd_addr = mm_core_rd_addr_i;
        input_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i; 
        input_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        input_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        input_buffer_mm_core_rd_en = 'd0;
        input_buffer_mm_core_rd_addr = 'd0;
        input_buffer_mm_core_rd_cmp = 'd0;
        input_buffer_mm_core_buffer_clear = 'd0;
        input_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      input_buffer_dout;
wire                            input_buffer_empty;
wire                            input_buffer_full;
wire                            input_buffer_full_pre;

mm_input_buffer #(
    .NUM_PATCH_GROUP(NUM_PATCH_GROUP),
    .NUM_ICHL_GROUP (NUM_ICHL_GROUP),
    .RAM_DEPTH ( INPUT_RAM_DEPTH ),
    .RAM_WIDTH ( INPUT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_input_buffer (
    .clk                       ( clk                     ),
    .rstn                      ( rstn                    ),
    .num_patch_group_i         ( num_patch_group_i       ),
    .num_ichl_group_i          ( num_ichl_group_i        ),
     
    .wt_en_i                   ( input_buffer_din_valid    ),
    .wt_din_i                  ( input_buffer_din          ),

    .mm_core_rd_en_i           ( input_buffer_mm_core_rd_en         ),
    .mm_core_rd_addr_i         ( input_buffer_mm_core_rd_addr       ),
    .mm_core_rd_cmp_i          ( input_buffer_mm_core_rd_cmp        ),
    .mm_core_buffer_clear_i    ( input_buffer_mm_core_buffer_clear  ),
    .input_buffer_pop_valid_i  ( input_buffer_pop_valid  ),
  
    .dout_to_mm_core_o         ( input_buffer_dout       ),
    .buffer_empty_o            ( input_buffer_empty      ),
    .buffer_full_o             ( input_buffer_full_o     ),
    .buffer_full_pre_o         ( input_buffer_full_pre_o ),
    .compute_allowed_o         ( compute_allowed_o       )
);

reg                               q_buffer_mm_core_rd_en;
reg [$clog2(Q_RAM_DEPTH)-1:0]     q_buffer_mm_core_rd_addr;
reg                               q_buffer_mm_core_rd_cmp;
reg                               q_buffer_mm_core_buffer_clear;
reg                               q_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_QUERY)begin
        q_buffer_mm_core_rd_en = mm_core_rd_en_i;
        q_buffer_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(Q_RAM_DEPTH)-1:0];
        q_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        q_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i;
        q_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        q_buffer_mm_core_rd_en = 'd0;
        q_buffer_mm_core_rd_addr = 'd0;
        q_buffer_mm_core_rd_cmp = 'd0;
        q_buffer_mm_core_buffer_clear = 'd0;
        q_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      q_buffer_dout;
wire                            q_buffer_empty;
wire                            q_buffer_full;

mm_q_buffer #(
    .RAM_DEPTH ( Q_RAM_DEPTH     ),
    .RAM_WIDTH ( INPUT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_q_buffer (
    .clk                       ( clk                     ),
    .rstn                      ( rstn                    ),
     
    .buffer_din_valid_i        ( q_wt_en_i               ),
    .buffer_din_i              ( q_wt_din_i              ),
    // .buffer_wt_addr_i          ( q_wt_addr_i             ),

    .mm_core_rd_en_i           ( q_buffer_mm_core_rd_en  ),
    .mm_core_rd_addr_i         ( q_buffer_mm_core_rd_addr),
    .mm_core_rd_cmp_i          ( q_buffer_mm_core_rd_cmp ),
    .mm_core_buffer_clear_i    ( q_buffer_mm_core_buffer_clear  ),
    .q_buffer_pop_valid_i      ( q_buffer_pop_valid      ),

    .dout_to_mm_core_o         ( q_buffer_dout           ),
    .buffer_empty_o            ( q_buffer_empty          ),
    .buffer_full_o             ( q_buffer_full_o         )
);

reg                               s_buffer_mm_core_rd_en;
reg [$clog2(S_RAM_DEPTH)-1:0]     s_buffer_mm_core_rd_addr;
reg                               s_buffer_mm_core_rd_cmp;
reg                               s_buffer_mm_core_buffer_clear;
reg                               s_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_SCORE)begin
        s_buffer_mm_core_rd_en = mm_core_rd_en_i;
        s_buffer_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(S_RAM_DEPTH)-1:0];
        s_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        s_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i;
        s_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        s_buffer_mm_core_rd_en = 'd0;
        s_buffer_mm_core_rd_addr = 'd0;
        s_buffer_mm_core_rd_cmp = 'd0;
        s_buffer_mm_core_buffer_clear = 'd0;
        s_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      s_buffer_dout;
wire                            s_buffer_empty;
wire                            s_buffer_full;

mm_s_buffer #(
    .RAM_DEPTH ( S_RAM_DEPTH     ),
    .RAM_WIDTH ( INPUT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_s_buffer (
    .clk                      ( clk                     ),
    .rstn                     ( rstn                    ),
         
    .wt_en_i                  ( s_wt_en_i               ),
    .wt_din_i                 ( s_wt_din_i              ),

    .mm_core_rd_en_i          ( s_buffer_mm_core_rd_en  ),
    .mm_core_rd_addr_i        ( s_buffer_mm_core_rd_addr),
    .mm_core_rd_cmp_i         ( s_buffer_mm_core_rd_cmp ),
    .mm_core_buffer_clear_i   ( s_buffer_mm_core_buffer_clear  ),
    .s_buffer_pop_valid_i     ( s_buffer_pop_valid      ),
    .d_one_head_compute_cmp_i ( d_one_head_compute_cmp_i),

    .sm_result_allowed_o      ( s_buffer_rd_allowed_o   ),
    
    .dout_to_mm_core_o        ( s_buffer_dout           ),
    .buffer_empty_o           ( s_buffer_empty          ),
    .buffer_full_o            ( s_buffer_full_o         )
);

reg                               d_buffer_mm_core_rd_en;
reg [$clog2(D_RAM_DEPTH)-1:0]     d_buffer_mm_core_rd_addr;
reg                               d_buffer_mm_core_rd_cmp;
reg                               d_buffer_mm_core_buffer_clear;
reg                               d_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_D)begin
        d_buffer_mm_core_rd_en = mm_core_rd_en_i;
        d_buffer_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(D_RAM_DEPTH)-1:0];
        d_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        d_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i;
        d_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        d_buffer_mm_core_rd_en = 'd0;
        d_buffer_mm_core_rd_addr = 'd0;
        d_buffer_mm_core_rd_cmp = 'd0;
        d_buffer_mm_core_buffer_clear = 'd0;
        d_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      d_buffer_dout;
wire                            d_buffer_empty;
wire                            d_buffer_full;

mm_d_buffer #(
    .NUM_PATCH_GROUP(NUM_PATCH_GROUP),
    .NUM_ICHL_GROUP (NUM_ICHL_GROUP),
    .NUM_PATCH    ( NUM_PATCH  ),
    .NUM_ICHL     ( NUM_ICHL ),
    .NUM_OCHL     ( NUM_OCHL ),
    .BW           ( BW  ),
    .RAM_DEPTH    ( D_RAM_DEPTH ),
    .NUM_RAM_BANK ( 'd7  ))
 u_mm_d_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .num_patch_group_i       ( num_patch_group_i        ),
    .num_ichl_group_i        ( num_ichl_group_i         ),
    .num_head_i              ( num_head_i               ),
    .mm_d_wt_en_i            ( d_wt_en_i                ),
    .mm_d_wt_din_i           ( d_wt_din_i               ),

    .mm_core_rd_en_i         ( d_buffer_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( d_buffer_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( d_buffer_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( d_buffer_mm_core_buffer_clear   ),
    .d_buffer_pop_valid_i    ( d_buffer_pop_valid              ),
   
    .dout_to_mm_core_o       ( d_buffer_dout            ),
    .buffer_empty_o          ( d_buffer_empty           ),
    .buffer_full_o           ( d_buffer_full            )
);

reg                               l_buffer_mm_core_rd_en;
reg [$clog2(L_RAM_DEPTH)-1:0]     l_buffer_mm_core_rd_addr;
reg                               l_buffer_mm_core_rd_cmp;
reg                               l_buffer_mm_core_buffer_clear;
reg                               l_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_L)begin
        l_buffer_mm_core_rd_en = mm_core_rd_en_i;
        l_buffer_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(L_RAM_DEPTH)-1:0];
        l_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        l_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i;
        l_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        l_buffer_mm_core_rd_en = 'd0;
        l_buffer_mm_core_rd_addr = 'd0;
        l_buffer_mm_core_rd_cmp = 'd0;
        l_buffer_mm_core_buffer_clear = 'd0;
        l_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      l_buffer_dout;
wire                            l_buffer_empty;
wire                            l_buffer_full;

mm_l_buffer #(
    .NUM_PATCH ( NUM_PATCH    ),
    .NUM_ICHL  ( NUM_ICHL   ),
    .NUM_OCHL  ( NUM_OCHL   ),
    .BW        ( BW    ),
    .RAM_DEPTH ( L_RAM_DEPTH ),
    .NUM_PATCH_GROUP(NUM_PATCH_GROUP),
    .NUM_ICHL_GROUP (NUM_ICHL_GROUP))
 u_mm_l_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .num_patch_group_i       ( num_patch_group_i       ),
    .num_ichl_group_i        ( num_ichl_group_i        ),
    .gelu_dout_valid_i       ( l_wt_en_i                ),
    .gelu_dout_i             ( l_wt_din_i               ),
    // .buffer_wt_addr_i        ( l_wt_addr_i              ),

    .mm_core_rd_en_i         ( l_buffer_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( l_buffer_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( l_buffer_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( l_buffer_mm_core_buffer_clear   ),
    .l_buffer_pop_valid_i    ( l_buffer_pop_valid              ),

    .dout_to_mm_core_o       ( l_buffer_dout            ),
    .buffer_empty_o          ( l_buffer_empty           ),
    .buffer_full_o           ( l_buffer_full            )
);

reg                               e_buffer_mm_core_rd_en;
reg [$clog2(INPUT_RAM_DEPTH)-1:0] e_buffer_mm_core_rd_addr;
reg                               e_buffer_mm_core_rd_cmp;
reg                               e_buffer_mm_core_buffer_clear;
reg                               e_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_E)begin
        e_buffer_mm_core_rd_en = mm_core_rd_en_i;
        e_buffer_mm_core_rd_addr = mm_core_rd_addr_i;
        e_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i; 
        e_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        e_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        e_buffer_mm_core_rd_en = 'd0;
        e_buffer_mm_core_rd_addr = 'd0;
        e_buffer_mm_core_rd_cmp = 'd0;
        e_buffer_mm_core_buffer_clear = 'd0;
        e_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      e_buffer_dout;
wire                            e_buffer_empty;
wire                            e_buffer_full;
wire                            e_buffer_full_pre;
wire                            e_compute_allowed;

mm_e_buffer #(
    .NUM_PATCH_GROUP(NUM_PATCH_GROUP),
    .NUM_ICHL_GROUP (NUM_ICHL_GROUP),
    .RAM_DEPTH ( INPUT_RAM_DEPTH ),
    .RAM_WIDTH ( INPUT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_e_buffer (
    .clk                       ( clk                     ),
    .rstn                      ( rstn                    ),
    .num_patch_group_i         ( num_patch_group_i       ),
    .num_ichl_group_i          ( num_ichl_group_i        ),
     
    .wt_en_i                   ( e_wt_en_i       ),
    .wt_din_i                  ( e_wt_din_i      ),

    .mm_core_rd_en_i           ( e_buffer_mm_core_rd_en       ),
    .mm_core_rd_addr_i         ( e_buffer_mm_core_rd_addr       ),
    .mm_core_rd_cmp_i          ( e_buffer_mm_core_rd_cmp        ),
    .mm_core_buffer_clear_i    ( e_buffer_mm_core_buffer_clear  ),
    .e_buffer_pop_valid_i      ( e_buffer_pop_valid  ),
  
    .dout_to_mm_core_o         ( e_buffer_dout       ),
    .buffer_empty_o            ( e_buffer_empty      ),
    .buffer_full_o             ( e_buffer_full_o     )
    // .compute_allowed_o         ( e_compute_allowed   )
    // .buffer_full_pre_o         ( e_buffer_full_pre_o )
);

reg                               o_buffer_mm_core_rd_en;
reg [$clog2(O_RAM_DEPTH)-1:0]     o_buffer_mm_core_rd_addr;
reg                               o_buffer_mm_core_rd_cmp;
reg                               o_buffer_mm_core_buffer_clear;
reg                               o_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_O)begin
        o_buffer_mm_core_rd_en = mm_core_rd_en_i;
        o_buffer_mm_core_rd_addr = mm_core_rd_addr_i;
        o_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i; 
        o_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        o_buffer_pop_valid = input_buffer_pop_valid_i;
    end
    else begin
        o_buffer_mm_core_rd_en = 'd0;
        o_buffer_mm_core_rd_addr = 'd0;
        o_buffer_mm_core_rd_cmp = 'd0;
        o_buffer_mm_core_buffer_clear = 'd0;
        o_buffer_pop_valid = 'd0;
    end
end

wire [INPUT_RAM_WIDTH-1:0]      o_buffer_dout;
wire                            o_buffer_empty;
// wire                            o_buffer_full;
// wire                            o_buffer_full_pre;
wire                            o_compute_allowed;

mm_o_buffer #(
    .NUM_PATCH_GROUP(NUM_PATCH_GROUP),
    .NUM_ICHL_GROUP (NUM_ICHL_GROUP),
    .RAM_DEPTH ( O_RAM_DEPTH     ),
    .RAM_WIDTH ( INPUT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_o_buffer (
    .clk                       ( clk                     ),
    .rstn                      ( rstn                    ),
    .num_patch_group_i         ( num_patch_group_i       ),
    .num_ichl_group_i          ( num_ichl_group_i        ),
     
    .wt_en_i                   ( uram_to_merge_din_valid      ),
    .wt_din_i                  ( uram_to_merge_din            ),

    .mm_core_rd_en_i           ( o_buffer_mm_core_rd_en       ),
    .mm_core_rd_addr_i         ( o_buffer_mm_core_rd_addr       ),
    .mm_core_rd_cmp_i          ( o_buffer_mm_core_rd_cmp        ),
    .mm_core_buffer_clear_i    ( o_buffer_mm_core_buffer_clear  ),
    .o_buffer_pop_valid_i      ( o_buffer_pop_valid  ),
  
    .dout_to_mm_core_o         ( o_buffer_dout       ),
    .buffer_empty_o            ( o_buffer_empty      ),
    .buffer_full_o             ( o_buffer_full_o     ),
    .compute_allowed_o         ( merge_compute_allowed_o   )
    // .buffer_full_pre_o         ( e_buffer_full_pre_o )
);

reg mm_core_rd_allowed;
always @( *) begin
    case (mm_core_rd_select_i)
        READ_INPUT:begin mm_core_rd_allowed = (!input_buffer_empty)? 1'b1:1'b0;end
        READ_QUERY:begin mm_core_rd_allowed = (!q_buffer_empty)? 1'b1:1'b0;end
        READ_SCORE:begin mm_core_rd_allowed = (!s_buffer_empty)? 1'b1:1'b0;end
        READ_D:begin mm_core_rd_allowed = (!d_buffer_empty)? 1'b1:1'b0;end
        READ_L:begin mm_core_rd_allowed = (!l_buffer_empty)? 1'b1:1'b0;end
        READ_E:begin mm_core_rd_allowed = (!e_buffer_empty)? 1'b1:1'b0;end
        READ_O:begin mm_core_rd_allowed = (!o_buffer_empty)? 1'b1:1'b0;end
        default:begin mm_core_rd_allowed = 1'b0;end
    endcase
end
assign mm_core_rd_allowed_o = mm_core_rd_allowed;

// assign s_buffer_rd_allowed_o = (!s_buffer_empty)? 1'b1:1'b0;


reg [2:0]      mm_core_rd_select_d1;   //delay 1 cycle
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_core_rd_select_d1 <= 'd0;
    end
    else begin
        mm_core_rd_select_d1 <= mm_core_rd_select_i;
    end
end

reg [INPUT_RAM_WIDTH-1:0]                 dout_to_mm_core;
always @( *) begin
    case (mm_core_rd_select_d1)
        READ_INPUT: dout_to_mm_core = input_buffer_dout;
        READ_QUERY: dout_to_mm_core = q_buffer_dout;
        READ_SCORE: dout_to_mm_core = s_buffer_dout;
        READ_D:     dout_to_mm_core = d_buffer_dout;
        READ_L:     dout_to_mm_core = l_buffer_dout;
        READ_E:     dout_to_mm_core = e_buffer_dout;
        READ_O:     dout_to_mm_core = o_buffer_dout;
        default:    dout_to_mm_core = 'd0;
    endcase
end
assign dout_to_mm_core_o = dout_to_mm_core;

endmodule
