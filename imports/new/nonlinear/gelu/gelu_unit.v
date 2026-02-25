`timescale 1ns / 1ps

//`default_nettype none

module gelu_unit#(
    parameter NUM_PATCH         = 'd7, 
    parameter NUM_ICHL          = 'd16,
    parameter NUM_OCHL          = 'd32,
    parameter BW_GELU_IN        = 'd8,  
    parameter BW_GELU_OUT       = 'd8
)(
    input wire                                            clk,
    input wire                                            rstn,
     
    input wire                                            gelu_din_valid_i,   
    input wire [NUM_PATCH*NUM_ICHL*BW_GELU_IN-1:0]        gelu_din_i,
    input wire                                            mm_l_wt_cmp_i,    

    input wire [2:0]                                      point_pos_i, //0 1 3; 
    input wire [2:0]                                      trunc_select_i,//1 2 3 4 0      
                          
                          
    output wire [NUM_PATCH*NUM_ICHL*BW_GELU_OUT-1:0]      gelu_dout_o, 
    output wire                                           gelu_dout_valid_o, 

    output wire                                           mm_l_wt_cmp_o
    );

// wire [NUM_PATCH*NUM_ICHL-1:0] gelu_dout_valid_r;

reg                                            gelu_din_valid_d1;
reg [NUM_PATCH*NUM_ICHL*BW_GELU_IN-1:0]        gelu_din_d1;
reg                                            mm_l_wt_cmp_d1;
reg [2:0]                                      point_pos_d1;
reg [2:0]                                      trunc_select_d1;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        gelu_din_valid_d1 <= 1'b0;
        gelu_din_d1 <= 'd0;
        mm_l_wt_cmp_d1 <= 1'b0;
        point_pos_d1 <= 'd0;
        trunc_select_d1 <= 'd0;
    end
    else begin
        gelu_din_valid_d1 <= gelu_din_valid_i;
        gelu_din_d1 <= gelu_din_i;
        mm_l_wt_cmp_d1 <= mm_l_wt_cmp_i;
        point_pos_d1 <= point_pos_i;
        trunc_select_d1 <= trunc_select_i;
    end
end

genvar i;
generate
    for ( i=0 ; i<NUM_PATCH*NUM_ICHL; i=i+1) begin
        gelu_appr #(
            .BW_GELU_IN(BW_GELU_IN),
            .BW_GELU_OUT(BW_GELU_OUT)
        )
        gelu_appr_inst(
        .clk(clk),
        .rstn(rstn),
        .gelu_din_i(gelu_din_d1[i*BW_GELU_IN+:BW_GELU_IN]), 
        .gelu_din_valid_i(gelu_din_valid_d1),   
        .point_pos_i(point_pos_d1), //0 1 3; 
        .trunc_select_i(trunc_select_d1),//1 2 3 4 0                           
        .gelu_dout_o(gelu_dout_o[i*BW_GELU_OUT+:BW_GELU_OUT]) 
        // .gelu_dout_valid_o(gelu_dout_valid_r[i]) 
        );
    end
endgenerate
reg gelu_dout_valid_r;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        gelu_dout_valid_r <= 1'b0;
    end
    else begin
        gelu_dout_valid_r <= gelu_din_valid_d1;
    end
end
assign gelu_dout_valid_o = gelu_dout_valid_r;
reg                                            mm_l_wt_cmp_d2; 
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        mm_l_wt_cmp_d2 <= 1'b0;
    end
    else begin
        mm_l_wt_cmp_d2 <= mm_l_wt_cmp_d1;
    end
end

assign mm_l_wt_cmp_o = mm_l_wt_cmp_d2;

endmodule
