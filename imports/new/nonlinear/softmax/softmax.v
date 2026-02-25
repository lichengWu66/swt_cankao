`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/05 10:21:14
// Design Name: 
// Module Name: softmax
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

module softmax#(
    parameter SM_LENGTH         = 49,
    parameter BW_SM_IN          = 8, //softmax data input bitwidth  signed    Q6.2 Q7.1 
    parameter BW_SM_OUT         = 8  //Q1.7   signed +
)(
    input wire                                clk,
    input wire                                rstn,

    input wire [SM_LENGTH*BW_SM_IN-1:0]       sm_din_i,    //Q6.2 Q7.1 
    input wire                                sm_din_valid_i,    

    input wire [1:0]                          sm_in_point_pos_i,
  
    output wire [SM_LENGTH*BW_SM_OUT-1:0]     sm_dout_o,    //Q1.7  signed
    output wire                               dout_valid_o             
    ); 

localparam BW_SUB            = 9;
localparam BW_EXP            = 36;
localparam BW_SUM            = 16;
localparam BW_RECIP          = 18;
localparam BW_MULT           = 54;


wire  [BW_SM_IN-1:0]  dmax_o;
wire                  dmax_valid_o;

find_max #(
    .NUM_DATA ( SM_LENGTH ),
    .BW_DATA  ( BW_SM_IN  ))
 u_find_max (
    .clk                     ( clk                  ),
    .rstn                    ( rstn                 ),
    .din_i                   ( sm_din_i             ),
    .din_valid_i             ( sm_din_valid_i       ),

    .dmax_o                  ( dmax_o               ),
    .dmax_valid_o            ( dmax_valid_o         )
);


//delay 1 cycle for sub
reg [SM_LENGTH*BW_SM_IN-1:0]       sm_din_reg;
// reg [SM_LENGTH*BW_SM_IN-1:0]       sm_din_reg_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        sm_din_reg <= 'd0;
        // sm_din_reg_d1 <= 'd0;
    end
    else begin
        sm_din_reg <= sm_din_i;
        // sm_din_reg_d1 <= sm_din_reg;
    end
end


wire [SM_LENGTH*BW_SUB-1:0]     sub_max_dout_o;
wire                            sub_max_dout_valid_o;

sub_max #(
    .NUM_DATA ( SM_LENGTH      ),
    .BW_DATA  ( BW_SM_IN       ),
    .BW_SUB   ( BW_SUB         ))
 u_sub_max (
    .clk                     ( clk                    ),
    .rstn                    ( rstn                   ),
    .sm_din_i                ( sm_din_reg            ),
    .dmax_i                  ( dmax_o                 ),
    .dmax_valid_i            ( dmax_valid_o           ),

    .sub_max_dout_o          ( sub_max_dout_o         ),
    .sub_max_dout_valid_o    ( sub_max_dout_valid_o   )
); 

genvar i;
//将补码转换为原码
reg [SM_LENGTH*BW_SUB-1:0]       exp_din;
generate
    for (i = 0; i < SM_LENGTH; i = i + 1) begin
        always @(*) begin
            if (sub_max_dout_o[(i+1)*BW_SUB-1]) begin // 如果符号位为1（负数）
                exp_din[(i+1)*BW_SUB-1:i*BW_SUB] = {sub_max_dout_o[(i+1)*BW_SUB-1],(~sub_max_dout_o[(i+1)*BW_SUB-1-1:i*BW_SUB]+1)};
            end else begin // 如果符号位为0（正数或零）
                exp_din[(i+1)*BW_SUB-1:i*BW_SUB] = sub_max_dout_o[(i+1)*BW_SUB-1:i*BW_SUB];
            end
        end
    end
endgenerate

//for test
// wire [BW_SUB-1:0]     dout_split[SM_LENGTH-1:0];
// generate
//     for (i=0; i<SM_LENGTH; i=i+1) begin
//         assign dout_split[i] = exp_din[i*BW_SUB+:BW_SUB];
//     end
// endgenerate

wire [SM_LENGTH*BW_EXP-1:0]    exp_dout_o;
wire                           exp_dout_valid_o;  

exp_array #(
    .NUM_DATA ( SM_LENGTH      ),
    .BW_SUB   ( BW_SUB         ),
    .BW_EXP   ( BW_EXP        ))
 u_exp_array (
    .clk                     ( clk                   ),
    .rstn                    ( rstn                  ),
    .exp_din_i               ( exp_din               ),
    .exp_din_valid_i         ( sub_max_dout_valid_o  ),
    .sm_in_point_pos_i       ( sm_in_point_pos_i     ),

    .exp_dout_o              ( exp_dout_o            ),
    .exp_dout_valid_o        ( exp_dout_valid_o      )
);

wire [BW_SUM-1:0]               sum_dout_o;
wire                            sum_dout_valid_o;

exp_sum #(
    .NUM_DATA ( SM_LENGTH      ),
    // .BW_DATA  ( BW_SM_IN       ),
    .BW_EXP   ( BW_EXP        ),
    .BW_SUM   ( BW_SUM        ))
 u_exp_sum (
    .clk                     ( clk                 ),
    .rstn                    ( rstn                ),
    .exp_din_i               ( exp_dout_o          ),
    .exp_din_valid_i         ( exp_dout_valid_o    ),

    .sum_dout_o              ( sum_dout_o          ),
    .sum_dout_valid_o        ( sum_dout_valid_o    )
);



wire [BW_RECIP-1:0]                 recip_dout_o;
wire                                recip_dout_valid_o;

reciprocal #(
    .NUM_DATA ( SM_LENGTH ),
    .BW_SUM   ( BW_SUM        ),
    .BW_RECIP ( BW_RECIP      ))
 u_reciprocal (
    .clk                     ( clk                  ),
    .rstn                    ( rstn                 ),
    .sum_din_i               ( sum_dout_o           ),
    .sum_din_valid_i         ( sum_dout_valid_o     ),

    .recip_dout_o            ( recip_dout_o         ),
    .recip_dout_valid_o      ( recip_dout_valid_o   )
);

reg [SM_LENGTH*BW_EXP-1:0]           exp_dout_d1;
reg [SM_LENGTH*BW_EXP-1:0]           exp_dout_d2;
reg [BW_RECIP-1:0]                   recip_dout_d1;
reg                                  recip_dout_valid_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        exp_dout_d1 <= 'd0;
        exp_dout_d2 <= 'd0;
        recip_dout_d1 <= 'd0;
        recip_dout_valid_d1 <= 'd0;
    end
    else begin
        exp_dout_d1 <= exp_dout_o;
        exp_dout_d2 <= exp_dout_d1;
        recip_dout_d1 <= recip_dout_o;
        recip_dout_valid_d1 <= recip_dout_valid_o;
    end
end

mult #(
    .NUM_DATA ( SM_LENGTH     ),
    .BW_EXP   ( BW_EXP        ),
    .BW_RECIP ( BW_RECIP      ),
    .BW_MULT  ( BW_MULT       ),
    .BW_SM_OUT( BW_SM_OUT     ))
 u_mult (
    .clk                     ( clk                 ),
    .rstn                    ( rstn                ),
    .exp_din_i               ( exp_dout_d2         ),
    .recip_din_i             ( recip_dout_d1       ),
    .recip_din_valid_i       ( recip_dout_valid_d1 ),

    .mult_dout_o             ( sm_dout_o           ),
    .mult_dout_valid_o       ( dout_valid_o        )
);


endmodule
