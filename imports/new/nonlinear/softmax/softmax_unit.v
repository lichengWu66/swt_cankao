`timescale 1ns / 1ps

//`default_nettype none

module softmax_unit#(
    parameter FIFO_DEPTH     = 'd7, //7*2*24
    parameter NUM_PATCH      = 'd7, 
    parameter NUM_ICHL       = 'd16,
    parameter NUM_OCHL       = 'd32,
    parameter SM_LENGTH      = 'd49,
    parameter BW             = 'd8
)(
    input wire                                          clk,
    input wire                                          rstn,
    
    input wire [NUM_PATCH*SM_LENGTH*BW-1:0]             sm_din_i,
    input wire                                          sm_din_valid_i,
    
    input wire [1:0]                                    sm_in_point_pos_i,
    // input wire                                          mm_result_reshape_cmp_i,

    output wire [NUM_PATCH*NUM_ICHL*BW-1:0]             sm_reshape_dout_o,      //to mm_s_buffer
    output wire                                         sm_reshape_dout_valid_o, //to mm_s_buffer
    output wire                                         sm_in_fifo_wt_allowed_o

    // output wire                                         s_dout_valid,
    // output wire [SM_LENGTH*BW-1:0]                      s_dout
    );

// wire                              sm_fifo_pop;
wire                              sm_fifo_full;
wire                              sm_fifo_empty;
wire [NUM_PATCH*SM_LENGTH*BW-1:0] sm_fifo_dout;
wire                              sm_fifo_dout_valid;
wire                              patch_group_cmp;

sm_in_fifo #(
    .FIFO_DEPTH ( FIFO_DEPTH  ),
    .NUM_PATCH  ( NUM_PATCH   ),
    .NUM_ICHL   ( NUM_ICHL    ),
    .NUM_OCHL   ( NUM_OCHL    ),
    .BW         ( BW          ))
 u_sm_in_fifo (
    .clk                     ( clk               ),
    .rstn                    ( rstn              ),
    .sm_din_i                ( sm_din_i          ),
    .sm_din_valid_i          ( sm_din_valid_i    ),
    .patch_group_compute_cmp_i( patch_group_cmp  ),
    // .mm_result_reshape_cmp_i ( mm_result_reshape_cmp_i),

    .fifo_full_o             ( sm_fifo_full      ),
    .fifo_empty_o            ( sm_fifo_empty     ),
    .sm_dout_o               ( sm_fifo_dout      ),
    .sm_dout_valid_o         ( sm_fifo_dout_valid)
);

assign sm_in_fifo_wt_allowed_o = ~sm_fifo_full;

genvar i;
wire [SM_LENGTH*BW-1:0]  sm_fifo_out_split[NUM_PATCH-1:0];
generate
    for (i=0; i<NUM_PATCH; i=i+1) begin
        assign sm_fifo_out_split[i] = sm_fifo_dout[i*SM_LENGTH*BW+:SM_LENGTH*BW];
    end
endgenerate

reg [$clog2(NUM_PATCH)-1:0]    cnt_fifo_out;
reg                            fifo_out_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        fifo_out_valid <= 1'b0;
    end
    else if(sm_fifo_dout_valid)begin
        fifo_out_valid <= 1'b1;
    end
    else if(patch_group_cmp)begin
        fifo_out_valid <= 1'b0;
    end
end
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_fifo_out <= 'd0;
    end
    else if(fifo_out_valid)begin
        if(cnt_fifo_out==(NUM_PATCH-1))begin
            cnt_fifo_out <= 'd0;
        end
        else begin
            cnt_fifo_out <= cnt_fifo_out + 1'b1;
        end
    end
end
assign patch_group_cmp = (fifo_out_valid&&(cnt_fifo_out==(NUM_PATCH-1)))? 1'b1:1'b0;

reg [SM_LENGTH*BW-1:0]    sm_din_one_patch;  //softmax compute input
always @( *) begin
    case (cnt_fifo_out)
        'd0: sm_din_one_patch = sm_fifo_out_split[0];
        'd1: sm_din_one_patch = sm_fifo_out_split[1];
        'd2: sm_din_one_patch = sm_fifo_out_split[2];
        'd3: sm_din_one_patch = sm_fifo_out_split[3];
        'd4: sm_din_one_patch = sm_fifo_out_split[4];
        'd5: sm_din_one_patch = sm_fifo_out_split[5];
        'd6: sm_din_one_patch = sm_fifo_out_split[6];
        default: sm_din_one_patch = 'd0;
    endcase
end

// reg sm_fifo_out_combine_cmp_d1;
// reg one_patch_compute_cmp_d1;
// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         sm_fifo_out_combine_cmp_d1 <= 'd0;
//         one_patch_compute_cmp_d1 <= 'd0;
//     end
//     else begin
//         sm_fifo_out_combine_cmp_d1 <= sm_fifo_dout_valid;
//         one_patch_compute_cmp_d1 <= one_patch_compute_cmp;
//     end
// end

// wire sm_din_one_patch_valid;
// assign sm_din_one_patch_valid = (sm_fifo_out_combine_cmp_d1||one_patch_compute_cmp_d1)? 1'b1:1'b0;

wire [SM_LENGTH*BW-1:0]   sm_dout;
wire                      sm_dout_valid;

reg [SM_LENGTH*BW-1:0]   sm_din_one_patch_d1;
reg                      fifo_out_valid_d1;
reg [1:0]                sm_in_point_pos_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        sm_din_one_patch_d1 <= 'd0;
        fifo_out_valid_d1 <= 1'b0;
        sm_in_point_pos_d1 <= 1'b0;
    end
    else begin
        sm_din_one_patch_d1 <= sm_din_one_patch;
        fifo_out_valid_d1 <= fifo_out_valid;
        sm_in_point_pos_d1 <= sm_in_point_pos_i; 
    end
end

softmax #(
    .SM_LENGTH     ( SM_LENGTH ),
    .BW_SM_IN      ( BW  ),
    .BW_SM_OUT     ( BW  ))
 u_softmax (
    .clk                     ( clk                      ),
    .rstn                    ( rstn                     ),
    .sm_din_i                ( sm_din_one_patch_d1      ),
    .sm_din_valid_i          ( fifo_out_valid_d1        ),
    .sm_in_point_pos_i       ( sm_in_point_pos_d1       ),

    .sm_dout_o               ( sm_dout                  ),
    .dout_valid_o            ( sm_dout_valid            )
);

//for test
// assign s_dout_valid = sm_dout_valid;
// assign s_dout = sm_dout;

wire                      sm_out_fifo_pop;
wire                      sm_out_fifo_full;
wire                      sm_out_fifo_empty;
wire  [SM_LENGTH*BW-1:0]  sm_out_fifo_dout;
wire                      sm_out_fifo_dout_valid;

sm_out_fifo #(
    .FIFO_DEPTH ( 'd49     ),
    .SM_LENGTH  ( SM_LENGTH),
    .BW         ( BW       ))
 u_sm_out_fifo (
    .clk                     ( clk                 ),
    .rstn                    ( rstn                ),
    .sm_dout_i               ( sm_dout             ),
    .fifo_din_valid_i        ( sm_dout_valid       ),
    .fifo_pop_i              ( sm_out_fifo_pop     ),

    .fifo_full_o             ( sm_out_fifo_full    ),
    .fifo_empty_o            ( sm_out_fifo_empty   ),
    .fifo_dout_o             ( sm_out_fifo_dout    ),
    .fifo_dout_valid_o       ( sm_out_fifo_dout_valid   )
);


reg [$clog2(NUM_PATCH)-1:0]     cnt_patch_out;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_patch_out <= 'd0;
    end
    else if(sm_out_fifo_dout_valid)begin
        if(cnt_patch_out==(NUM_PATCH-1))begin
            cnt_patch_out <= 'd0;
        end
        else begin
            cnt_patch_out <= cnt_patch_out + 1'b1;
        end
    end
end

reg [SM_LENGTH*BW-1:0]    fifo_dout_combine [NUM_PATCH-1:0];
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        fifo_dout_combine[0] <= 'd0;
        fifo_dout_combine[1] <= 'd0;
        fifo_dout_combine[2] <= 'd0;
        fifo_dout_combine[3] <= 'd0;
        fifo_dout_combine[4] <= 'd0;
        fifo_dout_combine[5] <= 'd0;
        fifo_dout_combine[6] <= 'd0;
    end
    else if(sm_out_fifo_dout_valid)begin
       case (cnt_patch_out)
            'd0:  fifo_dout_combine[0] <= sm_out_fifo_dout;
            'd1:  fifo_dout_combine[1] <= sm_out_fifo_dout;
            'd2:  fifo_dout_combine[2] <= sm_out_fifo_dout;
            'd3:  fifo_dout_combine[3] <= sm_out_fifo_dout;
            'd4:  fifo_dout_combine[4] <= sm_out_fifo_dout;
            'd5:  fifo_dout_combine[5] <= sm_out_fifo_dout;
            'd6:  fifo_dout_combine[6] <= sm_out_fifo_dout;
            default:;
        endcase 
    end
end

reg fifo_dout_combine_cmp;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        fifo_dout_combine_cmp <= 1'b0;
    end
    else if(sm_out_fifo_dout_valid&&(cnt_patch_out==NUM_PATCH-1)) begin
        fifo_dout_combine_cmp <= 1'b1;
    end
    else begin
        fifo_dout_combine_cmp <= 1'b0;
    end
end

reg fifo_dout_combine_cmp_d1;
reg fifo_dout_combine_cmp_d2;
reg fifo_dout_combine_cmp_d3;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        fifo_dout_combine_cmp_d1 <= 1'b0;
        fifo_dout_combine_cmp_d2 <= 1'b0;
        fifo_dout_combine_cmp_d3 <= 1'b0;
    end
    else begin
        fifo_dout_combine_cmp_d1 <= fifo_dout_combine_cmp;
        fifo_dout_combine_cmp_d2 <= fifo_dout_combine_cmp_d1;
        fifo_dout_combine_cmp_d3 <= fifo_dout_combine_cmp_d2;
    end
end

wire fifo_dout_combine_cmp_pre;
wire sm_out_fifo_pop_allow;
assign fifo_dout_combine_cmp_pre = (sm_out_fifo_dout_valid&&(cnt_patch_out==NUM_PATCH-1))? 1'b1:1'b0;
assign sm_out_fifo_pop_allow = (fifo_dout_combine_cmp_pre||fifo_dout_combine_cmp||fifo_dout_combine_cmp_d1||fifo_dout_combine_cmp_d2)? 1'b1:1'b0;
assign sm_out_fifo_pop = ((~sm_out_fifo_empty)&&(~sm_out_fifo_pop_allow));

assign sm_reshape_dout_valid_o = (fifo_dout_combine_cmp||fifo_dout_combine_cmp_d1||fifo_dout_combine_cmp_d2||fifo_dout_combine_cmp_d3)? 1'b1:1'b0;

reg [NUM_PATCH*NUM_ICHL*BW-1:0]      sm_reshape_dout;
always @( *) begin
    case ({fifo_dout_combine_cmp,fifo_dout_combine_cmp_d1,fifo_dout_combine_cmp_d2,fifo_dout_combine_cmp_d3})
        4'b1000:sm_reshape_dout = {fifo_dout_combine[6][1*NUM_ICHL*BW-1:0],fifo_dout_combine[5][1*NUM_ICHL*BW-1:0],fifo_dout_combine[4][1*NUM_ICHL*BW-1:0],fifo_dout_combine[3][1*NUM_ICHL*BW-1:0],fifo_dout_combine[2][1*NUM_ICHL*BW-1:0],fifo_dout_combine[1][1*NUM_ICHL*BW-1:0],fifo_dout_combine[0][1*NUM_ICHL*BW-1:0]}; 
        4'b0100:sm_reshape_dout = {fifo_dout_combine[6][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW],fifo_dout_combine[5][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW],fifo_dout_combine[4][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW],fifo_dout_combine[3][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW],fifo_dout_combine[2][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW],fifo_dout_combine[1][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW],fifo_dout_combine[0][2*NUM_ICHL*BW-1:1*NUM_ICHL*BW]}; 
        4'b0010:sm_reshape_dout = {fifo_dout_combine[6][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW],fifo_dout_combine[5][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW],fifo_dout_combine[4][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW],fifo_dout_combine[3][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW],fifo_dout_combine[2][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW],fifo_dout_combine[1][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW],fifo_dout_combine[0][3*NUM_ICHL*BW-1:2*NUM_ICHL*BW]};
        4'b0001:sm_reshape_dout = {120'b0,fifo_dout_combine[6][3*NUM_ICHL*BW+:BW],120'b0,fifo_dout_combine[5][3*NUM_ICHL*BW+:BW],120'b0,fifo_dout_combine[4][3*NUM_ICHL*BW+:BW],120'b0,fifo_dout_combine[3][3*NUM_ICHL*BW+:BW],120'b0,fifo_dout_combine[2][3*NUM_ICHL*BW+:BW],120'b0,fifo_dout_combine[1][3*NUM_ICHL*BW+:BW],120'b0,fifo_dout_combine[0][3*NUM_ICHL*BW+:BW]};  
        default: sm_reshape_dout = 'd0;
    endcase
end

assign sm_reshape_dout_o = sm_reshape_dout;

endmodule
