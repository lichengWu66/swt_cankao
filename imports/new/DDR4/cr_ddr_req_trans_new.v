`timescale 1ps / 1ps
// `default_nettype none
module cr_ddr_req_trans_new  #(
parameter DDR_DATA_WIDTH    = 512   ,
parameter DDR_ADDR_WIDTH    = 29    ,
parameter RAM_ADDR_WIDTH    = 29    ,
parameter AXI_ADDR          = 64
)
( input  wire                            clk,
  input  wire                            rstn,
//   input  wire                            clk_ddr_in,
  //DDR CLK
  input  wire                            ddr_weight_rd_done_i      ,
  input  wire                            ddr_weight_wr_en_i        ,
  input  wire   [DDR_DATA_WIDTH-1: 0]    ddr_weight_data_i         ,
  input  wire   [RAM_ADDR_WIDTH-1: 0]    ddr_weight_wr_addr_i      ,   
  //SYS CLK
  input  wire                           core_weight_rd_req_i       ,
  input  wire   [DDR_ADDR_WIDTH-1: 0]   core_weight_rd_len_i       ,
  input  wire   [AXI_ADDR-1: 0]         core_weight_rd_addr_i      ,
    // input  wire   [DDR_ADDR_WIDTH-1: 0]         core_weight_rd_addr_i      ,

  input  wire   [RAM_ADDR_WIDTH-1: 0]   core_bram_wr_addr_i        ,

  output wire                           ddr_weight_rd_req_o       ,
  output wire    [9: 0]                 ddr_weight_rd_len_o       ,
//   output wire    [DDR_ADDR_WIDTH: 0]                 ddr_weight_rd_len_o       ,
  output wire    [AXI_ADDR-1: 0]        ddr_weight_rd_addr_o      ,
//   output wire   [DDR_ADDR_WIDTH-1: 0]   ddr_weight_rd_addr_o      ,


  output wire                         core_weight_rd_done_o      ,
  output wire                         core_weight_wr_en_o        ,
  output wire  [DDR_DATA_WIDTH-1: 0]  core_weight_data_o         ,
  output wire  [RAM_ADDR_WIDTH-1: 0]  core_weight_wr_addr_o                 
);

localparam STATE_IDLE = 'd0;
localparam STATE_REQ  = 'd1;
localparam STATE_DONE = 'd2;
reg [1:0] current_state;
reg [1:0] next_state;



always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        current_state <= STATE_IDLE;
    end
    else begin
        current_state <= next_state;
    end
end
reg ansr_req_done;
always @* begin
    case (current_state)
    STATE_IDLE : begin
        if (core_weight_rd_req_i) begin
            next_state = STATE_REQ;
        end
        else begin
            next_state = STATE_IDLE;
        end
    end

    STATE_REQ : begin
        if (ansr_req_done) begin
            next_state = STATE_DONE;
        end
        else begin
            next_state = STATE_REQ;
        end
    end

    // STATE_DONE : begin
    //     if (core_weight_rd_done_o) begin
    //         next_state = STATE_IDLE;
    //     end
    //     else begin
    //         next_state = STATE_DONE;
    //     end
    // end
    STATE_DONE : begin
        next_state = STATE_IDLE;
    end

    default : begin
        next_state = STATE_IDLE;
    end
    endcase
end

//regesters
reg [9:0]                core_rd_len_r;
reg [AXI_ADDR-1:0]       core_rd_addr_r;
reg                      core_rd_req_r;
reg [DDR_ADDR_WIDTH-1:0] current_len_of_rd;
reg [AXI_ADDR-1:0]       current_addr_of_rd;
// reg [DDR_ADDR_WIDTH-1:0]       current_addr_of_rd;
//*************************

//************************core weight request logics***********************
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        current_len_of_rd <= 'd0;
        current_addr_of_rd <= 'd0;
    end
    else if (core_weight_rd_req_i) begin
        current_addr_of_rd <= core_weight_rd_addr_i;
        current_len_of_rd  <= core_weight_rd_len_i;
    end
    else if (current_state==STATE_REQ & ddr_weight_rd_done_i) begin
        current_addr_of_rd <= current_addr_of_rd + 'd16384;
        // current_len_of_rd  <= (current_len_of_rd-'d1024>'d268435456)?'d0:current_len_of_rd-'d1024;
        current_len_of_rd  <= current_len_of_rd  - 'd256;
    end
end
reg ddr_weight_rd_done_d0;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ddr_weight_rd_done_d0 <= 1'b0;
    end
    else begin
        ddr_weight_rd_done_d0 <= ddr_weight_rd_done_i;
    end    
end

wire req_pose;
reg req_pose_p,req_pose_n;
assign req_pose = req_pose_p & ~req_pose_n;
always@(posedge clk or negedge rstn)
begin
	if(!rstn)
	begin
		req_pose_p <= 0;
		req_pose_n <= 0;
	end
	else if(next_state==STATE_REQ) begin
		req_pose_p <= 1'b1;
		req_pose_n <= req_pose_p;
	end
    else begin
        req_pose_p <= 0;
		req_pose_n <= 0;
    end
end

always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        core_rd_req_r  <= 'd0;
        core_rd_len_r  <= 'd0;
        core_rd_addr_r <= 'd0;
    end
    else if (current_state==STATE_REQ) begin
        if (req_pose) begin
            core_rd_req_r  <= 1'b1;
            core_rd_len_r  <= (current_len_of_rd>='d256)?'d256:current_len_of_rd;
            core_rd_addr_r <= current_addr_of_rd;
        end
        else if (ddr_weight_rd_done_d0 & !(current_len_of_rd[28]|current_len_of_rd=='d0)) begin
            core_rd_req_r  <= 1'b1;
            core_rd_len_r  <= (current_len_of_rd>='d256)?'d256:current_len_of_rd;
            core_rd_addr_r <= current_addr_of_rd;
        end
        else begin
            core_rd_req_r <= 1'b0;
        end
    end
    else begin
        core_rd_req_r <= 'd0;
    end
end
assign ddr_weight_rd_req_o  = core_rd_req_r;
assign ddr_weight_rd_len_o  = core_rd_len_r;
assign ddr_weight_rd_addr_o = core_rd_addr_r;
//*******************************************************

//*************************************state machine*********************
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ansr_req_done <= 1'b0;
    end
    else if (ddr_weight_rd_done_d0 & (current_len_of_rd=='d0 | current_len_of_rd[28])) begin
        ansr_req_done <= 1'b1;
    end
    else begin
        ansr_req_done <= 1'b0;
    end
end

//**********************core weight wt logics***********************
reg [RAM_ADDR_WIDTH-1:0] core_weight_wr_addr;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        core_weight_wr_addr <= 'd0;
    end
    else if (core_weight_rd_req_i) begin
        core_weight_wr_addr <= core_bram_wr_addr_i;
    end
    else if (core_weight_wr_en_o) begin
        core_weight_wr_addr <= core_weight_wr_addr + 'd1;
    end
end
assign core_weight_wr_en_o = ddr_weight_wr_en_i;
assign core_weight_wr_addr_o = core_weight_wr_addr;
assign core_weight_data_o = ddr_weight_data_i;
reg core_rd_done;

always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        core_rd_done <= 1'b0;
    end
    else if (current_state==STATE_DONE) begin
        core_rd_done <= 1'b1;
    end
    else begin
        core_rd_done <= 1'b0;
    end
end

assign core_weight_rd_done_o = core_rd_done;

//cr_ila cr_ila_inst (
//	.clk(clk), // input wire clk


//	.probe0(core_weight_rd_len_i), // input wire [28:0]  probe0  
//	.probe1(core_weight_rd_addr_i), // input wire [63:0]  probe1 
//	.probe2(ddr_weight_rd_done_i), // input wire [0:0]  probe2 
//	.probe3(ansr_req_done), // input wire [0:0]  probe3 
//	.probe4(core_rd_req_r), // input wire [0:0]  probe4 
//	.probe5(ddr_weight_data_i), // input wire [511:0]  probe5 
//	.probe6(core_rd_len_r), // input wire [9:0]  probe6 
//	.probe7(core_rd_addr_r), // input wire [63:0]  probe7 
//	.probe8(ddr_weight_wr_en_i), // input wire [0:0]  probe8 
//	.probe9(current_state) // input wire [0:0]  probe9
//);

endmodule



