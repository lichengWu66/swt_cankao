`timescale 1ns / 1ps

// `default_nettype none

module bias_buffer_cluster #(
    parameter BIAS_QKV_RAM_DEPTH = 'd72,
    parameter BIAS_E_RAM_DEPTH = 'd24,
    parameter BIAS_H_RAM_DEPTH = 'd48,
    parameter BIAS_M_RAM_DEPTH = 'd24,
    parameter BIAS_O_RAM_DEPTH = 'd24,
    parameter BIAS_RAM_WIDTH   = 'd256,
    parameter BW               = 'd8,
    parameter NUM_HEAD         = 'd24        
)(
    input wire                                        clk,
    input wire                                        rstn,

    input wire [$clog2(NUM_HEAD)-1:0]                 num_head_i,
    input wire [2:0]                                  stage_state_i,

    input wire [512-1:0]                              ddr_bias_din_i,
    input wire                                        ddr_bias_din_valid_i,
    input wire                                        block_compute_cmp_i,

    input wire                                        mm_core_rd_en_i,//from matmul compute control
    input wire [$clog2(BIAS_QKV_RAM_DEPTH)-1:0]       mm_core_rd_addr_i,//from matmul compute control
    input wire                                        mm_core_rd_cmp_i,//from matmul compute control
    input wire                                        mm_core_buffer_clear_i,//from matmul state control
    input wire [2:0]                                  mm_core_rd_select_i,//from matmul compute control,select which buffer to read
    input wire                                        bias_buffer_pop_valid_i,
    input wire                                        bias_buffer_rd_cmp_i,

    input wire                                        bias_qkv_rd_cmp_i,
    input wire                                        bias_e_rd_cmp_i,
    input wire                                        bias_h_rd_cmp_i,
    input wire                                        bias_m_rd_cmp_i,
    input wire                                        bias_o_rd_cmp_i,

    output wire [BIAS_RAM_WIDTH-1:0]                  dout_to_mm_core_o,
    output wire                                       mm_core_rd_allowed_o,
    output wire                                       bias_qkv_full_o,
    output wire                                       bias_e_full_o,
    output wire                                       bias_h_full_o,
    output wire                                       bias_m_full_o,
    output wire                                       bias_o_full_o,
    output wire                                       bias_o_buffer_full_o   
);

wire [BIAS_RAM_WIDTH-1:0]      bias_to_buffer;
wire  bias_qkv_wt_en_i;
wire  bias_qkv_wt_cmp_i;
wire  bias_e_wt_en_i;
wire  bias_e_wt_cmp_i;
wire  bias_h_wt_en_i;
wire  bias_h_wt_cmp_i;
wire  bias_m_wt_en_i;
wire  bias_m_wt_cmp_i;
wire  bias_o_wt_en_i;
wire  bias_o_wt_cmp_i;

ddr_in_bias_convert #(
    .DDR_DATA_WIDTH ( 'd512 ),
    .NUM_OCHL       ( 'd32  ),
    .BW             ( BW        ))
 u_ddr_in_bias_convert (
    .clk                     ( clk                 ),
    .rstn                    ( rstn                ),
    .ddr_din_i               ( ddr_bias_din_i      ),
    .ddr_din_valid_i         ( ddr_bias_din_valid_i),
    .bias_o_buffer_full_i    ( bias_o_full_o       ),
    .stage_state_i           ( stage_state_i       ),
    .block_compute_cmp_i     ( block_compute_cmp_i ),

    .bias_to_buffer_o        ( bias_to_buffer      ),
    .bias_qkv_wt_en_o        ( bias_qkv_wt_en_i    ),
    .bias_qkv_wt_cmp_o       ( bias_qkv_wt_cmp_i   ),
    .bias_e_wt_en_o          ( bias_e_wt_en_i      ),
    .bias_e_wt_cmp_o         ( bias_e_wt_cmp_i     ),
    .bias_h_wt_en_o          ( bias_h_wt_en_i      ),
    .bias_h_wt_cmp_o         ( bias_h_wt_cmp_i     ),
    .bias_m_wt_en_o          ( bias_m_wt_en_i      ),
    .bias_m_wt_cmp_o         ( bias_m_wt_cmp_i     ),
    .bias_o_wt_en_o          ( bias_o_wt_en_i      ),
    .bias_o_wt_cmp_o         ( bias_o_wt_cmp_i     ),

    .bias_o_buffer_full_o    ( bias_o_buffer_full_o)
);

localparam   READ_BIAS_QKV  ='d1;
localparam   READ_BIAS_E    ='d2;
localparam   READ_BIAS_H    ='d3;
localparam   READ_BIAS_M    ='d4;
localparam   READ_BIAS_O    ='d5;

reg                                  bias_qkv_mm_core_rd_en;
reg [$clog2(BIAS_QKV_RAM_DEPTH)-1:0] bias_qkv_mm_core_rd_addr;
reg                                  bias_qkv_mm_core_rd_cmp;
reg                                  bias_qkv_mm_core_buffer_clear;
reg                                  qkv_buffer_pop_valid;

always @( *) begin
    if(mm_core_rd_select_i==READ_BIAS_QKV)begin
        bias_qkv_mm_core_rd_en = mm_core_rd_en_i;
        bias_qkv_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(BIAS_QKV_RAM_DEPTH)-1:0];
        bias_qkv_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        bias_qkv_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        qkv_buffer_pop_valid = bias_buffer_pop_valid_i;
    end
    else begin
        bias_qkv_mm_core_rd_en = 'd0;
        bias_qkv_mm_core_rd_addr = 'd0;
        bias_qkv_mm_core_rd_cmp = 'd0;
        bias_qkv_mm_core_buffer_clear = 'd0;
        qkv_buffer_pop_valid = 'd0;
    end
end

wire [BIAS_RAM_WIDTH-1:0]       bias_qkv_dout;
wire                            bias_qkv_empty;


mm_bias_qkv_buffer #(
    .RAM_DEPTH ( BIAS_QKV_RAM_DEPTH  ),
    .RAM_WIDTH ( BIAS_RAM_WIDTH ),
    .BW        ( BW             ),
    .NUM_HEAD  ( NUM_HEAD       ))
 u_mm_bias_qkv_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),

    .num_head_i              ( num_head_i               ),
    .wt_en_i                 ( bias_qkv_wt_en_i         ),
    .wt_din_i                ( bias_to_buffer           ),
    .wt_cmp_i                ( bias_qkv_wt_cmp_i        ),
    .mm_core_rd_en_i         ( bias_qkv_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( bias_qkv_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( bias_qkv_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( bias_qkv_mm_core_buffer_clear   ),
    .qkv_buffer_pop_valid_i  ( qkv_buffer_pop_valid ),
    .qkv_buffer_rd_cmp_i     ( bias_qkv_rd_cmp_i    ),

    .dout_to_mm_core_o       ( bias_qkv_dout        ),
    // .mm_core_rd_allowed_o    ( mm_core_rd_allowed_o     ),
    .buffer_empty_o          ( bias_qkv_empty             ),
    .buffer_full_o           ( bias_qkv_full_o            )
);

reg                                  bias_e_mm_core_rd_en;
reg [$clog2(BIAS_E_RAM_DEPTH)-1:0]   bias_e_mm_core_rd_addr;
reg                                  bias_e_mm_core_rd_cmp;
reg                                  bias_e_mm_core_buffer_clear;
reg                                  e_buffer_pop_valid;
reg                                  e_bias_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_BIAS_E)begin
        bias_e_mm_core_rd_en = mm_core_rd_en_i;
        bias_e_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(BIAS_E_RAM_DEPTH)-1:0];
        bias_e_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        bias_e_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        e_buffer_pop_valid = bias_buffer_pop_valid_i;
        e_bias_buffer_rd_cmp = bias_buffer_rd_cmp_i;
    end
    else begin
        bias_e_mm_core_rd_en = 'd0;
        bias_e_mm_core_rd_addr = 'd0;
        bias_e_mm_core_rd_cmp = 'd0;
        bias_e_mm_core_buffer_clear = 'd0;
        e_buffer_pop_valid = 'd0;
        e_bias_buffer_rd_cmp = 'd0;
    end
end

wire [BIAS_RAM_WIDTH-1:0]       bias_e_dout;
wire                            bias_e_empty;


mm_bias_e_buffer #(
    .RAM_DEPTH ( BIAS_E_RAM_DEPTH  ),
    .RAM_WIDTH ( BIAS_RAM_WIDTH ),
    .BW        ( BW             ))
 u_mm_bias_e_buffer (
    .clk                     ( clk                           ),
    .rstn                    ( rstn                          ),
    .wt_en_i                 ( bias_e_wt_en_i                ),
    .wt_din_i                ( bias_to_buffer                ),
    .wt_cmp_i                ( bias_e_wt_cmp_i               ),
    .mm_core_rd_en_i         ( bias_e_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( bias_e_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( bias_e_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( bias_e_mm_core_buffer_clear   ),
    .e_buffer_pop_valid_i    ( e_buffer_pop_valid ),
    .e_bias_buffer_rd_cmp_i  ( bias_e_rd_cmp_i ),
    // .e_buffer_rd_cmp_i       ( bias_e_rd_cmp_i      ),

    .dout_to_mm_core_o       ( bias_e_dout        ),
    .buffer_empty_o          ( bias_e_empty             ),
    .buffer_full_o           ( bias_e_full_o            )
);

reg                                  bias_h_mm_core_rd_en;
reg [$clog2(BIAS_H_RAM_DEPTH)-1:0]   bias_h_mm_core_rd_addr;
reg                                  bias_h_mm_core_rd_cmp;
reg                                  bias_h_mm_core_buffer_clear;
reg                                  h_buffer_pop_valid;
reg                                  h_bias_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_BIAS_H)begin
        bias_h_mm_core_rd_en = mm_core_rd_en_i;
        bias_h_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(BIAS_H_RAM_DEPTH)-1:0];
        bias_h_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        bias_h_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        h_buffer_pop_valid = bias_buffer_pop_valid_i;
        h_bias_buffer_rd_cmp = bias_buffer_rd_cmp_i;
    end
    else begin
        bias_h_mm_core_rd_en = 'd0;
        bias_h_mm_core_rd_addr = 'd0;
        bias_h_mm_core_rd_cmp = 'd0;
        bias_h_mm_core_buffer_clear = 'd0;
        h_buffer_pop_valid = 'd0;
        h_bias_buffer_rd_cmp = 'd0;
    end
end

wire [BIAS_RAM_WIDTH-1:0]       bias_h_dout;
wire                            bias_h_empty;


mm_bias_h_buffer #(
    .RAM_DEPTH ( BIAS_H_RAM_DEPTH  ),
    .RAM_WIDTH ( BIAS_RAM_WIDTH ),
    .BW        ( BW             ))
 u_mm_bias_h_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .wt_en_i                 ( bias_h_wt_en_i         ),
    .wt_din_i                ( bias_to_buffer         ),
    .wt_cmp_i                ( bias_h_wt_cmp_i               ),
    .mm_core_rd_en_i         ( bias_h_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( bias_h_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( bias_h_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( bias_h_mm_core_buffer_clear   ),
    .h_buffer_pop_valid_i    ( h_buffer_pop_valid            ),
    .h_bias_buffer_rd_cmp_i    ( bias_h_rd_cmp_i ),
    // .h_buffer_rd_cmp_i       ( bias_h_rd_cmp_i      ),

    .dout_to_mm_core_o       ( bias_h_dout        ),
    .buffer_empty_o          ( bias_h_empty             ),
    .buffer_full_o           ( bias_h_full_o            )
);

reg                                  bias_m_mm_core_rd_en;
reg [$clog2(BIAS_M_RAM_DEPTH)-1:0]   bias_m_mm_core_rd_addr;
reg                                  bias_m_mm_core_rd_cmp;
reg                                  bias_m_mm_core_buffer_clear;
reg                                  m_buffer_pop_valid;
reg                                  m_bias_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_BIAS_M)begin
        bias_m_mm_core_rd_en = mm_core_rd_en_i;
        bias_m_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(BIAS_M_RAM_DEPTH)-1:0];
        bias_m_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        bias_m_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        m_buffer_pop_valid = bias_buffer_pop_valid_i;
        m_bias_buffer_rd_cmp = bias_buffer_rd_cmp_i;
    end
    else begin
        bias_m_mm_core_rd_en = 'd0;
        bias_m_mm_core_rd_addr = 'd0;
        bias_m_mm_core_rd_cmp = 'd0;
        bias_m_mm_core_buffer_clear = 'd0;
        m_buffer_pop_valid = 'd0;
        m_bias_buffer_rd_cmp = 'd0;
    end
end

wire [BIAS_RAM_WIDTH-1:0]       bias_m_dout;
wire                            bias_m_empty;


mm_bias_m_buffer #(
    .RAM_DEPTH ( BIAS_M_RAM_DEPTH  ),
    .RAM_WIDTH ( BIAS_RAM_WIDTH ),
    .BW        ( BW             ))
 u_mm_bias_m_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .wt_en_i                 ( bias_m_wt_en_i         ),
    .wt_din_i                ( bias_to_buffer         ),
    .wt_cmp_i                ( bias_m_wt_cmp_i               ),
    .mm_core_rd_en_i         ( bias_m_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( bias_m_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( bias_m_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( bias_m_mm_core_buffer_clear   ),
    .m_buffer_pop_valid_i    ( m_buffer_pop_valid            ),
    .m_bias_buffer_rd_cmp_i    ( bias_m_rd_cmp_i ),
    // .m_buffer_rd_cmp_i       ( bias_m_rd_cmp_i      ),

    .dout_to_mm_core_o       ( bias_m_dout        ),
    .buffer_empty_o          ( bias_m_empty             ),
    .buffer_full_o           ( bias_m_full_o            )
);

reg                                  bias_o_mm_core_rd_en;
reg [$clog2(BIAS_O_RAM_DEPTH)-1:0]   bias_o_mm_core_rd_addr;
reg                                  bias_o_mm_core_rd_cmp;
reg                                  bias_o_mm_core_buffer_clear;
reg                                  o_buffer_pop_valid;
reg                                  o_bias_buffer_rd_cmp;

always @( *) begin
    if(mm_core_rd_select_i==READ_BIAS_O)begin
        bias_o_mm_core_rd_en = mm_core_rd_en_i;
        bias_o_mm_core_rd_addr = mm_core_rd_addr_i[$clog2(BIAS_O_RAM_DEPTH)-1:0];
        bias_o_mm_core_rd_cmp = mm_core_rd_cmp_i;  
        bias_o_mm_core_buffer_clear = mm_core_buffer_clear_i; 
        o_buffer_pop_valid = bias_buffer_pop_valid_i;
        o_bias_buffer_rd_cmp = bias_buffer_rd_cmp_i;
    end
    else begin
        bias_o_mm_core_rd_en = 'd0;
        bias_o_mm_core_rd_addr = 'd0;
        bias_o_mm_core_rd_cmp = 'd0;
        bias_o_mm_core_buffer_clear = 'd0;
        o_buffer_pop_valid = 'd0;
        o_bias_buffer_rd_cmp = 'd0;
    end
end

wire [BIAS_RAM_WIDTH-1:0]       bias_o_dout;
wire                            bias_o_empty;


mm_bias_o_buffer #(
    .RAM_DEPTH ( BIAS_O_RAM_DEPTH  ),
    .RAM_WIDTH ( BIAS_RAM_WIDTH ),
    .BW        ( BW             ))
 u_mm_bias_o_buffer (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .wt_en_i                 ( bias_o_wt_en_i         ),
    .wt_din_i                ( bias_to_buffer         ),
    .wt_cmp_i                ( bias_o_wt_cmp_i               ),
    .mm_core_rd_en_i         ( bias_o_mm_core_rd_en          ),
    .mm_core_rd_addr_i       ( bias_o_mm_core_rd_addr        ),
    .mm_core_rd_cmp_i        ( bias_o_mm_core_rd_cmp         ),
    .mm_core_buffer_clear_i  ( bias_o_mm_core_buffer_clear   ),
    .o_buffer_pop_valid_i    ( o_buffer_pop_valid            ),
    .o_bias_buffer_rd_cmp_i    ( bias_o_rd_cmp_i ),
    // .o_buffer_rd_cmp_i       ( bias_o_rd_cmp_i      ),

    .dout_to_mm_core_o       ( bias_o_dout        ),
    .buffer_empty_o          ( bias_o_empty             ),
    .buffer_full_o           ( bias_o_full_o            )
);

reg mm_core_rd_allowed;
always @( *) begin
    case (mm_core_rd_select_i)
        READ_BIAS_QKV:begin
            mm_core_rd_allowed = (!bias_qkv_empty)? 1'b1:1'b0;
        end
        READ_BIAS_E:begin
            mm_core_rd_allowed = (!bias_e_empty)? 1'b1:1'b0;
        end
        READ_BIAS_H:begin
            mm_core_rd_allowed = (!bias_h_empty)? 1'b1:1'b0;
        end
        READ_BIAS_M:begin
            mm_core_rd_allowed = (!bias_m_empty)? 1'b1:1'b0;
        end
        READ_BIAS_O:begin
            mm_core_rd_allowed = (!bias_o_empty)? 1'b1:1'b0;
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

reg [BIAS_RAM_WIDTH-1:0]                 dout_to_mm_core;
always @( *) begin
    case (mm_core_rd_select_d1)
        READ_BIAS_QKV:  dout_to_mm_core = bias_qkv_dout;
        READ_BIAS_E  :  dout_to_mm_core = bias_e_dout;
        READ_BIAS_H  :  dout_to_mm_core = bias_h_dout;
        READ_BIAS_M  :  dout_to_mm_core = bias_m_dout;
        READ_BIAS_O  :  dout_to_mm_core = bias_o_dout;
        default:        dout_to_mm_core = 'd0;
    endcase
end
assign dout_to_mm_core_o = dout_to_mm_core;


endmodule //bias_buffer_cluster