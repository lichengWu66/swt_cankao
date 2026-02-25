`timescale 1ns / 1ps

// `default_nettype none

module ddr_in_bias_convert #(
    parameter DDR_DATA_WIDTH     = 'd512,
    // parameter NUM_PATCH          = 'd7,   // input tile:7*16   bias tile:16*32   output tile:7*32 
    // parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter BW                 = 'd8
)(
    input wire                                    clk,
    input wire                                    rstn,

    input wire [DDR_DATA_WIDTH-1:0]               ddr_din_i,
    input wire                                    ddr_din_valid_i,
    input wire                                    bias_o_buffer_full_i,
    input wire [2:0]                              stage_state_i,
    input wire                                    block_compute_cmp_i,

    output wire [NUM_OCHL*BW-1:0]                 bias_to_buffer_o,
    output wire                                   bias_qkv_wt_en_o,
    output wire                                   bias_qkv_wt_cmp_o,
    output wire                                   bias_e_wt_en_o,
    output wire                                   bias_e_wt_cmp_o,
    output wire                                   bias_h_wt_en_o,
    output wire                                   bias_h_wt_cmp_o,
    output wire                                   bias_m_wt_en_o,
    output wire                                   bias_m_wt_cmp_o,
    output wire                                   bias_o_wt_en_o,
    output wire                                   bias_o_wt_cmp_o,

    output wire                                   bias_o_buffer_full_o
);

// wire [NUM_OCHL*BW-1:0]     bias_din;
wire                       bias_din_valid;
assign bias_to_buffer_o = ddr_din_i[NUM_OCHL*BW-1:0];
assign bias_din_valid = ddr_din_valid_i;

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

reg [8-1:0]   cnt_bias_tile;

// always @( *) begin
//     if(bias_din_valid)begin
//         case (current_state)
//             STG1_BLK1: if(cnt_bias_tile=='d26) next_state = STG1_BLK2; else next_state = current_state;
//             STG1_BLK2: if(cnt_bias_tile=='d26) next_state = STG2_BLK1; else next_state = current_state;
//             STG2_BLK1: if(cnt_bias_tile=='d59) next_state = STG2_BLK2; else next_state = current_state;
//             STG2_BLK2: if(cnt_bias_tile=='d53) next_state = STG3_BLK1; else next_state = current_state;
//             STG3_BLK1: if(cnt_bias_tile=='d119) next_state = STG3_BLK2; else next_state = current_state;
//             STG3_BLK2: if(cnt_bias_tile=='d107) next_state = STG3_BLK3; else next_state = current_state;
//             STG3_BLK3: if(cnt_bias_tile=='d107) next_state = STG3_BLK4; else next_state = current_state;
//             STG3_BLK4: if(cnt_bias_tile=='d107) next_state = STG3_BLK5; else next_state = current_state;
//             STG3_BLK5: if(cnt_bias_tile=='d107) next_state = STG3_BLK6; else next_state = current_state;
//             STG3_BLK6: if(cnt_bias_tile=='d107) next_state = STG4_BLK1; else next_state = current_state;
//             STG4_BLK1: if(cnt_bias_tile=='d263) next_state = STG4_BLK2; else next_state = current_state;
//             STG4_BLK2: if(cnt_bias_tile=='d239) next_state = STG1_BLK1; else next_state = current_state;
//             default : next_state = current_state;
//         endcase
//     end
//     else begin
//         next_state = current_state;
//     end
// end

reg [2:0]   stage_state_delay[3:0];
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
       stage_state_delay[0] <= 'd0;
       stage_state_delay[1] <= 'd0;
       stage_state_delay[2] <= 'd0;
       stage_state_delay[3] <= 'd0;
    end
    else begin
       stage_state_delay[0] <= stage_state_i;
       stage_state_delay[1] <= stage_state_delay[0];
       stage_state_delay[2] <= stage_state_delay[1];
       stage_state_delay[3] <= stage_state_delay[2];
    end
end 

always @( *) begin
        case (current_state)
            // STG1_BLK1: if(bias_din_valid&&(cnt_bias_tile=='d20)) next_state = STG2_BLK1; else next_state = current_state;
            STG1_BLK1: if(stage_state_delay[3]=='d3) begin
                            if(block_compute_cmp_i)  next_state = STG2_BLK1; else next_state = current_state;
                       end
                       else begin 
                           if(bias_din_valid&&(cnt_bias_tile=='d20)) next_state = STG2_BLK1; else next_state = current_state;
                       end
            STG2_BLK1: if(block_compute_cmp_i) next_state = STG2_BLK2; else next_state = current_state;
            // STG2_BLK1: if(bias_din_valid&&(cnt_bias_tile=='d47)) next_state = STG2_BLK2; else next_state = current_state;
            STG2_BLK2: if(block_compute_cmp_i) next_state = STG3_BLK1; else next_state = current_state;
            STG3_BLK1: if(block_compute_cmp_i) next_state = STG3_BLK2; else next_state = current_state;
            STG3_BLK2: if(block_compute_cmp_i) next_state = STG4_BLK1; else next_state = current_state;
            STG4_BLK1: if(block_compute_cmp_i) next_state = STG1_BLK1; else next_state = current_state;
            default : next_state = current_state;
        endcase
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_bias_tile <= 'd0;
    end
    else if(bias_din_valid)begin
        if(((current_state==STG1_BLK1)&&(cnt_bias_tile=='d20))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d26))
         ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d47))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d41))
         ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d95))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d83))
         ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d107))
         ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d107))
         ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d191))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d239)))begin
            cnt_bias_tile <= 'd0; 
         end
         else begin
            cnt_bias_tile <= cnt_bias_tile + 1'b1;
         end
    end 
end

reg                                   bias_qkv_wt_en;
reg                                   bias_qkv_wt_cmp;
reg                                   bias_e_wt_en;
reg                                   bias_e_wt_cmp;
reg                                   bias_h_wt_en;
reg                                   bias_h_wt_cmp;
reg                                   bias_m_wt_en;
reg                                   bias_m_wt_cmp;
reg                                   bias_o_wt_en;
reg                                   bias_o_wt_cmp;

always @( *) begin
    case (current_state)
        STG1_BLK1:if(cnt_bias_tile<9) begin bias_qkv_wt_en = bias_din_valid;   end else begin bias_qkv_wt_en = 1'b0; end
        STG2_BLK1:if(cnt_bias_tile<18) begin bias_qkv_wt_en = bias_din_valid;  end else begin bias_qkv_wt_en = 1'b0; end
        STG2_BLK2:if(cnt_bias_tile<18) begin bias_qkv_wt_en = bias_din_valid;  end else begin bias_qkv_wt_en = 1'b0; end
        STG3_BLK1:if(cnt_bias_tile<36) begin bias_qkv_wt_en = bias_din_valid;  end else begin bias_qkv_wt_en = 1'b0; end
        STG3_BLK2:if(cnt_bias_tile<36) begin bias_qkv_wt_en = bias_din_valid;  end else begin bias_qkv_wt_en = 1'b0; end
        STG4_BLK1:if(cnt_bias_tile<72) begin bias_qkv_wt_en = bias_din_valid;  end else begin bias_qkv_wt_en = 1'b0; end
        default: begin bias_qkv_wt_en = 1'b0; end
    endcase
end

always @( *) begin
    case (current_state)
        STG1_BLK1:if((cnt_bias_tile>=9)&&(cnt_bias_tile<12)) begin bias_e_wt_en = bias_din_valid;  end else begin bias_e_wt_en = 1'b0; end
        STG2_BLK1:if((cnt_bias_tile>=18)&&(cnt_bias_tile<24)) begin bias_e_wt_en = bias_din_valid; end else begin bias_e_wt_en = 1'b0; end
        STG2_BLK2:if((cnt_bias_tile>=18)&&(cnt_bias_tile<24)) begin bias_e_wt_en = bias_din_valid; end else begin bias_e_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_bias_tile>=36)&&(cnt_bias_tile<48)) begin bias_e_wt_en = bias_din_valid; end else begin bias_e_wt_en = 1'b0; end
        STG3_BLK2:if((cnt_bias_tile>=36)&&(cnt_bias_tile<48)) begin bias_e_wt_en = bias_din_valid; end else begin bias_e_wt_en = 1'b0; end
        STG4_BLK1:if((cnt_bias_tile>=72)&&(cnt_bias_tile<96)) begin bias_e_wt_en = bias_din_valid; end else begin bias_e_wt_en = 1'b0; end
        default: begin bias_e_wt_en = 1'b0;  end
    endcase
end

always @( *) begin
    case (current_state)
        STG1_BLK1:if((cnt_bias_tile>=12)&&(cnt_bias_tile<18)) begin bias_h_wt_en = bias_din_valid;  end else begin bias_h_wt_en = 1'b0; end
        STG2_BLK1:if((cnt_bias_tile>=24)&&(cnt_bias_tile<36)) begin bias_h_wt_en = bias_din_valid;  end else begin bias_h_wt_en = 1'b0; end
        STG2_BLK2:if((cnt_bias_tile>=24)&&(cnt_bias_tile<36)) begin bias_h_wt_en = bias_din_valid;  end else begin bias_h_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_bias_tile>=48)&&(cnt_bias_tile<72)) begin bias_h_wt_en = bias_din_valid;  end else begin bias_h_wt_en = 1'b0; end
        STG3_BLK2:if((cnt_bias_tile>=48)&&(cnt_bias_tile<72)) begin bias_h_wt_en = bias_din_valid;  end else begin bias_h_wt_en = 1'b0; end
        STG4_BLK1:if((cnt_bias_tile>=96)&&(cnt_bias_tile<144)) begin bias_h_wt_en = bias_din_valid; end else begin bias_h_wt_en = 1'b0; end
        default: begin bias_h_wt_en = 1'b0; end
    endcase
end

always @( *) begin
    case (current_state)
        STG1_BLK1:if((cnt_bias_tile>=18)&&(cnt_bias_tile<21)) begin bias_m_wt_en = bias_din_valid;   end else begin bias_m_wt_en = 1'b0; end
        STG2_BLK1:if((cnt_bias_tile>=36)&&(cnt_bias_tile<42)) begin bias_m_wt_en = bias_din_valid;   end else begin bias_m_wt_en = 1'b0; end
        STG2_BLK2:if((cnt_bias_tile>=36)&&(cnt_bias_tile<42)) begin bias_m_wt_en = bias_din_valid;   end else begin bias_m_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_bias_tile>=72)&&(cnt_bias_tile<84)) begin bias_m_wt_en = bias_din_valid;  end else begin bias_m_wt_en = 1'b0; end 
        STG3_BLK2:if((cnt_bias_tile>=72)&&(cnt_bias_tile<84)) begin bias_m_wt_en = bias_din_valid;  end else begin bias_m_wt_en = 1'b0; end 
        STG4_BLK1:if((cnt_bias_tile>=144)&&(cnt_bias_tile<168)) begin bias_m_wt_en = bias_din_valid; end else begin bias_m_wt_en = 1'b0; end
        default: begin bias_m_wt_en = 1'b0;  end
    endcase
end

always @( *) begin
    case (current_state)
        STG2_BLK1:if((cnt_bias_tile>=42)&&(cnt_bias_tile<48)) begin bias_o_wt_en = bias_din_valid;   end else begin bias_o_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_bias_tile>=84)&&(cnt_bias_tile<96)) begin bias_o_wt_en = bias_din_valid; end else begin bias_o_wt_en = 1'b0; end
        STG4_BLK1:if((cnt_bias_tile>=168)&&(cnt_bias_tile<192)) begin bias_o_wt_en = bias_din_valid; end else begin bias_o_wt_en = 1'b0; end
        default: begin bias_o_wt_en = 1'b0;end
    endcase
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         bias_qkv_wt_cmp <= 'd0;
//     end
//     else if(bias_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d8))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d8))
//          ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d17))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d17))
//          ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d35))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d35))
//          ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d35))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d35))
//          ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d35))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d35))
//          ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d71))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d71))))begin
//             bias_qkv_wt_cmp <= 'd1; 
//     end
//     else begin
//         bias_qkv_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(bias_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d8))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d8))
         ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d17))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d17))
         ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d35))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d35))
         ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d35))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d35))
         ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d35))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d35))
         ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d71))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d71))))begin
            bias_qkv_wt_cmp = 'd1; 
    end
    else begin
        bias_qkv_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         bias_e_wt_cmp <= 'd0;
//     end
//     else if(bias_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d11))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d11))
//          ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d23))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d23))
//          ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d47))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d47))
//          ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d47))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d47))
//          ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d47))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d47))
//          ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d95))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d95))))begin
//             bias_e_wt_cmp <= 'd1; 
//     end
//     else begin
//         bias_e_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(bias_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d11))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d11))
         ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d23))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d23))
         ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d47))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d47))
         ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d47))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d47))
         ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d47))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d47))
         ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d95))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d95))))begin
            bias_e_wt_cmp = 'd1; 
    end
    else begin
        bias_e_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         bias_h_wt_cmp <= 'd0;
//     end
//     else if(bias_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d23))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d23))
//          ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d47))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d47))
//          ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d95))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d95))
//          ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d95))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d95))
//          ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d95))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d95))
//          ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d191))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d191))))begin
//             bias_h_wt_cmp <= 'd1; 
//     end
//     else begin
//         bias_h_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(bias_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d17))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d23))
         ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d35))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d35))
         ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d71))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d71))
         ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d95))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d95))
         ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d95))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d95))
         ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d143))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d191))))begin
            bias_h_wt_cmp = 'd1; 
    end
    else begin
        bias_h_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         bias_m_wt_cmp <= 'd0;
//     end
//     else if(bias_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d26))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d26))
//          ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d53))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d53))
//          ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d107))
//          ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d107))
//          ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d107))
//          ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d239))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d239))))begin
//             bias_m_wt_cmp <= 'd1; 
//     end
//     else begin
//         bias_m_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(bias_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_bias_tile=='d20))||((current_state==STG1_BLK2)&&(cnt_bias_tile=='d26))
         ||((current_state==STG2_BLK1)&&(cnt_bias_tile=='d41))||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d41))
         ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d83))||((current_state==STG3_BLK2)&&(cnt_bias_tile=='d83))
         ||((current_state==STG3_BLK3)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK4)&&(cnt_bias_tile=='d107))
         ||((current_state==STG3_BLK5)&&(cnt_bias_tile=='d107))||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d107))
         ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d167))||((current_state==STG4_BLK2)&&(cnt_bias_tile=='d239))))begin
            bias_m_wt_cmp = 'd1; 
    end
    else begin
        bias_m_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         bias_o_wt_cmp <= 'd0;
//     end
//     else if(bias_din_valid&&
//           (((current_state==STG1_BLK2)&&(cnt_bias_tile=='d32))
//          ||((current_state==STG2_BLK2)&&(cnt_bias_tile=='d65))
//          ||((current_state==STG3_BLK6)&&(cnt_bias_tile=='d131))))begin
//             bias_o_wt_cmp <= 'd1; 
//     end
//     else begin
//         bias_o_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(bias_din_valid&&
          (((current_state==STG2_BLK1)&&(cnt_bias_tile=='d47))
         ||((current_state==STG3_BLK1)&&(cnt_bias_tile=='d95))
         ||((current_state==STG4_BLK1)&&(cnt_bias_tile=='d191))))begin
            bias_o_wt_cmp = 'd1; 
    end
    else begin
        bias_o_wt_cmp = 'd0;
    end
end

reg bias_o_buffer_full;
always @( *) begin
    case (current_state)
        STG1_BLK1,STG1_BLK2,STG2_BLK2,STG3_BLK2,STG3_BLK3,STG3_BLK4,STG3_BLK5,STG3_BLK6,STG4_BLK2: bias_o_buffer_full = 1'b1;
        STG2_BLK1,STG3_BLK1,STG4_BLK1: bias_o_buffer_full = bias_o_buffer_full_i;
        default: bias_o_buffer_full = 1'b0;
    endcase
end

assign bias_qkv_wt_en_o  = bias_qkv_wt_en;
assign bias_qkv_wt_cmp_o = bias_qkv_wt_cmp;
assign bias_e_wt_en_o    = bias_e_wt_en;
assign bias_e_wt_cmp_o   = bias_e_wt_cmp;
assign bias_h_wt_en_o    = bias_h_wt_en;
assign bias_h_wt_cmp_o   = bias_h_wt_cmp;
assign bias_m_wt_en_o    = bias_m_wt_en;
assign bias_m_wt_cmp_o   = bias_m_wt_cmp;
assign bias_o_wt_en_o    = bias_o_wt_en;
assign bias_o_wt_cmp_o   = bias_o_wt_cmp;
assign bias_o_buffer_full_o = bias_o_buffer_full;

endmodule //ddr_in_bias_convert