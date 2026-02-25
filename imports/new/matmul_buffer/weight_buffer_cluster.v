`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/09/23 21:20:21
// Design Name: 
// Module Name: weight_buffer_cluster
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
// `default_nettype none

module weight_buffer_cluster#(
    parameter WEIGHT_QKV_RAM_DEPTH = 'd3456,
    parameter WEIGHT_E_RAM_DEPTH = 'd1152,
    parameter WEIGHT_H_RAM_DEPTH = 'd2304,
    parameter WEIGHT_M_RAM_DEPTH = 'd2304,
    parameter WEIGHT_O_RAM_DEPTH = 'd2304,
    parameter WEIGHT_RAM_WIDTH   = 'd4096,
    parameter KV_RAM_DEPTH       = 'd4,  
    parameter BW                 = 'd8,
    parameter NUM_ICHL_GROUP     = 'd192,  // 3072/32   max_ochal/tile_ochal
    parameter NUM_HEAD           = 'd24  // max head num        
)(
    input wire                                        clk,
    input wire                                        rstn,

    input wire [$clog2(NUM_ICHL_GROUP)-1:0]           num_ichl_group_i,
    input wire [$clog2(NUM_HEAD)-1:0]                 num_head_i,
    input wire [2:0]                                  stage_state_i,

    input wire [512-1:0]                              ddr_weight_din_i,
    input wire                                        ddr_weight_din_valid_i,
    input wire                                        block_compute_cmp_i,
    input wire                                        k_wt_en_i,//from reshape unit
    input wire [WEIGHT_RAM_WIDTH-1:0]                 k_wt_din_i,//from reshape unit
    input wire                                        v_wt_en_i,//from reshape unit
    input wire [WEIGHT_RAM_WIDTH-1:0]                 v_wt_din_i,//from reshape unit

    input wire                                        mm_core_rd_en_i,//from matmul compute control
    input wire [$clog2(WEIGHT_H_RAM_DEPTH)-1:0]       mm_core_rd_addr_i,//from matmul compute control
    input wire                                        mm_core_rd_cmp_i,//from matmul compute control
    input wire                                        mm_core_buffer_clear_i,//from matmul state control
    input wire [2:0]                                  mm_core_rd_select_i,//from matmul compute control,select which buffer to read
    input wire                                        weight_buffer_rd_cmp_i,
    input wire                                        weight_buffer_pop_valid_i,
    //one block all window use complete
    input wire                                        weight_qkv_rd_cmp_i,
    input wire                                        weight_e_rd_cmp_i,
    input wire                                        weight_h_rd_cmp_i,
    input wire                                        weight_m_rd_cmp_i,
    input wire                                        weight_o_rd_cmp_i,

    output wire [WEIGHT_RAM_WIDTH-1:0]                dout_to_mm_core_o,
    output wire                                       mm_core_rd_allowed_o,
    output wire                                       weight_qkv_full_o,
    output wire                                       weight_e_full_o,
    output wire                                       weight_h_full_o,
    output wire                                       weight_m_full_o,
    output wire                                       weight_o_full_o,
    // output wire                                       weight_buffer_full_pre_o,
    output wire                                       k_buffer_full_o,
    output wire                                       v_buffer_full_o,
    output wire                                       weight_o_buffer_full_o                                                     
    );

wire [WEIGHT_RAM_WIDTH-1:0]      weight_to_buffer;
wire  weight_qkv_wt_en_i;
wire  weight_qkv_wt_cmp_i;
wire  weight_e_wt_en_i;
wire  weight_e_wt_cmp_i;
wire  weight_h_wt_en_i;
wire  weight_h_wt_cmp_i;
wire  weight_m_wt_en_i;
wire  weight_m_wt_cmp_i;
wire  weight_o_wt_en_i;
wire  weight_o_wt_cmp_i;


//将DDR传进来的512比特转换为4096比特
ddr_in_weight_convert #(
    .DDR_DATA_WIDTH ( 'd512     ),
    .NUM_ICHL       ( 'd16      ),
    .NUM_OCHL       ( 'd32      ),
    .BW             ( BW        ))
 u_ddr_in_weight_convert (
    .clk                     ( clk                   ),
    .rstn                    ( rstn                  ),
    .ddr_din_i               ( ddr_weight_din_i      ),
    .ddr_din_valid_i         ( ddr_weight_din_valid_i),
    .weight_o_buffer_full_i  ( weight_o_full_o       ),
    .stage_state_i           ( stage_state_i         ),
    .block_compute_cmp_i     ( block_compute_cmp_i   ),

    .weight_to_buffer_o      ( weight_to_buffer      ),
    .weight_qkv_wt_en_o      ( weight_qkv_wt_en_i    ),
    .weight_qkv_wt_cmp_o     ( weight_qkv_wt_cmp_i   ),
    .weight_e_wt_en_o        ( weight_e_wt_en_i      ),
    .weight_e_wt_cmp_o       ( weight_e_wt_cmp_i     ),
    .weight_h_wt_en_o        ( weight_h_wt_en_i      ),
    .weight_h_wt_cmp_o       ( weight_h_wt_cmp_i     ),
    .weight_m_wt_en_o        ( weight_m_wt_en_i      ),
    .weight_m_wt_cmp_o       ( weight_m_wt_cmp_i     ),
    .weight_o_wt_en_o        ( weight_o_wt_en_i      ),
    .weight_o_wt_cmp_o       ( weight_o_wt_cmp_i     ),

    .weight_o_buffer_full_o  ( weight_o_buffer_full_o)
);


localparam   READ_WEIGHT_QKV  =3'd1;
localparam   READ_WEIGHT_E    =3'd2;
localparam   READ_WEIGHT_H    =3'd3;
localparam   READ_WEIGHT_M    =3'd4;
localparam   READ_KEY         =3'd5;
localparam   READ_VALUE       =3'd6;
localparam   READ_WEIGHT_O    =3'd7;

reg                                    weight_qkv_mm_core_rd_en;
reg [$clog2(WEIGHT_QKV_RAM_DEPTH)-1:0] weight_qkv_mm_core_rd_addr;
reg                                    weight_qkv_mm_core_rd_cmp;
reg                                    weight_qkv_mm_core_buffer_clear;
reg                                    qkv_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_WEIGHT_QKV)begin
        weight_qkv_mm_core_rd_en = mm_core_rd_en_i;
        weight_qkv_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(WEIGHT_QKV_RAM_DEPTH)-1:0];
        weight_qkv_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        weight_qkv_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        qkv_buffer_pop_valid = weight_buffer_pop_valid_i;
    end
    else begin
        weight_qkv_mm_core_rd_en = 'd0;
        weight_qkv_mm_core_rd_addr = 'd0;
        weight_qkv_mm_core_rd_cmp = 'd0;
        weight_qkv_mm_core_buffer_clear = 'd0;
        qkv_buffer_pop_valid = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     weight_qkv_dout;
wire                            weight_qkv_empty;
// wire                            weight_qkv_full;
wire                            weight_qkv_full_pre;

mm_weight_qkv_buffer #(
    .RAM_DEPTH ( 'd3456           ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ),
    .NUM_ICHL_GROUP       ( NUM_ICHL_GROUP),
    .NUM_HEAD             ( NUM_HEAD      ))
 u_mm_weight_qkv_buffer (
    .clk                       ( clk                      ),
    .rstn                      ( rstn                     ),

    .num_ichl_group_i          ( num_ichl_group_i         ),
    .num_head_i                ( num_head_i               ),
      
    .wt_en_i                   ( weight_qkv_wt_en_i       ),
    .wt_din_i                  ( weight_to_buffer         ),
    .wt_cmp_i                  ( weight_qkv_wt_cmp_i      ),

    .mm_core_rd_en_i           ( weight_qkv_mm_core_rd_en          ),
    .mm_core_rd_addr_i         ( weight_qkv_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i          ( weight_qkv_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i    ( weight_qkv_mm_core_buffer_clear   ),
    .qkv_buffer_pop_valid_i    ( qkv_buffer_pop_valid     ),   
    .qkv_buffer_rd_cmp_i       ( weight_qkv_rd_cmp_i      ), 
  
    .dout_to_mm_core_o         ( weight_qkv_dout       ),
    .buffer_empty_o            ( weight_qkv_empty      ),
    .buffer_full_o             ( weight_qkv_full_o     )
    // .buffer_full_pre_o         ( weight_qkv_full_pre )
);

reg                                  weight_e_mm_core_rd_en;
reg [$clog2(WEIGHT_E_RAM_DEPTH)-1:0] weight_e_mm_core_rd_addr;
reg                                  weight_e_mm_core_rd_cmp;
reg                                  weight_e_mm_core_buffer_clear;
reg                                  e_buffer_pop_valid;
reg                                  e_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_WEIGHT_E)begin
        weight_e_mm_core_rd_en = mm_core_rd_en_i;
        weight_e_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(WEIGHT_E_RAM_DEPTH)-1:0];
        weight_e_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        weight_e_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        e_buffer_pop_valid = weight_buffer_pop_valid_i;
        // e_buffer_rd_cmp = weight_buffer_rd_cmp_i;
    end
    else begin
        weight_e_mm_core_rd_en = 'd0;
        weight_e_mm_core_rd_addr = 'd0;
        weight_e_mm_core_rd_cmp = 'd0;
        weight_e_mm_core_buffer_clear = 'd0;
        e_buffer_pop_valid = 'd0;
        e_buffer_rd_cmp = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     weight_e_dout;
wire                            weight_e_empty;
// wire                            weight_e_full;
wire                            weight_e_full_pre;

mm_weight_e_buffer #(
    .RAM_DEPTH ( WEIGHT_E_RAM_DEPTH ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_weight_e_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
      
    .wt_en_i                 ( weight_e_wt_en_i            ),
    .wt_din_i                ( weight_to_buffer             ),
    .wt_cmp_i                ( weight_e_wt_cmp_i           ),

    .mm_core_rd_en_i         ( weight_e_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( weight_e_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( weight_e_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( weight_e_mm_core_buffer_clear   ),
    .e_buffer_pop_valid_i    ( e_buffer_pop_valid),
    .e_buffer_rd_cmp_i       ( weight_e_rd_cmp_i   ),
  
    .dout_to_mm_core_o       ( weight_e_dout       ),
    .buffer_empty_o          ( weight_e_empty      ),
    .buffer_full_o           ( weight_e_full_o       )
    // .buffer_full_pre_o       ( weight_e_full_pre   )
);

reg                                  weight_h_mm_core_rd_en;
reg [$clog2(WEIGHT_H_RAM_DEPTH)-1:0] weight_h_mm_core_rd_addr;
reg                                  weight_h_mm_core_rd_cmp;
reg                                  weight_h_mm_core_buffer_clear;
reg                                  h_buffer_pop_valid;
reg                                  h_buffer_rd_cmp;


always @( *) begin
    if(mm_core_rd_select_i==READ_WEIGHT_H)begin
        weight_h_mm_core_rd_en = mm_core_rd_en_i;
        weight_h_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(WEIGHT_H_RAM_DEPTH)-1:0];
        weight_h_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        weight_h_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        h_buffer_pop_valid = weight_buffer_pop_valid_i;
        // h_buffer_rd_cmp = weight_buffer_rd_cmp_i;
    end
    else begin
        weight_h_mm_core_rd_en = 'd0;
        weight_h_mm_core_rd_addr = 'd0;
        weight_h_mm_core_rd_cmp = 'd0;
        weight_h_mm_core_buffer_clear = 'd0;
        h_buffer_pop_valid = 'd0;
        h_buffer_rd_cmp = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     weight_h_dout;
wire                            weight_h_empty;
// wire                            weight_h_full;
wire                            weight_h_full_pre;

mm_weight_h_buffer #(
    .RAM_DEPTH ( WEIGHT_H_RAM_DEPTH ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_weight_h_buffer (
    .clk                       ( clk                      ),
    .rstn                      ( rstn                     ),
      
    .wt_en_i                   ( weight_h_wt_en_i            ),
    .wt_din_i                  ( weight_to_buffer           ),
    .wt_cmp_i                  ( weight_h_wt_cmp_i           ),

    .mm_core_rd_en_i           ( weight_h_mm_core_rd_en          ),
    .mm_core_rd_addr_i         ( weight_h_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i          ( weight_h_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i    ( weight_h_mm_core_buffer_clear   ),
    .h_buffer_rd_cmp_i         ( weight_h_rd_cmp_i   ),
  
    .dout_to_mm_core_o         ( weight_h_dout       ),
    .buffer_empty_o            ( weight_h_empty      ),
    .buffer_full_o             ( weight_h_full_o       )
    // .buffer_full_pre_o         ( weight_h_full_pre   )
);

reg                                  weight_m_mm_core_rd_en;
reg [$clog2(WEIGHT_M_RAM_DEPTH)-1:0] weight_m_mm_core_rd_addr;
reg                                  weight_m_mm_core_rd_cmp;
reg                                  weight_m_mm_core_buffer_clear;
reg                                  m_buffer_pop_valid;
reg                                  m_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_WEIGHT_M)begin
        weight_m_mm_core_rd_en = mm_core_rd_en_i;
        weight_m_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(WEIGHT_M_RAM_DEPTH)-1:0];
        weight_m_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        weight_m_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        m_buffer_pop_valid = weight_buffer_pop_valid_i;
        // m_buffer_rd_cmp = weight_buffer_rd_cmp_i;
    end
    else begin
        weight_m_mm_core_rd_en = 'd0;
        weight_m_mm_core_rd_addr = 'd0;
        weight_m_mm_core_rd_cmp = 'd0;
        weight_m_mm_core_buffer_clear = 'd0;
        m_buffer_pop_valid = 'd0;
        m_buffer_rd_cmp = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     weight_m_dout;
wire                            weight_m_empty;
// wire                            weight_m_full;
wire                            weight_m_full_pre;

mm_weight_m_buffer #(
    .RAM_DEPTH ( WEIGHT_M_RAM_DEPTH ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_weight_m_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
      
    .wt_en_i                 ( weight_m_wt_en_i            ),
    .wt_din_i                ( weight_to_buffer           ),
    .wt_cmp_i                ( weight_m_wt_cmp_i           ),
    .mm_core_rd_en_i         ( weight_m_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( weight_m_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( weight_m_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( weight_m_mm_core_buffer_clear   ),
    .m_buffer_rd_cmp_i       ( weight_m_rd_cmp_i   ),
    
  
    .dout_to_mm_core_o       ( weight_m_dout       ),
    .buffer_empty_o          ( weight_m_empty      ),
    .buffer_full_o           ( weight_m_full_o      )
    // .buffer_full_pre_o       ( weight_m_full_pre   )
);

reg                                  weight_o_mm_core_rd_en;
reg [$clog2(WEIGHT_O_RAM_DEPTH)-1:0] weight_o_mm_core_rd_addr;
reg                                  weight_o_mm_core_rd_cmp;
reg                                  weight_o_mm_core_buffer_clear;
// reg                                  o_buffer_pop_valid;
// reg                                  m_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_WEIGHT_O)begin
        weight_o_mm_core_rd_en = mm_core_rd_en_i;
        weight_o_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(WEIGHT_O_RAM_DEPTH)-1:0];
        weight_o_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        weight_o_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        // m_buffer_pop_valid = weight_buffer_pop_valid_i;
        // m_buffer_rd_cmp = weight_buffer_rd_cmp_i;
    end
    else begin
        weight_o_mm_core_rd_en = 'd0;
        weight_o_mm_core_rd_addr = 'd0;
        weight_o_mm_core_rd_cmp = 'd0;
        weight_o_mm_core_buffer_clear = 'd0;
        // o_buffer_pop_valid = 'd0;
        // o_buffer_rd_cmp = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     weight_o_dout;
wire                            weight_o_empty;
// wire                            weight_m_full;
wire                            weight_o_full_pre;

mm_weight_o_buffer #(
    .RAM_DEPTH ( WEIGHT_O_RAM_DEPTH ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_weight_o_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
      
    .wt_en_i                 ( weight_o_wt_en_i            ),
    .wt_din_i                ( weight_to_buffer           ),
    .wt_cmp_i                ( weight_o_wt_cmp_i           ),
    .mm_core_rd_en_i         ( weight_o_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( weight_o_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( weight_o_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( weight_o_mm_core_buffer_clear   ),
    .o_buffer_rd_cmp_i       ( weight_o_rd_cmp_i   ),
    
  
    .dout_to_mm_core_o       ( weight_o_dout       ),
    .buffer_empty_o          ( weight_o_empty      ),
    .buffer_full_o           ( weight_o_full_o      )
    // .buffer_full_pre_o       ( weight_m_full_pre   )
);


reg                               k_buffer_mm_core_rd_en;
reg [$clog2(KV_RAM_DEPTH)-1:0]    k_buffer_mm_core_rd_addr;
reg                               k_buffer_mm_core_rd_cmp;
reg                               k_buffer_mm_core_buffer_clear;
reg                               k_buffer_pop_valid;
reg                               k_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_KEY)begin
        k_buffer_mm_core_rd_en = mm_core_rd_en_i;
        k_buffer_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(KV_RAM_DEPTH)-1:0];
        k_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i; 
        k_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        k_buffer_pop_valid = weight_buffer_pop_valid_i;
        k_buffer_rd_cmp = weight_buffer_rd_cmp_i;
    end
    else begin
        k_buffer_mm_core_rd_en = 'd0;
        k_buffer_mm_core_rd_addr = 'd0;
        k_buffer_mm_core_rd_cmp = 'd0;
        k_buffer_mm_core_buffer_clear = 'd0;
        k_buffer_pop_valid = 'd0;
        k_buffer_rd_cmp = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     k_buffer_dout;
wire                            k_buffer_empty;
wire                            k_buffer_full;

mm_k_buffer #(
    .RAM_DEPTH ( 'd4     ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_k_buffer (
    .clk                     ( clk                     ),
    .rstn                    ( rstn                    ),
     
    .wt_en_i                 ( k_wt_en_i               ),
    .wt_din_i                ( k_wt_din_i              ),
    .mm_core_rd_en_i         ( k_buffer_mm_core_rd_en  ),
    .mm_core_rd_addr_i       ( k_buffer_mm_core_rd_addr),
    .mm_core_rd_cmp_i        ( k_buffer_mm_core_rd_cmp ),
    .mm_core_buffer_clear_i  ( k_buffer_mm_core_buffer_clear  ),
    .kv_buffer_pop_valid_i   ( k_buffer_pop_valid),
    .kv_buffer_rd_cmp_i      ( k_buffer_rd_cmp  ),

    .dout_to_mm_core_o       ( k_buffer_dout           ),
    .buffer_empty_o          ( k_buffer_empty          ),
    .buffer_full_o           ( k_buffer_full_o         )
);

reg                               v_buffer_mm_core_rd_en;
reg [$clog2(KV_RAM_DEPTH)-1:0]    v_buffer_mm_core_rd_addr;
reg                               v_buffer_mm_core_rd_cmp;
reg                               v_buffer_mm_core_buffer_clear;
reg                               v_buffer_pop_valid;
reg                               v_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_VALUE)begin
        v_buffer_mm_core_rd_en = mm_core_rd_en_i;
        v_buffer_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(KV_RAM_DEPTH)-1:0];
        v_buffer_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        v_buffer_mm_core_buffer_clear = mm_core_buffer_clear_i;
        v_buffer_pop_valid = weight_buffer_pop_valid_i;
        // v_buffer_rd_cmp = weight_buffer_rd_cmp_i;
    end
    else begin
        v_buffer_mm_core_rd_en = 'd0;
        v_buffer_mm_core_rd_addr = 'd0;
        v_buffer_mm_core_rd_cmp = 'd0;
        v_buffer_mm_core_buffer_clear = 'd0;
        v_buffer_pop_valid = 'd0;
        // v_buffer_rd_cmp = 'd0;
    end
end

wire [WEIGHT_RAM_WIDTH-1:0]     v_buffer_dout;
wire                            v_buffer_empty;
wire                            v_buffer_full;

mm_v_buffer #(
    .RAM_DEPTH ( 'd4    ),
    .RAM_WIDTH ( WEIGHT_RAM_WIDTH ),
    .BW        ( BW              ))
 u_mm_v_buffer (
    .clk                       ( clk                     ),
    .rstn                      ( rstn                    ),
         
    .wt_en_i                   ( v_wt_en_i               ),
    .wt_din_i                  ( v_wt_din_i              ),
    .mm_core_rd_en_i           ( v_buffer_mm_core_rd_en  ),
    .mm_core_rd_addr_i         ( v_buffer_mm_core_rd_addr),
    .mm_core_rd_cmp_i          ( v_buffer_mm_core_rd_cmp ),
    .mm_core_buffer_clear_i    ( v_buffer_mm_core_buffer_clear  ),
    .kv_buffer_pop_valid_i     ( v_buffer_pop_valid),
    // .kv_buffer_rd_cmp_i        ( v_buffer_rd_cmp  ),

    .dout_to_mm_core_o         ( v_buffer_dout           ),
    .buffer_empty_o            ( v_buffer_empty          ),
    .buffer_full_o             ( v_buffer_full_o         )
);

reg mm_core_rd_allowed;
always @( *) begin
    case (mm_core_rd_select_i)
        READ_WEIGHT_QKV:begin
            mm_core_rd_allowed = (!weight_qkv_empty)? 1'b1:1'b0;
        end
        READ_WEIGHT_E:begin
            mm_core_rd_allowed = (!weight_e_empty)? 1'b1:1'b0;
        end
        READ_WEIGHT_H:begin
            mm_core_rd_allowed = (!weight_h_empty)? 1'b1:1'b0;
        end
        READ_WEIGHT_M:begin
            mm_core_rd_allowed = (!weight_m_empty)? 1'b1:1'b0;
        end
        READ_WEIGHT_O:begin
            mm_core_rd_allowed = (!weight_o_empty)? 1'b1:1'b0;
        end
        READ_KEY:begin
            mm_core_rd_allowed = (!k_buffer_empty)? 1'b1:1'b0;
        end
        READ_VALUE:begin
            mm_core_rd_allowed = (!v_buffer_empty)? 1'b1:1'b0;
        end
        default:begin
            mm_core_rd_allowed = 1'b0;
        end
    endcase
end
assign mm_core_rd_allowed_o = mm_core_rd_allowed;

reg [2:0]      mm_core_rd_select_d1;   //delay 1 cycle
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_core_rd_select_d1 <= 'd0;
    end
    else begin
        mm_core_rd_select_d1 <= mm_core_rd_select_i;
    end
end

reg [WEIGHT_RAM_WIDTH-1:0]                 dout_to_mm_core;
always @( *) begin
    case (mm_core_rd_select_d1)
        READ_WEIGHT_QKV: dout_to_mm_core = weight_qkv_dout;
        READ_WEIGHT_E: dout_to_mm_core = weight_e_dout;
        READ_WEIGHT_H: dout_to_mm_core = weight_h_dout;
        READ_WEIGHT_M: dout_to_mm_core = weight_m_dout;
        READ_WEIGHT_O: dout_to_mm_core = weight_o_dout;
        READ_KEY:    dout_to_mm_core = k_buffer_dout;
        READ_VALUE:  dout_to_mm_core = v_buffer_dout;
        default:     dout_to_mm_core = 'd0;
    endcase
end
assign dout_to_mm_core_o = dout_to_mm_core;

endmodule
