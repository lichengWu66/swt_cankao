`timescale 1ns / 1ps
// `default_nettype wire

module top_ctrl_tempt#(
    parameter   DDR_ADDR_WIDTH  = 29  ,
    parameter   URAM_ADDR_WIDTH = 512 ,
    parameter   AXI_ADDR        = 64
)(
input  wire                                     clk,
input  wire                                     rstn,
/***************global signal***/
input  wire                                     load_weight_req_i,
input  wire                                     send_fe_req_i,
output wire [1:0]                               load_flag_o, //指示当前DDR输出数据
/***************eth ************/
input   wire                                    eth_write_ddr_done,
input   wire                                    eth_write_fe_done,
// input   wire                                eth_tx_rdy,
// input                                       eth_tx_one_fm_done,
// output                                      eth_tx_req,
/**************ddr*************/
output  wire                                 ddr_init_o,
output  wire                                 ddr_rd_req_o,
output  wire     [AXI_ADDR-1:0]              ddr_rd_addr_o,
// output  wire     [DDR_ADDR_WIDTH-1:0]              ddr_rd_addr_o,

output  wire     [DDR_ADDR_WIDTH-1:0]        ddr_rd_len_o,
// output  reg     [10-1:0]        ddr_rd_len,
input   wire                                    ddr_urm_wr_done_i
);

localparam S_IDLE        = 'd0;
localparam S_INIT_WEIGHT = 'd1;
localparam S_INIT_FE     = 'd2;
localparam S_LOAD_WEIGHT = 'd3;
localparam S_LOAD_BIAS   = 'd4;
localparam S_LOAD_R_BIAS = 'd5;
localparam S_WAIT        = 'd6;
localparam S_SEND_FE     = 'd7;

reg [2:0]  current_state;
reg [2:0]  next_state;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        current_state <= S_IDLE;
    end
    else begin
        current_state <= next_state;
    end
end

always @(*) begin
    case (current_state)
       S_IDLE : begin
          next_state = S_INIT_WEIGHT;
       end

       S_INIT_WEIGHT : begin
          if (eth_write_ddr_done) begin
//            next_state = S_INIT_FE;
             next_state = S_LOAD_WEIGHT;
          end
          else begin
            next_state = current_state;
          end
       end
       
//       S_INIT_FE : begin
//        if (eth_write_fe_done) begin
//            next_state = S_LOAD_WEIGHT;
//          end
//          else begin
//            next_state = current_state;
//          end
//        end

        S_LOAD_WEIGHT : begin
            if (ddr_urm_wr_done_i) begin
                next_state = S_LOAD_BIAS;
            end
            else begin
                next_state = current_state;
            end
        end

        S_LOAD_BIAS : begin
            if (ddr_urm_wr_done_i) begin
                next_state = S_LOAD_R_BIAS;
            end
            else begin
                next_state = current_state;
            end
        end

        S_LOAD_R_BIAS : begin
            if (ddr_urm_wr_done_i) begin
                next_state = S_WAIT;
            end
            else begin
                next_state = current_state;
            end
        end

        S_WAIT : begin
            if (load_weight_req_i) begin
                next_state = S_LOAD_WEIGHT;
            end
            // else if (send_fe_req_i) begin
            //     next_state = S_SEND_FE;
            // end
            else begin
                next_state = current_state;
            end
        end

        // S_SEND_FE : begin
        //     next_state = S_INIT_FE;
        // end
       default: next_state = current_state;
    endcase
end
reg ddr_init;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ddr_init <= 1'b0;
    end
    else if (current_state==S_INIT_WEIGHT) begin
        ddr_init <= 1'b1;
    end
    else begin
        ddr_init <= 1'b0;
    end
end
assign ddr_init_o = ddr_init;
//*************************循环跳转请求长度和起始地址************************
reg [AXI_ADDR-1:0] weight_len_0  ;
reg [AXI_ADDR-1:0] weight_len_1  ;
reg [AXI_ADDR-1:0] weight_len_2  ;
reg [AXI_ADDR-1:0] weight_len_3  ;
reg [AXI_ADDR-1:0] weight_len_4  ;
reg [AXI_ADDR-1:0] weight_len_5  ;

//145152
reg [AXI_ADDR-1:0] weight_ddr_0  ;
reg [AXI_ADDR-1:0] weight_ddr_1  ;
reg [AXI_ADDR-1:0] weight_ddr_2  ;
reg [AXI_ADDR-1:0] weight_ddr_3  ;
reg [AXI_ADDR-1:0] weight_ddr_4  ;
reg [AXI_ADDR-1:0] weight_ddr_5  ;


reg [AXI_ADDR-1:0] bias_len_0   ;
reg [AXI_ADDR-1:0] bias_len_1   ;
reg [AXI_ADDR-1:0] bias_len_2   ;
reg [AXI_ADDR-1:0] bias_len_3   ;
reg [AXI_ADDR-1:0] bias_len_4   ;
reg [AXI_ADDR-1:0] bias_len_5   ;

//291
reg [AXI_ADDR-1:0] bias_ddr_0  ;
reg [AXI_ADDR-1:0] bias_ddr_1  ;
reg [AXI_ADDR-1:0] bias_ddr_2  ;
reg [AXI_ADDR-1:0] bias_ddr_3  ;
reg [AXI_ADDR-1:0] bias_ddr_4  ;
reg [AXI_ADDR-1:0] bias_ddr_5  ;


reg [AXI_ADDR-1:0] r_bias_len_0  ;
reg [AXI_ADDR-1:0] r_bias_len_1  ;
reg [AXI_ADDR-1:0] r_bias_len_2  ;
reg [AXI_ADDR-1:0] r_bias_len_3  ;
reg [AXI_ADDR-1:0] r_bias_len_4  ;
reg [AXI_ADDR-1:0] r_bias_len_5  ;

//3087
reg [AXI_ADDR-1:0] r_bias_ddr_0  ;
reg [AXI_ADDR-1:0] r_bias_ddr_1  ;
reg [AXI_ADDR-1:0] r_bias_ddr_2  ;
reg [AXI_ADDR-1:0] r_bias_ddr_3  ;
reg [AXI_ADDR-1:0] r_bias_ddr_4  ;
reg [AXI_ADDR-1:0] r_bias_ddr_5  ;


always @(*) begin
weight_len_0  = 64'd1152;
weight_len_1  = 64'd5760;
weight_len_2  = 64'd4608;
weight_len_3  = 64'd23040;
weight_len_4  = 64'd18432;
weight_len_5  = 64'd92160;


bias_len_0    = 64'd21;
bias_len_1    = 64'd48;
bias_len_2    = 64'd42;
bias_len_3    = 64'd96;
bias_len_4    = 64'd84;
bias_len_5    = 64'd192;


r_bias_len_0  = 64'd147;
r_bias_len_1  = 64'd294;
r_bias_len_2  = 64'd294;
r_bias_len_3  = 64'd588;
r_bias_len_4  = 64'd588;
r_bias_len_5  = 64'd1176;
end
always @(*) begin
weight_ddr_0  = 64'd4294967296;//hex:1_0000_0000
weight_ddr_1  = 64'd4294967296+(weight_len_0)*64;
weight_ddr_2  = 64'd4294967296+(weight_len_0+weight_len_1)*64;
weight_ddr_3  = 64'd4294967296+(weight_len_0+weight_len_1+weight_len_2)*64;
weight_ddr_4  = 64'd4294967296+(weight_len_0+weight_len_1+weight_len_2+weight_len_3)*64;
weight_ddr_5  = 64'd4294967296+(weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4)*64;
bias_ddr_0    = 64'd4294967296+('d145152)*64;
bias_ddr_1    = 64'd4294967296+('d145152+bias_len_0)*64;
bias_ddr_2    = 64'd4294967296+('d145152+bias_len_0+bias_len_1)*64;
bias_ddr_3    = 64'd4294967296+('d145152+bias_len_0+bias_len_1+bias_len_2)*64;
bias_ddr_4    = 64'd4294967296+('d145152+bias_len_0+bias_len_1+bias_len_2+bias_len_3)*64;
bias_ddr_5    = 64'd4294967296+('d145152+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4)*64;
r_bias_ddr_0  = 64'd4294967296+('d145635)*64;
r_bias_ddr_1  = 64'd4294967296+('d145635+r_bias_len_0)*64;
r_bias_ddr_2  = 64'd4294967296+('d145635+r_bias_len_0+r_bias_len_1)*64;
r_bias_ddr_3  = 64'd4294967296+('d145635+r_bias_len_0+r_bias_len_1+r_bias_len_2)*64;
r_bias_ddr_4  = 64'd4294967296+('d145635+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3)*64;
r_bias_ddr_5  = 64'd4294967296+('d145635+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4)*64;
end

// localparam weight_len_0  = 29'd1728;
// localparam weight_len_1  = 29'd2880;
// localparam weight_len_2  = 29'd6912;
// localparam weight_len_3  = 29'd2;
// localparam weight_len_4  = 29'd2;
// localparam weight_len_5  = 29'd2;
// localparam weight_len_6  = 29'd2;
// localparam weight_len_7  = 29'd2;
// localparam weight_len_8  = 29'd2;
// localparam weight_len_9  = 29'd2;
// localparam weight_len_10 = 29'd2;
// localparam weight_len_11 = 29'd2;
// //428544
// localparam weight_ddr_0  = (64'd0)*64;
// localparam weight_ddr_1  = (weight_len_0)*64;
// localparam weight_ddr_2  = (weight_len_0+weight_len_1)*64;
// localparam weight_ddr_3  = (weight_len_0+weight_len_1+weight_len_2)*64;
// localparam weight_ddr_4  = (weight_len_0+weight_len_1+weight_len_2+weight_len_3)*64;
// localparam weight_ddr_5  = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4)*64;
// localparam weight_ddr_6  = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4+weight_len_5)*64;
// localparam weight_ddr_7  = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4+weight_len_5+weight_len_6)*64;
// localparam weight_ddr_8  = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4+weight_len_5+weight_len_6+weight_len_7)*64;
// localparam weight_ddr_9  = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4+weight_len_5+weight_len_6+weight_len_7+weight_len_8)*64;
// localparam weight_ddr_10 = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4+weight_len_5+weight_len_6+weight_len_7+weight_len_8+weight_len_9)*64;
// localparam weight_ddr_11 = (weight_len_0+weight_len_1+weight_len_2+weight_len_3+weight_len_4+weight_len_5+weight_len_6+weight_len_7+weight_len_8+weight_len_9+weight_len_10)*64;

// localparam bias_len_0  = 29'd27;
// localparam bias_len_1  = 29'd33;
// localparam bias_len_2  = 29'd54;
// localparam bias_len_3  = 29'd2;
// localparam bias_len_4  = 29'd2;
// localparam bias_len_5  = 29'd2;
// localparam bias_len_6  = 29'd2;
// localparam bias_len_7  = 29'd2;
// localparam bias_len_8  = 29'd2;
// localparam bias_len_9  = 29'd2;
// localparam bias_len_10 = 29'd2;
// localparam bias_len_11 = 29'd2;
// //1332
// localparam bias_ddr_0  = (64'd11520)*64;
// localparam bias_ddr_1  = (64'd11520+bias_len_0)*64;
// localparam bias_ddr_2  = (64'd11520+bias_len_0+bias_len_1)*64;
// localparam bias_ddr_3  = (64'd11520+bias_len_0+bias_len_1+bias_len_2)*64;
// localparam bias_ddr_4  = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3)*64;
// localparam bias_ddr_5  = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4)*64;
// localparam bias_ddr_6  = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4+bias_len_5)*64;
// localparam bias_ddr_7  = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4+bias_len_5+bias_len_6)*64;
// localparam bias_ddr_8  = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4+bias_len_5+bias_len_6+bias_len_7)*64;
// localparam bias_ddr_9  = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4+bias_len_5+bias_len_6+bias_len_7+bias_len_8)*64;
// localparam bias_ddr_10 = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4+bias_len_5+bias_len_6+bias_len_7+bias_len_8+bias_len_9)*64;
// localparam bias_ddr_11 = (64'd11520+bias_len_0+bias_len_1+bias_len_2+bias_len_3+bias_len_4+bias_len_5+bias_len_6+bias_len_7+bias_len_8+bias_len_9+bias_len_10)*64;

// localparam r_bias_len_0  = 29'd147;
// localparam r_bias_len_1  = 29'd147;
// localparam r_bias_len_2  = 29'd294;
// localparam r_bias_len_3  = 29'd2;
// localparam r_bias_len_4  = 29'd2;
// localparam r_bias_len_5  = 29'd2;
// localparam r_bias_len_6  = 29'd2;
// localparam r_bias_len_7  = 29'd2;
// localparam r_bias_len_8  = 29'd2;
// localparam r_bias_len_9  = 29'd2;
// localparam r_bias_len_10 = 29'd2;
// localparam r_bias_len_11 = 29'd2;
// //6762
// localparam r_bias_ddr_0  = (64'd12222)*64;
// localparam r_bias_ddr_1  = (64'd12222+r_bias_len_0)*64;
// localparam r_bias_ddr_2  = (64'd12222+r_bias_len_0+r_bias_len_1)*64;
// localparam r_bias_ddr_3  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2)*64;
// localparam r_bias_ddr_4  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3)*64;
// localparam r_bias_ddr_5  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4)*64;
// localparam r_bias_ddr_6  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4+r_bias_len_5)*64;
// localparam r_bias_ddr_7  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4+r_bias_len_5+r_bias_len_6)*64;
// localparam r_bias_ddr_8  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4+r_bias_len_5+r_bias_len_6+r_bias_len_7)*64;
// localparam r_bias_ddr_9  = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4+r_bias_len_5+r_bias_len_6+r_bias_len_7+r_bias_len_8)*64;
// localparam r_bias_ddr_10 = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4+r_bias_len_5+r_bias_len_6+r_bias_len_7+r_bias_len_8+r_bias_len_9)*64;
// localparam r_bias_ddr_11 = (64'd12222+r_bias_len_0+r_bias_len_1+r_bias_len_2+r_bias_len_3+r_bias_len_4+r_bias_len_5+r_bias_len_6+r_bias_len_7+r_bias_len_8+r_bias_len_9+r_bias_len_10)*64;



wire req_pose;
reg req_pose_p,req_pose_n;
assign req_pose = req_pose_p & ~req_pose_n;
always@(posedge clk or negedge rstn) begin
	if(!rstn)
	begin
		req_pose_p <= 0;
		req_pose_n <= 0;
	end
	else if(current_state==S_LOAD_BIAS) begin
		req_pose_p <= 1'b1;
		req_pose_n <= req_pose_p;
	end
    else begin
        req_pose_p <= 0;
		req_pose_n <= 0;
    end
end
wire weight_pose;
reg weight_pose_p,weight_pose_n;
assign weight_pose = weight_pose_p & ~weight_pose_n;
always@(posedge clk or negedge rstn) begin
	if(!rstn)
	begin
		weight_pose_p <= 0;
		weight_pose_n <= 0;
	end
	else if(current_state==S_LOAD_WEIGHT) begin
		weight_pose_p <= 1'b1;
		weight_pose_n <= weight_pose_p;
	end
    else begin
        weight_pose_p <= 0;
		weight_pose_n <= 0;
    end
end
wire r_bias_pose;
reg r_bias_pose_p,r_bias_pose_n;
assign r_bias_pose = r_bias_pose_p & ~r_bias_pose_n;
always@(posedge clk or negedge rstn) begin
	if(!rstn)
	begin
		r_bias_pose_p <= 0;
		r_bias_pose_n <= 0;
	end
	else if(current_state==S_LOAD_R_BIAS) begin
		r_bias_pose_p <= 1'b1;
		r_bias_pose_n <= r_bias_pose_p;
	end
    else begin
        r_bias_pose_p <= 0;
		r_bias_pose_n <= 0;
    end
end
reg ddr_rd_req;
always @(*) begin
    ddr_rd_req <= req_pose|weight_pose|r_bias_pose;
end
assign ddr_rd_req_o = ddr_rd_req;

reg [3:0] weight_cnt;
reg [3:0] bias_cnt;
reg [3:0] r_bias_cnt;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        weight_cnt <= 'd0;
        bias_cnt <= 'd0;
        r_bias_cnt <= 'd0;
    end
    else begin
        if (current_state==S_LOAD_WEIGHT) begin
            weight_cnt <= (ddr_urm_wr_done_i)?(weight_cnt=='d5)?'d0:weight_cnt+1'b1:weight_cnt;
        end
        else if (current_state==S_LOAD_BIAS) begin
            bias_cnt <= (ddr_urm_wr_done_i)?(bias_cnt=='d5)?'d0:bias_cnt+1'b1:bias_cnt;
        end
        else if (current_state==S_LOAD_R_BIAS) begin
            r_bias_cnt <= (ddr_urm_wr_done_i)?(r_bias_cnt=='d5)?'d0:r_bias_cnt+1'b1:r_bias_cnt;
        end
    end
end

reg [AXI_ADDR-1:0] ddr_rd_addr;
// reg [DDR_ADDR_WIDTH-1:0] ddr_rd_addr;
reg [DDR_ADDR_WIDTH-1:0] ddr_rd_len;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ddr_rd_addr <= 'd0;
        ddr_rd_len  <= 'd0;
    end
    else begin
        if (current_state==S_LOAD_WEIGHT) begin
            case (weight_cnt)
               'd0 : begin
                ddr_rd_addr <= weight_ddr_0;
                ddr_rd_len  <= weight_len_0;
               end

               'd1 : begin
                ddr_rd_addr <= weight_ddr_1;
                ddr_rd_len  <= weight_len_1;
               end

               'd2 : begin
                ddr_rd_addr <= weight_ddr_2;
                ddr_rd_len  <= weight_len_2;
               end

              'd3 : begin
                ddr_rd_addr <= weight_ddr_3;
                ddr_rd_len  <= weight_len_3;
               end

               'd4 : begin
                ddr_rd_addr <= weight_ddr_4;
                ddr_rd_len  <= weight_len_4;
               end

               'd5 : begin
                ddr_rd_addr <= weight_ddr_5;
                ddr_rd_len  <= weight_len_5;
               end             
            default: begin
                ddr_rd_addr <= 64'd4294967296;
                ddr_rd_len  <= 'd0;
            end
            endcase
        end
        else if (current_state==S_LOAD_BIAS) begin
            case (bias_cnt)
               'd0 : begin
                ddr_rd_addr <= bias_ddr_0;
                ddr_rd_len  <= bias_len_0;
               end

               'd1 : begin
                ddr_rd_addr <= bias_ddr_1;
                ddr_rd_len  <= bias_len_1;
               end

               'd2 : begin
                ddr_rd_addr <= bias_ddr_2;
                ddr_rd_len  <= bias_len_2;
               end

              'd3 : begin
                ddr_rd_addr <= bias_ddr_3;
                ddr_rd_len  <= bias_len_3;
               end

               'd4 : begin
                ddr_rd_addr <= bias_ddr_4;
                ddr_rd_len  <= bias_len_4;
               end

               'd5 : begin
                ddr_rd_addr <= bias_ddr_5;
                ddr_rd_len  <= bias_len_5;
               end
                default: begin
                    ddr_rd_addr <= 64'd4294967296;
                    ddr_rd_len  <= 'd0;
                end
            endcase
        end
        else if (current_state==S_LOAD_R_BIAS) begin
            case (r_bias_cnt)
               'd0 : begin
                ddr_rd_addr <= r_bias_ddr_0;
                ddr_rd_len  <= r_bias_len_0;
               end

               'd1 : begin
                ddr_rd_addr <= r_bias_ddr_1;
                ddr_rd_len  <= r_bias_len_1;
               end

               'd2 : begin
                ddr_rd_addr <= r_bias_ddr_2;
                ddr_rd_len  <= r_bias_len_2;
               end

              'd3 : begin
                ddr_rd_addr <= r_bias_ddr_3;
                ddr_rd_len  <= r_bias_len_3;
               end

               'd4 : begin
                ddr_rd_addr <= r_bias_ddr_4;
                ddr_rd_len  <= r_bias_len_4;
               end

               'd5 : begin
                ddr_rd_addr <= r_bias_ddr_5;
                ddr_rd_len  <= r_bias_len_5;
               end
    
                default: begin
                ddr_rd_addr <= 64'd4294967296;
                ddr_rd_len  <= 'd0;
                end
            endcase
        end
    end
end
assign ddr_rd_addr_o = ddr_rd_addr;
assign ddr_rd_len_o  = ddr_rd_len;
//*****************************************************************************
reg [1:0] load_falg;
always @(*) begin
    case (current_state)
       S_LOAD_WEIGHT : load_falg = 'd1;
       S_LOAD_BIAS   : load_falg = 'd2;
       S_LOAD_R_BIAS : load_falg = 'd3;
        default:       load_falg = 'd0;
    endcase
end
assign load_flag_o = load_falg;
endmodule
