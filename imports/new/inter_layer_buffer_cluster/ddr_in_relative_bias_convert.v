`timescale 1ns / 1ps

module ddr_in_relative_bias_convert #(
    parameter DDR_DATA_WIDTH     = 'd392,
    parameter NUM_PATCH          = 'd7,
    parameter SM_LENGTH          = 'd49,
    parameter BW                 = 'd8
)(
    input wire                                    clk,
    input wire                                    rstn,

    input wire [DDR_DATA_WIDTH-1:0]               ddr_din_i,
    input wire                                    ddr_din_valid_i,
    input wire [2:0]                              stage_state_i,
    input wire                                    block_compute_cmp_i,

    output wire [NUM_PATCH*SM_LENGTH*BW-1:0]      relative_bias_wt_din_o,  
    output wire                                   relative_bias_wt_en_o,
    output wire                                   relative_bias_wt_cmp_o
);

parameter NUM_DATA = 'd7;

reg [3:0]     cnt_ddr_in;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_ddr_in <= 'd0;
    end
    else if(ddr_din_valid_i)begin
        if(cnt_ddr_in==(NUM_DATA-1))begin
            cnt_ddr_in <= 'd0;
        end
        else begin
            cnt_ddr_in <= cnt_ddr_in + 1'b1;
        end
    end
end

reg [NUM_PATCH*SM_LENGTH*BW-1:0]        relative_bias_combine;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        relative_bias_combine <='d0;
    end
    else if(ddr_din_valid_i) begin
        relative_bias_combine <= {ddr_din_i,relative_bias_combine[NUM_PATCH*SM_LENGTH*BW-1:DDR_DATA_WIDTH]};
    end
end

// wire relative_bias_din_valid;
// wire relative_bias_din;
reg relative_bias_wt_en;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        relative_bias_wt_en <= 1'b0;
    end
    else if(ddr_din_valid_i&&(cnt_ddr_in==(NUM_DATA-1)))begin
        relative_bias_wt_en <= 1'b1;
    end
    else begin
        relative_bias_wt_en <= 1'b0;
    end
end
assign relative_bias_wt_en_o = relative_bias_wt_en;

assign relative_bias_wt_din_o = (relative_bias_wt_en_o)? relative_bias_combine:'d0;

localparam STG1_BLK1 = 'd0;
localparam STG1_BLK2 = 'd1;
localparam STG2_BLK1 = 'd2;
localparam STG2_BLK2 = 'd3;
localparam STG3_BLK1 = 'd4;
localparam STG3_BLK2 = 'd5;
localparam STG3_BLK3 = 'd6;
localparam STG3_BLK4 = 'd7;
localparam STG3_BLK5 = 'd8;
localparam STG3_BLK6 = 'd9;
localparam STG4_BLK1 = 'd10;
localparam STG4_BLK2 = 'd11;

reg [4-1:0]  current_state;
reg [4-1:0]  next_state;

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        current_state <= STG1_BLK1;
        // current_state <= STG4_BLK1;
    end
    else begin
        current_state <= next_state;
    end
end

reg [8-1:0]   cnt_relative_bias_tile;

// always @( *) begin
//     if(relative_bias_wt_en_o)begin
//         case (current_state)
//             STG1_BLK1: if(cnt_relative_bias_tile=='d20) next_state = STG2_BLK1; else next_state = current_state;
//             STG2_BLK1: if(cnt_relative_bias_tile=='d41) next_state = STG2_BLK2; else next_state = current_state;
//             STG2_BLK2: if(cnt_relative_bias_tile=='d41) next_state = STG3_BLK1; else next_state = current_state;
//             STG3_BLK1: if(cnt_relative_bias_tile=='d83) next_state = STG3_BLK2; else next_state = current_state;
//             STG3_BLK2: if(cnt_relative_bias_tile=='d83) next_state = STG4_BLK1; else next_state = current_state;
//             STG4_BLK1: if(cnt_relative_bias_tile=='d167) next_state = STG1_BLK1; else next_state = current_state;
//             default : next_state = current_state;
//         endcase
//     end
//     else begin
//         next_state = current_state;
//     end
// end

always @( *) begin
    case (current_state)
        STG1_BLK1: if(stage_state_i=='d3) begin
                       if(block_compute_cmp_i)  next_state = STG2_BLK1; else next_state = current_state;
                   end
                   else begin 
                       if(relative_bias_wt_en_o&&(cnt_relative_bias_tile=='d20)) next_state = STG2_BLK1; else next_state = current_state;
                   end
        STG2_BLK1: if(block_compute_cmp_i) next_state = STG2_BLK2; else next_state = current_state;
        // STG2_BLK1: if(relative_bias_wt_en_o&&(cnt_relative_bias_tile=='d41)) next_state = STG2_BLK2; else next_state = current_state;
        STG2_BLK2: if(block_compute_cmp_i) next_state = STG3_BLK1; else next_state = current_state;
        STG3_BLK1: if(block_compute_cmp_i) next_state = STG3_BLK2; else next_state = current_state;
        STG3_BLK2: if(block_compute_cmp_i) next_state = STG4_BLK1; else next_state = current_state;
        STG4_BLK1: if(block_compute_cmp_i) next_state = STG1_BLK1; else next_state = current_state;
        default : next_state = current_state;
    endcase
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_relative_bias_tile <= 'd0;
    end
    else if(relative_bias_wt_en_o)begin
        if(((current_state==STG1_BLK1)&&(cnt_relative_bias_tile=='d20))||((current_state==STG1_BLK2)&&(cnt_relative_bias_tile=='d20))
         ||((current_state==STG2_BLK1)&&(cnt_relative_bias_tile=='d41))||((current_state==STG2_BLK2)&&(cnt_relative_bias_tile=='d41))
         ||((current_state==STG3_BLK1)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK2)&&(cnt_relative_bias_tile=='d83))
         ||((current_state==STG3_BLK3)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK4)&&(cnt_relative_bias_tile=='d83))
         ||((current_state==STG3_BLK5)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK6)&&(cnt_relative_bias_tile=='d83))
         ||((current_state==STG4_BLK1)&&(cnt_relative_bias_tile=='d167))||((current_state==STG4_BLK2)&&(cnt_relative_bias_tile=='d167)))begin
            cnt_relative_bias_tile <= 'd0; 
         end
         else begin
            cnt_relative_bias_tile <= cnt_relative_bias_tile + 1'b1;
         end
    end 
end

reg relative_bias_wt_cmp;

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         relative_bias_wt_cmp <= 'd0;
//     end
//     else if(relative_bias_wt_en_o&&
//           (((current_state==STG1_BLK1)&&(cnt_relative_bias_tile=='d20))||((current_state==STG1_BLK2)&&(cnt_relative_bias_tile=='d20))
//          ||((current_state==STG2_BLK1)&&(cnt_relative_bias_tile=='d41))||((current_state==STG2_BLK2)&&(cnt_relative_bias_tile=='d41))
//          ||((current_state==STG3_BLK1)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK2)&&(cnt_relative_bias_tile=='d83))
//          ||((current_state==STG3_BLK3)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK4)&&(cnt_relative_bias_tile=='d83))
//          ||((current_state==STG3_BLK5)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK6)&&(cnt_relative_bias_tile=='d83))
//          ||((current_state==STG4_BLK1)&&(cnt_relative_bias_tile=='d167))||((current_state==STG4_BLK2)&&(cnt_relative_bias_tile=='d167))))begin
//             relative_bias_wt_cmp <= 'd1; 
//     end
//     else begin
//         relative_bias_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(relative_bias_wt_en_o&&
          (((current_state==STG1_BLK1)&&(cnt_relative_bias_tile=='d20))||((current_state==STG1_BLK2)&&(cnt_relative_bias_tile=='d20))
         ||((current_state==STG2_BLK1)&&(cnt_relative_bias_tile=='d41))||((current_state==STG2_BLK2)&&(cnt_relative_bias_tile=='d41))
         ||((current_state==STG3_BLK1)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK2)&&(cnt_relative_bias_tile=='d83))
         ||((current_state==STG3_BLK3)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK4)&&(cnt_relative_bias_tile=='d83))
         ||((current_state==STG3_BLK5)&&(cnt_relative_bias_tile=='d83))||((current_state==STG3_BLK6)&&(cnt_relative_bias_tile=='d83))
         ||((current_state==STG4_BLK1)&&(cnt_relative_bias_tile=='d167))||((current_state==STG4_BLK2)&&(cnt_relative_bias_tile=='d167))))begin
            relative_bias_wt_cmp = 'd1; 
    end
    else begin
        relative_bias_wt_cmp = 'd0;
    end
end

assign relative_bias_wt_cmp_o = relative_bias_wt_cmp;

endmodule //ddr_in_relative_bias_convert