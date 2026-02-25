`timescale 1ns / 1ps

// `default_nettype none

module top_compute #(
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
    parameter SM_LENGTH          = 'd49,
    parameter URAM_WIDTH         = 'd64,
    parameter URAM_ADDR_WIDTH    = 'd20,
    parameter DDR_WIDTH          = 'd512 
)(
    input wire                                   clk,
    input wire                                   rstn,

    input wire [DDR_WIDTH-1:0]                   ddr_weight_din_i,
    input wire                                   ddr_weight_din_valid_i,
    input wire [DDR_WIDTH-1:0]                   ddr_bias_din_i,
    input wire                                   ddr_bias_din_valid_i,
    input wire [DDR_WIDTH-1:0]                   ddr_re_bias_din_i,
    input wire                                   ddr_re_bias_din_valid_i,
    //网口相关
    input  wire                                  init_img_rdy,
    input  wire                                  BRAM_PORTA_0_en_i,
    input  wire                                  ext_wr_en_i,
    input  wire [URAM_ADDR_WIDTH-1 : 0]          ext_wr_addr_i, 
    input  wire [URAM_WIDTH-1 : 0]               ext_wr_dinb_i,
    input  wire                                  eth_rx_ready_i,
    output wire                                  eth_rx_start_o,
    output wire                                  final_rx_start_o,
    output wire [URAM_WIDTH-1:0]                 eth_wr_dout_o,
    //ddr request
    output wire                                  ddr_weight_request_o,
    output wire                                  ddr_bias_request_o,
    output wire                                  ddr_relative_bias_request_o
    // for test
    // output wire [NUM_PATCH*NUM_ICHL*BW-1:0]      fea_block_din_o,
    // output wire                                  fea_block_din_valid_o,
    // output wire [NUM_PATCH*NUM_ICHL*BW-1:0]      fea_block_dout_o,
    // output wire                                  fea_block_dout_valid_o,
    // output wire [URAM_WIDTH-1:0]                 uram_dout_o,
    // output wire                                  uram_dout_valid_o
);

wire    weight_qkv_full;
wire    weight_e_full;
wire    weight_h_full;
wire    weight_m_full;
wire    weight_o_full;
wire    bias_qkv_full;
wire    bias_e_full;
wire    bias_h_full;
wire    bias_m_full;
wire    bias_o_full;
wire    relative_bias_full;  
// assign ddr_weight_request_o = weight_qkv_full|weight_e_full|weight_h_full|weight_m_full|weight_o_full;
// assign ddr_bias_request_o = bias_qkv_full|bias_e_full|bias_h_full|bias_m_full|bias_o_full;
assign ddr_weight_request_o = weight_qkv_full&weight_e_full&weight_h_full&weight_m_full&weight_o_full;
assign ddr_bias_request_o = bias_qkv_full&bias_e_full&bias_h_full&bias_m_full&bias_o_full;
assign ddr_relative_bias_request_o = relative_bias_full;

wire [2:0]   stage_state;
wire [2:0]   block_state;

wire [NUM_PATCH*NUM_ICHL*BW-1:0]       fea_block_din;
wire                                   fea_block_din_valid;
wire [NUM_PATCH*NUM_ICHL*BW-1:0]       fea_block_dout;
wire                                   fea_block_dout_valid;
wire                                   fe_buffer_wt_allowed;

wire [URAM_WIDTH-1:0]     uram_dout_to_compute;
wire                      uram_dout_to_compute_valid;
wire [2*URAM_WIDTH-1:0]   uram_din_from_compute;
wire                      uram_din_from_compute_valid;

wire                      one_window_compute_cmp;
wire                      qkv_compute_cmp;
reg                       block_occupied;

// assign fea_block_din_o = fea_block_din;
// assign fea_block_din_valid_o = fea_block_din_valid;
// assign fea_block_dout_o = fea_block_dout;
// assign fea_block_dout_valid_o = fea_block_dout_valid;
// assign uram_dout_o = uram_dout_to_compute;
// assign uram_dout_valid_o = uram_dout_to_compute_valid;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        block_occupied <= 1'b0;
    end
    else if(uram_dout_to_compute_valid)begin
        block_occupied <= 1'b1;
    end
    else if(qkv_compute_cmp)begin
        block_occupied <= 1'b0;
    end
end

wire                                   weight_o_buffer_full;
wire                                   bias_o_buffer_full;
wire                                   input_buffer_full_o;
wire                                   o_buffer_full_o;
// wire                                   block_compute_cmp;

wire [3:0]                             network_state;

assign fe_buffer_wt_allowed = ~(input_buffer_full_o&o_buffer_full_o);

feat_data_ctrl #(
    .URAM_DATA_WIDTH ( URAM_WIDTH ),
    .URAM_ADDR_WIDTH ( 'd20       ),
    .ROM_ADDR_WIDTH  ( 'd14       ))
 u_feat_data_ctrl (
    .clk                        ( clk                      ),
    .rst_n                      ( rstn                     ),
    .init_img_rdy               ( init_img_rdy             ),
    .BRAM_PORTA_0_en_i          (BRAM_PORTA_0_en_i),
    .ext_wr_en_i                ( ext_wr_en_i              ),
    .ext_wr_addr_i              ( ext_wr_addr_i            ),
    .ext_wr_dinb_i              ( ext_wr_dinb_i            ),
    .eth_rx_ready_i             (eth_rx_ready_i            ),
    .eth_rx_start_o             (eth_rx_start_o            ),
    .final_rx_start_o           ( final_rx_start_o         ),
    .eth_wr_dout_o              (eth_wr_dout_o ),
    
    .block_occupied_i           ( block_occupied           ),
    .wr_buffer_wr_en_i          ( uram_din_from_compute_valid),
    .wr_buffer_wr_data_i        ( uram_din_from_compute     ),
    .rd_buffer_rd_data_vaild_o  ( uram_dout_to_compute_valid),
    .rd_buffer_rd_data_o        ( uram_dout_to_compute      ),
    .state_o                    ( network_state             )
);

// ila_uram_dout ila_uram_dout_inst (
// 	.clk(clk), // input wire clk

// 	.probe0(uram_din_from_compute_valid), // input wire [0:0]  probe0  
// 	.probe1(uram_din_from_compute) // input wire [0:0]  probe1 
// );


reg [2:0]  network_stage_state;
reg [2:0]  network_block_state;
always @( *) begin
    case (network_state)
        'd1:  begin network_stage_state = 'd1; network_block_state = 'd0; end
        'd2:  begin network_stage_state = 'd1; network_block_state = 'd1; end
        'd3:  begin network_stage_state = 'd2; network_block_state = 'd0; end
        'd4:  begin network_stage_state = 'd2; network_block_state = 'd1; end
        'd5:  begin network_stage_state = 'd3; network_block_state = 'd0; end
        'd6:  begin network_stage_state = 'd3; network_block_state = 'd1; end
        'd7:  begin network_stage_state = 'd3; network_block_state = 'd2; end
        'd8:  begin network_stage_state = 'd3; network_block_state = 'd3; end
        'd9:  begin network_stage_state = 'd3; network_block_state = 'd4; end
        'd10: begin network_stage_state = 'd3; network_block_state = 'd5; end
        'd11: begin network_stage_state = 'd4; network_block_state = 'd0; end
        'd12: begin network_stage_state = 'd4; network_block_state = 'd1; end
        default: begin network_stage_state = 'd0; network_block_state = 'd0; end
    endcase
end

// assign block_in_test_valid = ((network_stage_state=='d2)&&(network_block_state=='d0))? fea_block_din_valid:1'b0;

uram_in_convert #(
    .DATA_WIDTH       (URAM_WIDTH  ),
    .NUM_PATCH        (NUM_PATCH   ),
    .NUM_ICHL         (NUM_ICHL    ),
    .BW               (BW          ),
    .RAM_WIDTH        ('d128       ),
    .NUM_RAM_BANK     (NUM_PATCH   )
) u_uram_in_convert (
    .clk                 (clk                     ),
    .rstn                (rstn                    ),
          
    .stage_state_i       (stage_state[1:0]           ),
    .block_state_i       (block_state[1:0]           ),
    .din_i               (uram_dout_to_compute       ),
    .din_valid_i         (uram_dout_to_compute_valid ),
    // .din_start_i         (din_start_i             ),
    .ilb_wt_allowed_i    ( fe_buffer_wt_allowed      ),

    .fe_din_o            (fea_block_din           ),
    .fe_din_valid_o      (fea_block_din_valid     ),
    // .fe_one_window_cmp_o (fe_one_window_cmp),

    .buffer_empty_o      (            ),
    .buffer_full_o       (            )
);

// wire block_out_test_valid;

top_block #(
    .INPUT_RAM_DEPTH         ( 'd1344 ),
    .WEIGHT_RAM_DEPTH        ( 'd3456 ),
    .BIAS_RAM_DEPTH          ( 'd72 ),
    .NUM_PATCH               ( 'd7 ),
    .NUM_ICHL                ( 'd16 ),
    .NUM_OCHL                ( 'd32 ),
    .NUM_PATCH_GROUP         ( 'd7 ),
    .NUM_ICHL_GROUP          ( 'd96 ),
    .NUM_OCHL_GROUP          ( 'd48 ),
    .NUM_HEAD                ( 'd24 ),
    .BW                      ( 'd8 ),
    .SM_LENGTH               ( 'd49 )
)u_top_block(
    .clk                     ( clk                     ),
    .rstn                    ( rstn                    ),
    // .compute_start_i         ( compute_start_i         ),
    // .ilb_rd_allowed_i        ( ilb_rd_allowed_i        ),
    .block_din_i             ( fea_block_din           ),
    .block_din_valid_i       ( fea_block_din_valid     ),
    .ddr_weight_din_i        ( ddr_weight_din_i        ),
    .ddr_weight_din_valid_i  ( ddr_weight_din_valid_i  ),
    .ddr_bias_din_i          ( ddr_bias_din_i          ),
    .ddr_bias_din_valid_i    ( ddr_bias_din_valid_i    ),
    .ddr_re_bias_din_i       ( ddr_re_bias_din_i       ),
    .ddr_re_bias_din_valid_i ( ddr_re_bias_din_valid_i ),
    .network_stage_state_i   ( network_stage_state     ),
    .network_block_state_i   ( network_block_state     ),

    .stage_state_o           ( stage_state             ),
    .block_state_o           ( block_state             ),
    .one_window_compute_cmp_o( one_window_compute_cmp  ),
    .input_buffer_full_o     ( input_buffer_full_o     ),//revised
    .o_buffer_full_o         ( o_buffer_full_o         ),
    // .input_buffer_full_pre_o ( input_buffer_full_pre_o ),
    .weight_qkv_full_o       ( weight_qkv_full         ),
    .weight_e_full_o         ( weight_e_full           ),
    .weight_h_full_o         ( weight_h_full           ),
    .weight_m_full_o         ( weight_m_full           ),
    .weight_o_full_o         ( weight_o_buffer_full    ),
    .bias_qkv_full_o         ( bias_qkv_full           ),
    .bias_e_full_o           ( bias_e_full             ),
    .bias_h_full_o           ( bias_h_full             ),
    .bias_m_full_o           ( bias_m_full             ),
    .bias_o_full_o           ( bias_o_buffer_full      ),
    .relative_bias_full_o    ( relative_bias_full      ),

    .block_dout_o            ( fea_block_dout          ),
    .block_dout_valid_o      ( fea_block_dout_valid    ),

    .qkv_compute_cmp_o       ( qkv_compute_cmp       ),
    // .block_compute_cmp_o     ( block_compute_cmp     ),
    .weight_o_buffer_full_o  ( weight_o_full          ),
    .bias_o_buffer_full_o    ( bias_o_full            )

    // .block_out_test_valid    ( block_out_test_valid  )
);

uram_out_convert #(
    .DATA_WIDTH   (URAM_WIDTH),
    .NUM_PATCH    (NUM_PATCH),
    .NUM_ICHL     (NUM_ICHL),
    .BW           (BW),
    .RAM_WIDTH    ('d128),
    .NUM_RAM_BANK (NUM_PATCH)
) u_uram_out_convert (
    .clk                   (clk                    ),
    .rstn                  (rstn                   ),
      
    .stage_state_i         (network_stage_state    ),
    .din_i                 (fea_block_dout         ),
    .din_valid_i           (fea_block_dout_valid   ),
    // .fifo_rd_allowed_i  (fifo_rd_allowed_i   ),

    .dout_o             (uram_din_from_compute       ),
    .dout_valid_o       (uram_din_from_compute_valid )
);



endmodule //top_compute

