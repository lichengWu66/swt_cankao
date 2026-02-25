//Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2020.2 (win64) Build 3064766 Wed Nov 18 09:12:45 MST 2020
//Date        : Mon Jan 13 21:01:06 2025
//Host        : LAPTOP-CEUP9426 running 64-bit major release  (build 9200)
//Command     : generate_target design_vu7p_wrapper.bd
//Design      : design_vu7p_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps
// `default_nettype none
module top_acc_pcie
(   
  c0_ddr4_act_n,
  c0_ddr4_adr,
  c0_ddr4_ba,
  c0_ddr4_bg,
  c0_ddr4_ck_c,
  c0_ddr4_ck_t,
  c0_ddr4_cke,
  c0_ddr4_cs_n,
  c0_ddr4_dm_n,
  c0_ddr4_dq,
  c0_ddr4_dqs_c,
  c0_ddr4_dqs_t,
  c0_ddr4_odt,
  c0_ddr4_reset_n,
  c0_sys_clk_n,
  c0_sys_clk_p,
  diff_clock_rtl_0_clk_n,
  diff_clock_rtl_0_clk_p,
  pcie_7x_mgt_rtl_0_rxn,
  pcie_7x_mgt_rtl_0_rxp,
  pcie_7x_mgt_rtl_0_txn,
  pcie_7x_mgt_rtl_0_txp,
  clk_p,
  clk_n,
  reset_rtl_0);
  
  output c0_ddr4_act_n;
  output [16:0]c0_ddr4_adr;
  output [1:0]c0_ddr4_ba;
  output [0:0]c0_ddr4_bg;
  output [0:0]c0_ddr4_ck_c;
  output [0:0]c0_ddr4_ck_t;
  output [0:0]c0_ddr4_cke;
  output [0:0]c0_ddr4_cs_n;
  inout [8:0]c0_ddr4_dm_n;
  inout [71:0]c0_ddr4_dq;
  inout [8:0]c0_ddr4_dqs_c;
  inout [8:0]c0_ddr4_dqs_t;
  output [0:0]c0_ddr4_odt;
  output c0_ddr4_reset_n;
  input c0_sys_clk_n;
  input c0_sys_clk_p;
  input [0:0]diff_clock_rtl_0_clk_n;
  input [0:0]diff_clock_rtl_0_clk_p;
  input [15:0]pcie_7x_mgt_rtl_0_rxn;
  input [15:0]pcie_7x_mgt_rtl_0_rxp;
  output [15:0]pcie_7x_mgt_rtl_0_txn;
  output [15:0]pcie_7x_mgt_rtl_0_txp;
  input reset_rtl_0;
  input clk_p;
  input clk_n;
 //URAM signals
  wire [22:0]BRAM_PORTA_0_addr;
  wire BRAM_PORTA_0_clk;
  wire [63:0]BRAM_PORTA_0_din;
  wire [63:0]BRAM_PORTA_0_dout;
  wire BRAM_PORTA_0_en;
  wire BRAM_PORTA_0_rst;
  wire [7:0]BRAM_PORTA_0_we;
 //AXI_lite ram signals  
  wire [15:0]BRAM_PORTA_1_addr;
  wire BRAM_PORTA_1_clk;
  wire [31:0]BRAM_PORTA_1_din;
  wire [31:0]BRAM_PORTA_1_dout;
  wire BRAM_PORTA_1_en;
  wire BRAM_PORTA_1_rst;
  wire [3:0]BRAM_PORTA_1_we;

  wire [63:0]S01_AXI_0_araddr;
  wire [1:0]S01_AXI_0_arburst;
  wire [3:0]S01_AXI_0_arcache;
  wire [7:0]S01_AXI_0_arlen;
  wire [0:0]S01_AXI_0_arlock;
  wire [2:0]S01_AXI_0_arprot;
  wire [3:0]S01_AXI_0_arqos;
  wire S01_AXI_0_arready;
  wire [2:0]S01_AXI_0_arsize;
  wire S01_AXI_0_arvalid;
  wire [511:0]S01_AXI_0_rdata;
  wire S01_AXI_0_rlast;
  wire S01_AXI_0_rready;
  wire [1:0]S01_AXI_0_rresp;
  wire S01_AXI_0_rvalid;
  wire sys_clk;
  wire c0_ddr4_act_n;
  wire [16:0]c0_ddr4_adr;
  wire [1:0]c0_ddr4_ba;
  wire [0:0]c0_ddr4_bg;
  wire [0:0]c0_ddr4_ck_c;
  wire [0:0]c0_ddr4_ck_t;
  wire [0:0]c0_ddr4_cke;
  wire [0:0]c0_ddr4_cs_n;
  wire [8:0]c0_ddr4_dm_n;
  wire [71:0]c0_ddr4_dq;
  wire [8:0]c0_ddr4_dqs_c;
  wire [8:0]c0_ddr4_dqs_t;
  wire [0:0]c0_ddr4_odt;
  wire c0_ddr4_reset_n;
  wire c0_sys_clk_n;
  wire c0_sys_clk_p;
  wire [0:0]diff_clock_rtl_0_clk_n;
  wire [0:0]diff_clock_rtl_0_clk_p;
  wire [15:0]pcie_7x_mgt_rtl_0_rxn;
  wire [15:0]pcie_7x_mgt_rtl_0_rxp;
  wire [15:0]pcie_7x_mgt_rtl_0_txn;
  wire [15:0]pcie_7x_mgt_rtl_0_txp;
  wire reset_rtl_0;

  design_1 design_1_i
       (.BRAM_PORTA_0_addr(BRAM_PORTA_0_addr),
        .BRAM_PORTA_0_clk(BRAM_PORTA_0_clk),
        .BRAM_PORTA_0_din(BRAM_PORTA_0_din),
        .BRAM_PORTA_0_dout(BRAM_PORTA_0_dout),
        .BRAM_PORTA_0_en(BRAM_PORTA_0_en),
        .BRAM_PORTA_0_rst(BRAM_PORTA_0_rst),
        .BRAM_PORTA_0_we(BRAM_PORTA_0_we),
        .BRAM_PORTA_1_addr(BRAM_PORTA_1_addr),
        .BRAM_PORTA_1_clk(BRAM_PORTA_1_clk),
        .BRAM_PORTA_1_din(BRAM_PORTA_1_din),
        .BRAM_PORTA_1_dout(BRAM_PORTA_1_dout),
        .BRAM_PORTA_1_en(BRAM_PORTA_1_en),
        .BRAM_PORTA_1_rst(BRAM_PORTA_1_rst),
        .BRAM_PORTA_1_we(BRAM_PORTA_1_we),
        .S01_AXI_0_araddr(S01_AXI_0_araddr),
        .S01_AXI_0_arburst(S01_AXI_0_arburst),
        .S01_AXI_0_arcache(S01_AXI_0_arcache),
        .S01_AXI_0_arlen(S01_AXI_0_arlen),
        .S01_AXI_0_arlock(S01_AXI_0_arlock),
        .S01_AXI_0_arprot(S01_AXI_0_arprot),
        .S01_AXI_0_arqos(S01_AXI_0_arqos),
        .S01_AXI_0_arready(S01_AXI_0_arready),
        .S01_AXI_0_arsize(S01_AXI_0_arsize),
        .S01_AXI_0_arvalid(S01_AXI_0_arvalid),
        .S01_AXI_0_rdata(S01_AXI_0_rdata),
        .S01_AXI_0_rlast(S01_AXI_0_rlast),
        .S01_AXI_0_rready(S01_AXI_0_rready),
        .S01_AXI_0_rresp(S01_AXI_0_rresp),
        .S01_AXI_0_rvalid(S01_AXI_0_rvalid),
        .c0_ddr4_act_n(c0_ddr4_act_n),
        .c0_ddr4_adr(c0_ddr4_adr),
        .c0_ddr4_ba(c0_ddr4_ba),
        .c0_ddr4_bg(c0_ddr4_bg),
        .c0_ddr4_ck_c(c0_ddr4_ck_c),
        .c0_ddr4_ck_t(c0_ddr4_ck_t),
        .c0_ddr4_cke(c0_ddr4_cke),
        .c0_ddr4_cs_n(c0_ddr4_cs_n),
        .c0_ddr4_dm_n(c0_ddr4_dm_n),
        .c0_ddr4_dq(c0_ddr4_dq),
        .c0_ddr4_dqs_c(c0_ddr4_dqs_c),
        .c0_ddr4_dqs_t(c0_ddr4_dqs_t),
        .c0_ddr4_odt(c0_ddr4_odt),
        .c0_ddr4_reset_n(c0_ddr4_reset_n),
        .c0_sys_clk_n(c0_sys_clk_n),
        .c0_sys_clk_p(c0_sys_clk_p),
        .CLK_IN1_D_0_clk_n(clk_n),
        .CLK_IN1_D_0_clk_p(clk_p),
        .diff_clock_rtl_0_clk_n(diff_clock_rtl_0_clk_n),
        .diff_clock_rtl_0_clk_p(diff_clock_rtl_0_clk_p),
        .pcie_7x_mgt_rtl_0_rxn(pcie_7x_mgt_rtl_0_rxn),
        .pcie_7x_mgt_rtl_0_rxp(pcie_7x_mgt_rtl_0_rxp),
        .pcie_7x_mgt_rtl_0_txn(pcie_7x_mgt_rtl_0_txn),
        .pcie_7x_mgt_rtl_0_txp(pcie_7x_mgt_rtl_0_txp),
        .reset_rtl_0(reset_rtl_0),
        .sys_clk(sys_clk));

/******************************  parameters    ************************************/
parameter   DDR_DATA_WIDTH         = 512        ;
parameter   DDR_ADDR_WIDTH         = 29         ;
parameter   URAM_ADDR_WIDTH        = 20         ;
parameter   URAM_DATA_WIDTH        = 64         ;
parameter   ETH_DATA_WIDTH         = 64         ;
parameter   ETH_RX_WEIGHT_NUM      = 27944832   ;//all parameter num of bytes
parameter   ETH_RX_FE_NUM          = 2709504    ;//num of bytes of feature
parameter   TX_LENGTH              = 1024       ; //bytes
parameter   ETH_TX_READ_NUM_SINGLE = 1024*8/64  ;
parameter   ETH_TX_URAM_DEPTH      = 338688     ;

localparam  INPUT_RAM_DEPTH        = 'd1344     ; //max input buffer depth
localparam  WEIGHT_RAM_DEPTH       = 'd4608     ; //max weight buffer depth
localparam  BIAS_RAM_DEPTH         = 'd96       ;   //max bias buffer depth
localparam  NUM_PATCH              = 'd7        ;    // input tile:7*16   weight tile:16*32   output tile:7*32 
localparam  NUM_ICHL               = 'd16       ;
localparam  NUM_OCHL               = 'd32       ;
localparam  NUM_PATCH_GROUP        = 'd7        ;   // 49/7      max_patch/tile_patch
localparam  NUM_ICHL_GROUP         = 'd192      ; // 3072/16   max_ichal/tile_ichal
localparam  NUM_OCHL_GROUP         = 'd96       ; // 3072/32   max_ochal/tile_ochal
localparam  NUM_HEAD               = 'd24       ;  // max head num
localparam  BW                     = 'd8        ;    //input and output bitwidth
localparam  SM_LENGTH              = 'd49       ;
parameter   AXI_ADDR               = 'd64;
/*******************************************************************************/
wire rstn;
asyn_reset_syn_release  u_asyn_reset_syn_release (
    .clk                     ( sys_clk     ),
    .rstn_asyn               ( reset_rtl_0 ),

    .rstn_syn_o              ( rstn        )
);


/******************************************* ddr swith ***********************************/
reg pcie_2_weight_done;
always @(posedge sys_clk or negedge rstn) begin
  if (!rstn) begin
    pcie_2_weight_done <= 'd0;
  end
  else if (BRAM_PORTA_1_we!='d0) begin
    pcie_2_weight_done <= 'd1;
  end
end



/***************************************************************************************/

/******************************************* URAM swith ***********************************/
/******************************************* URAM swith ***********************************/
reg [24:0] fe_num_cnt;
always @(posedge sys_clk or negedge rstn) begin
  if (!rstn) begin
    fe_num_cnt <= 'd0;
  end
  else if (BRAM_PORTA_0_en&&(BRAM_PORTA_0_we=='hff)) begin
    fe_num_cnt <= (fe_num_cnt>='d338687)?'d0:fe_num_cnt + 'd1;
  end
end
//reg pcie_2_fe_done;
//always @(posedge sys_clk or negedge rstn) begin
//  if (!rstn) begin
//    pcie_2_fe_done <= 'd0;
//  end
//  else if (fe_num_cnt>='d338688) begin //num bytes of fe / 8
//    pcie_2_fe_done <= 'd1;
//  end
//  else begin
//    pcie_2_fe_done <= 'd0;
//  end
//end
wire pcie_2_fe_done;
assign pcie_2_fe_done = (fe_num_cnt>='d338687)?1'b1:1'b0;
/***************************************************************************************/
wire [1:0]                  load_flag           ;
wire                        core_2_ctrl_rd_req  ;
wire                        ctrl_2_trans_rd_req ;
wire [AXI_ADDR-1:0]         ctrl_2_trans_rd_addr;
wire [DDR_ADDR_WIDTH-1:0]   ctrl_2_trans_rd_len ;
wire                        trans_2_ctrl_rd_done;
wire                        send_2_pc_start     ;
wire                        all_compute_cmp;

wire                        trans_2_AXI_rd_req  ;               
wire  [10-1:0]              trans_2_AXI_rd_len  ;       
wire  [AXI_ADDR-1:0]        tans_2_AXI_rd_addr  ; 
wire                        RD_DONE;
wire  [511:0]               RD_FIFO_DATA;
wire                        RD_FIFO_WE;
wire                        RD_READY;

wire [DDR_DATA_WIDTH-1:0]   trans_2_core_weight_data ;
wire                        trans_2_core_weight_wr_en;
reg  [DDR_DATA_WIDTH-1:0]   ddr_weight_din         ;
reg                         ddr_weight_din_valid   ;
reg  [DDR_DATA_WIDTH-1:0]   ddr_bias_din           ;
reg                         ddr_bias_din_valid     ;
reg  [DDR_DATA_WIDTH-1:0]   ddr_re_bias_din        ;
reg                         ddr_re_bias_din_valid  ;
always @(*) begin
  case (load_flag)
    'd1 : begin
      ddr_weight_din        = trans_2_core_weight_data ;
      ddr_weight_din_valid  = trans_2_core_weight_wr_en;
      ddr_bias_din         = 'd0              ;
      ddr_bias_din_valid   = 'd0              ;
      ddr_re_bias_din      = 'd0              ;
      ddr_re_bias_din_valid= 'd0              ;
    end

    'd2 : begin
      ddr_weight_din       = 'd0              ;
      ddr_weight_din_valid = 'd0              ;
      ddr_bias_din          = trans_2_core_weight_data ;
      ddr_bias_din_valid    = trans_2_core_weight_wr_en;
      ddr_re_bias_din      = 'd0              ;
      ddr_re_bias_din_valid= 'd0              ;
    end

    'd3 : begin
      ddr_weight_din       = 'd0              ;
      ddr_weight_din_valid = 'd0              ;
      ddr_bias_din         = 'd0              ;
      ddr_bias_din_valid   = 'd0              ;
      ddr_re_bias_din       = trans_2_core_weight_data ;
      ddr_re_bias_din_valid = trans_2_core_weight_wr_en;
    end
    default: begin
      ddr_weight_din       = 'd0              ;
      ddr_weight_din_valid = 'd0              ;
      ddr_bias_din         = 'd0              ;
      ddr_bias_din_valid   = 'd0              ;
      ddr_re_bias_din      = 'd0              ;
      ddr_re_bias_din_valid= 'd0              ;
    end
  endcase
end

/********************************************** top ctrl **********************************/
top_ctrl_tempt #(
    .DDR_ADDR_WIDTH  ( DDR_ADDR_WIDTH  ),
    .URAM_ADDR_WIDTH ( URAM_ADDR_WIDTH ),
    .AXI_ADDR        ( AXI_ADDR        ))
 u_top_ctrl_tempt (
    .clk                     ( sys_clk                                  ),
    .rstn                    ( rstn                              ),
    .load_weight_req_i       ( !core_2_ctrl_rd_req          ),
    .send_fe_req_i           (            ),
    .eth_write_ddr_done      ( pcie_2_weight_done                       ),
    .eth_write_fe_done       ( pcie_2_fe_done                           ),
    .ddr_urm_wr_done_i       ( trans_2_ctrl_rd_done                      ),

    .load_flag_o             ( load_flag           [1:0]                ),
    .ddr_init_o              (                           ),
    .ddr_rd_req_o            ( ctrl_2_trans_rd_req                       ),
    .ddr_rd_addr_o           ( ctrl_2_trans_rd_addr  [AXI_ADDR-1:0]                    ),
    .ddr_rd_len_o            ( ctrl_2_trans_rd_len   [DDR_ADDR_WIDTH-1:0]                       )
);
/***************************************************************************/

/*******************************   top trans ********************************************/
cr_ddr_req_trans_new #(
    .DDR_DATA_WIDTH      ( DDR_DATA_WIDTH ),
    .DDR_ADDR_WIDTH      ( DDR_ADDR_WIDTH ),
    .RAM_ADDR_WIDTH      ( URAM_ADDR_WIDTH),
    .AXI_ADDR             ( AXI_ADDR      ))
 u_cr_ddr_req_trans (
    .clk                     ( sys_clk ),
    .rstn                    ( rstn    ),
    // .clk_ddr_in              ( ui_clk  ),
    .ddr_weight_rd_done_i    ( RD_DONE ),
    .ddr_weight_wr_en_i      ( RD_FIFO_WE   ),
    .ddr_weight_data_i       ( RD_FIFO_DATA [511:0]   ),
    .ddr_weight_wr_addr_i    ( /* ddr_weight_wr_addr */ ),
    .core_weight_rd_req_i    ( ctrl_2_trans_rd_req ),
    .core_weight_rd_len_i    ( ctrl_2_trans_rd_len [DDR_ADDR_WIDTH-1:0] ),
    .core_weight_rd_addr_i   ( ctrl_2_trans_rd_addr[AXI_ADDR-1:0]),
    .core_bram_wr_addr_i     ( /* uram_wr_addr */  1'b0      ),

    .ddr_weight_rd_req_o     ( trans_2_AXI_rd_req                ),
    .ddr_weight_rd_len_o     ( trans_2_AXI_rd_len [10-1:0]       ),
    .ddr_weight_rd_addr_o    ( tans_2_AXI_rd_addr [AXI_ADDR-1:0] ),
    .core_weight_rd_done_o   ( trans_2_ctrl_rd_done),
    .core_weight_wr_en_o     ( trans_2_core_weight_wr_en  ),
    .core_weight_data_o      ( trans_2_core_weight_data   ),
    .core_weight_wr_addr_o   ( /* core_weight_wr_addr */)
);
/**************************************************************************************************/

/*************************************** AXI READ *****************************************/

AXI_Master_read  u_AXI_Master_read (
    .ARESETN                 ( rstn                ),
    .ACLK                    ( sys_clk                   ),
    .M_AXI_ARREADY           ( S01_AXI_0_arready          ),
    .M_AXI_RID               ( ),
    .M_AXI_RDATA             ( S01_AXI_0_rdata    [511:0] ),
    .M_AXI_RRESP             ( S01_AXI_0_rresp    [1:0]   ),
    .M_AXI_RLAST             ( S01_AXI_0_rlast            ),
    .M_AXI_RVALID            ( S01_AXI_0_rvalid           ),
    .RD_START                ( trans_2_AXI_rd_req               ),
    .RD_ADRS                 ( tans_2_AXI_rd_addr        [63:0]  ),
    .RD_LEN                  ( trans_2_AXI_rd_len         [9:0]   ),

    .M_AXI_ARID              ( ),
    .M_AXI_ARADDR            ( S01_AXI_0_araddr   [63:0]  ),
    .M_AXI_ARLEN             ( S01_AXI_0_arlen    [7:0]   ),
    .M_AXI_ARSIZE            ( S01_AXI_0_arsize   [2:0]   ),
    .M_AXI_ARBURST           ( S01_AXI_0_arburst  [1:0]   ),
    .M_AXI_ARLOCK            ( S01_AXI_0_arlock   [0:0]   ),
    .M_AXI_ARCACHE           ( S01_AXI_0_arcache  [3:0]   ),
    .M_AXI_ARPROT            ( S01_AXI_0_arprot   [2:0]   ),
    .M_AXI_ARQOS             ( S01_AXI_0_arqos    [3:0]   ),
    .M_AXI_ARVALID           ( S01_AXI_0_arvalid          ),
    .M_AXI_RREADY            ( S01_AXI_0_rready           ),
    .RD_READY                ( RD_READY               ),
    .RD_FIFO_WE              ( RD_FIFO_WE             ),
    .RD_FIFO_DATA            ( RD_FIFO_DATA   [511:0] ),
    .RD_DONE                 ( RD_DONE                )
);
/***************************************************************************************/

/************************************* top core ******************************************/
reg [URAM_ADDR_WIDTH-1:0] uram_wr_addr;
reg                       uram_wr_en;
always @(*) begin
  uram_wr_addr = BRAM_PORTA_0_addr[22:3];
  uram_wr_en   = (BRAM_PORTA_0_we=='hff)?1'b1:1'b0;
end
top_compute#(
    .INPUT_RAM_DEPTH         ( INPUT_RAM_DEPTH  ),
    .WEIGHT_RAM_DEPTH        ( WEIGHT_RAM_DEPTH ),
    .BIAS_RAM_DEPTH          ( BIAS_RAM_DEPTH   ),
    .NUM_PATCH               ( NUM_PATCH        ),
    .NUM_ICHL                ( NUM_ICHL         ),
    .NUM_OCHL                ( NUM_OCHL         ),
    .NUM_PATCH_GROUP         ( NUM_PATCH_GROUP  ),
    .NUM_ICHL_GROUP          ( NUM_ICHL_GROUP   ),
    .NUM_OCHL_GROUP          ( NUM_OCHL_GROUP   ),
    .NUM_HEAD                ( NUM_HEAD         ),
    .BW                      ( BW               ),
    .SM_LENGTH               ( SM_LENGTH        ),
    .URAM_WIDTH              ( URAM_DATA_WIDTH  ),
    .URAM_ADDR_WIDTH         ( URAM_ADDR_WIDTH  ),
    .DDR_WIDTH               ( DDR_DATA_WIDTH   )
)u_top_compute(
    .clk                          ( sys_clk                 ),
    .rstn                         ( rstn              ),
    .ddr_weight_din_i             ( ddr_weight_din           ),
    .ddr_weight_din_valid_i       ( ddr_weight_din_valid     ),
    .ddr_bias_din_i               ( ddr_bias_din             ),
    .ddr_bias_din_valid_i         ( ddr_bias_din_valid       ),
    .ddr_re_bias_din_i            ( ddr_re_bias_din          ),
    .ddr_re_bias_din_valid_i      ( ddr_re_bias_din_valid    ),
    .init_img_rdy                 ( pcie_2_fe_done           ),
    .BRAM_PORTA_0_en_i            ( BRAM_PORTA_0_en          ),
    .ext_wr_en_i                  ( uram_wr_en               ),
    .ext_wr_addr_i                ( uram_wr_addr             ),
    .ext_wr_dinb_i                ( BRAM_PORTA_0_din         ),
    .eth_wr_dout_o                ( BRAM_PORTA_0_dout        ),
    .eth_rx_ready_i               ( 1'b1                     ),

    .eth_rx_start_o               ( send_2_pc_start             ),
    .final_rx_start_o             ( all_compute_cmp),
    .ddr_weight_request_o         ( core_2_ctrl_rd_req       ),
    .ddr_bias_request_o           ( /* ddr_bias_request */         ),
    .ddr_relative_bias_request_o  ( /* ddr_relative_bias_request */)
);
/***************************************************************************************/
reg state;
reg [31:0] frame_cnt;

always @(posedge sys_clk or negedge rstn) begin 
    if (!rstn) begin 
        state <= 1'b0;
    end 
    else if(pcie_2_fe_done) begin
        state <= 1'b1;
    end
    else if(all_compute_cmp) begin
        state <= 1'b0;
    end
end
reg all_compute_cmp_d0;
always @(posedge sys_clk or negedge rstn) begin 
    if (!rstn) begin 
        all_compute_cmp_d0 <= 1'b0;
    end 
    else begin
        all_compute_cmp_d0 <= all_compute_cmp;
    end
end
always @(posedge sys_clk or negedge rstn) begin 
    if (!rstn) begin 
        frame_cnt <= 'd0;
    end 
    else if(state) begin
        frame_cnt <= frame_cnt+1'b1;
    end
    else if(all_compute_cmp_d0) begin
        frame_cnt <= 'd0;
    end
end
     
wire        axi_ram_wea;
wire [8:0]  axi_ram_addr;
wire [31:0] axi_config;
reg wea_sel;
always @(posedge sys_clk or negedge rstn) begin
  if (!rstn) begin
    wea_sel  <= 1'b0;
  end
  else if (all_compute_cmp) begin
    wea_sel  <= 1'b1;
  end
  else begin
    wea_sel  <= 1'b0;
  end
end

reg data_wea;
reg [31:0] data_config;
always @(posedge sys_clk or negedge rstn) begin
  if (!rstn) begin
    data_wea <= 1'b0;
  end
  else if (send_2_pc_start) begin
    data_wea <= 1'b1;
  end
  else begin
    data_wea <= 1'b0;
  end
end
always @(posedge sys_clk or negedge rstn) begin
  if (!rstn) begin
    data_config <= 'd0;
  end
  else if (send_2_pc_start) begin
    data_config <= data_config+1'b1;
  end
end



assign axi_ram_wea  = (wea_sel)?1'b1:data_wea;
assign axi_ram_addr = (wea_sel)?'d1:'d0;
assign axi_config   = (wea_sel)?frame_cnt:data_config;
axi_connect_ram_32x512 axi_connect_ram_32x512_inst (
  .clka(sys_clk),    // input wire clka
  .ena(axi_ram_wea),      // input wire ena
  .wea(axi_ram_wea),      // input wire [0 : 0] wea
  .addra(axi_ram_addr),  // input wire [8 : 0] addra
  .dina(axi_config),    // input wire [31 : 0] dina
  .clkb(sys_clk),    // input wire clkb
  .enb(BRAM_PORTA_1_en),      // input wire enb
  .addrb(BRAM_PORTA_1_addr[2+:9]),  // input wire [8 : 0] addrb
  .doutb(BRAM_PORTA_1_dout)  // output wire [31 : 0] doutb
);
//sys_ila sys_ila_inst (
//	.clk(sys_clk), // input wire clk

//	.probe0(pcie_2_weight_done), // input wire [0:0]  probe0  
//	.probe1(pcie_2_fe_done), // input wire [0:0]  probe1 
//	.probe2(trans_2_AXI_rd_req), // input wire [0:0]  probe2 
//	.probe3(RD_FIFO_WE), // input wire [0:0]  probe3 
//	.probe4(trans_2_AXI_rd_len), // input wire [9:0]  probe5
//  .probe5(send_2_pc_start)
//);
//weight_ila weight_ila_inst (
//	.clk(sys_clk), // input wire clk


//	.probe0(ddr_weight_din_valid), // input wire [0:0]  probe0  
//	.probe1(ddr_weight_din), // input wire [511:0]  probe1 
//	.probe2(ddr_bias_din_valid), // input wire [0:0]  probe2 
//	.probe3(ddr_bias_din), // input wire [511:0]  probe3 
//	.probe4(ddr_re_bias_din_valid), // input wire [0:0]  probe4 
//	.probe5(ddr_re_bias_din) // input wire [511:0]  probe5
//);

endmodule
