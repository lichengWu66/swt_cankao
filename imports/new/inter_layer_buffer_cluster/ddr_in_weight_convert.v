`timescale 1ns / 1ps

// `default_nettype none

module ddr_in_weight_convert #(
    parameter DDR_DATA_WIDTH     = 'd512,
    // parameter NUM_PATCH          = 'd7,   // input tile:7*16   weight tile:16*32   output tile:7*32 
    parameter NUM_ICHL           = 'd16,
    parameter NUM_OCHL           = 'd32,
    parameter BW                 = 'd8
)(
    input wire                                    clk,
    input wire                                    rstn,

    input wire [DDR_DATA_WIDTH-1:0]               ddr_din_i,
    input wire                                    ddr_din_valid_i,
    input wire                                    weight_o_buffer_full_i,
    input wire [2:0]                              stage_state_i,
    input wire                                    block_compute_cmp_i,

    output wire [NUM_ICHL*NUM_OCHL*BW-1:0]        weight_to_buffer_o,
    output wire                                   weight_qkv_wt_en_o,
    output wire                                   weight_qkv_wt_cmp_o,
    output wire                                   weight_e_wt_en_o,
    output wire                                   weight_e_wt_cmp_o,
    output wire                                   weight_h_wt_en_o,
    output wire                                   weight_h_wt_cmp_o,
    output wire                                   weight_m_wt_en_o,
    output wire                                   weight_m_wt_cmp_o,
    output wire                                   weight_o_wt_en_o,
    output wire                                   weight_o_wt_cmp_o,

    output wire                                   weight_o_buffer_full_o
);

parameter NUM_DATA = 'd8;  //一个Weight的tile由8个ddr（DDR_DATA_WIDTH）数据组成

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

reg [NUM_ICHL*NUM_OCHL*BW-1:0]        weight_combine;
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        weight_combine <='d0;
    end
    else if (ddr_din_valid_i) begin
        weight_combine <= {ddr_din_i,weight_combine[NUM_ICHL*NUM_OCHL*BW-1:DDR_DATA_WIDTH]};
    end
end

// wire                            weight_din_valid;
// wire[NUM_ICHL*NUM_OCHL*BW-1:0]  weight_din;
// assign weight_din_valid = (ddr_din_valid_i&&(cnt_ddr_in==(NUM_DATA-1)))? 1'b1:1'b0;
reg weight_din_valid;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        weight_din_valid <= 1'b0;
    end
    else if(ddr_din_valid_i&&(cnt_ddr_in==(NUM_DATA-1)))begin
        weight_din_valid <= 1'b1;
    end
    else begin
        weight_din_valid <= 1'b0;
    end
end

assign weight_to_buffer_o = (weight_din_valid)? weight_combine:'d0;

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

reg [14-1:0]   cnt_weight_tile;

// always @( *) begin
//     if(weight_din_valid)begin
//         case (current_state)
//             STG1_BLK1: if(cnt_weight_tile=='d215) next_state = STG1_BLK2; else next_state = current_state;
//             STG1_BLK2: if(cnt_weight_tile=='d215) next_state = STG2_BLK1; else next_state = current_state;
//             STG2_BLK1: if(cnt_weight_tile=='d1007) next_state = STG2_BLK2; else next_state = current_state;
//             STG2_BLK2: if(cnt_weight_tile=='d863) next_state = STG3_BLK1; else next_state = current_state;
//             STG3_BLK1: if(cnt_weight_tile=='d4031) next_state = STG3_BLK2; else next_state = current_state;
//             STG3_BLK2: if(cnt_weight_tile=='d3455) next_state = STG3_BLK3; else next_state = current_state;
//             STG3_BLK3: if(cnt_weight_tile=='d3455) next_state = STG3_BLK4; else next_state = current_state;
//             STG3_BLK4: if(cnt_weight_tile=='d3455) next_state = STG3_BLK5; else next_state = current_state;
//             STG3_BLK5: if(cnt_weight_tile=='d3455) next_state = STG3_BLK6; else next_state = current_state;
//             STG3_BLK6: if(cnt_weight_tile=='d3455) next_state = STG4_BLK1; else next_state = current_state;
//             STG4_BLK1: if(cnt_weight_tile=='d16127) next_state = STG4_BLK2; else next_state = current_state;
//             STG4_BLK2: if(cnt_weight_tile=='d13823) next_state = STG1_BLK1; else next_state = current_state;
//             default : next_state = current_state;
//         endcase
//     end
//     else begin
//         next_state = current_state;
//     end
// end

always @( *) begin
    case (current_state)
        // STG1_BLK1: if(weight_din_valid&&(cnt_weight_tile=='d143)) next_state = STG2_BLK1; else next_state = current_state;
        STG1_BLK1: if(stage_state_i=='d3) begin
                       if(block_compute_cmp_i)  next_state = STG2_BLK1; else next_state = current_state;
                   end
                   else begin 
                       if(weight_din_valid&&(cnt_weight_tile=='d143)) next_state = STG2_BLK1; else next_state = current_state;
                   end
        STG2_BLK1: if(block_compute_cmp_i) next_state = STG2_BLK2; else next_state = current_state;
        // STG2_BLK1: if(weight_din_valid&&(cnt_weight_tile=='d719)) next_state = STG2_BLK2; else next_state = current_state;
        STG2_BLK2: if(block_compute_cmp_i) next_state = STG3_BLK1; else next_state = current_state;
        STG3_BLK1: if(block_compute_cmp_i) next_state = STG3_BLK2; else next_state = current_state;
        STG3_BLK2: if(block_compute_cmp_i) next_state = STG4_BLK1; else next_state = current_state;
        STG4_BLK1: if(block_compute_cmp_i) next_state = STG1_BLK1; else next_state = current_state;
        default : next_state = current_state;
    endcase
end

always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        cnt_weight_tile <= 'd0;
    end
    else if(weight_din_valid)begin
        if(((current_state==STG1_BLK1)&&(cnt_weight_tile=='d143))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d215))
         ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d719))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d575))
         ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d2879))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d2303))
         ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d3455))
         ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d3455))
         ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d11519))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d13823)))begin
            cnt_weight_tile <= 'd0; 
         end
         else begin
            cnt_weight_tile <= cnt_weight_tile + 1'b1;
         end
    end 
end

reg                                   weight_qkv_wt_en;
reg                                   weight_qkv_wt_cmp;
reg                                   weight_e_wt_en;
reg                                   weight_e_wt_cmp;
reg                                   weight_h_wt_en;
reg                                   weight_h_wt_cmp;
reg                                   weight_m_wt_en;
reg                                   weight_m_wt_cmp;
reg                                   weight_o_wt_en;
reg                                   weight_o_wt_cmp;

always @( *) begin
    case (current_state)
        STG1_BLK1:if(cnt_weight_tile<54) begin weight_qkv_wt_en = weight_din_valid;  end  else begin weight_qkv_wt_en = 1'b0;  end
        STG2_BLK1:if(cnt_weight_tile<216) begin weight_qkv_wt_en = weight_din_valid;   end else begin weight_qkv_wt_en = 1'b0; end
        STG2_BLK2:if(cnt_weight_tile<216) begin weight_qkv_wt_en = weight_din_valid;   end else begin weight_qkv_wt_en = 1'b0; end
        STG3_BLK1:if(cnt_weight_tile<864) begin weight_qkv_wt_en = weight_din_valid;   end else begin weight_qkv_wt_en = 1'b0; end
        STG3_BLK2:if(cnt_weight_tile<864) begin weight_qkv_wt_en = weight_din_valid;   end else begin weight_qkv_wt_en = 1'b0; end
        STG4_BLK1:if(cnt_weight_tile<3456) begin weight_qkv_wt_en = weight_din_valid;  end else begin weight_qkv_wt_en = 1'b0; end
        default: begin weight_qkv_wt_en = 1'b0; end
    endcase
end

always @( *) begin
    case (current_state)
        STG1_BLK1:if((cnt_weight_tile>=54)&&(cnt_weight_tile<72)) begin weight_e_wt_en = weight_din_valid;     end else begin weight_e_wt_en = 1'b0; end
        STG2_BLK1:if((cnt_weight_tile>=216)&&(cnt_weight_tile<288)) begin weight_e_wt_en = weight_din_valid;   end else begin weight_e_wt_en = 1'b0; end
        STG2_BLK2:if((cnt_weight_tile>=216)&&(cnt_weight_tile<288)) begin weight_e_wt_en = weight_din_valid;   end else begin weight_e_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_weight_tile>=864)&&(cnt_weight_tile<1152)) begin weight_e_wt_en = weight_din_valid;  end else begin weight_e_wt_en = 1'b0; end
        STG3_BLK2:if((cnt_weight_tile>=864)&&(cnt_weight_tile<1152)) begin weight_e_wt_en = weight_din_valid;  end else begin weight_e_wt_en = 1'b0; end
        STG4_BLK1:if((cnt_weight_tile>=3456)&&(cnt_weight_tile<4608)) begin weight_e_wt_en = weight_din_valid; end else begin weight_e_wt_en = 1'b0; end
        default: begin weight_e_wt_en = 1'b0; end
    endcase
end

always @( *) begin
    case (current_state)
        STG1_BLK1:if((cnt_weight_tile>=72)&&(cnt_weight_tile<108)) begin    weight_h_wt_en = weight_din_valid;  end else begin weight_h_wt_en = 1'b0; end
        STG2_BLK1:if((cnt_weight_tile>=288)&&(cnt_weight_tile<432)) begin   weight_h_wt_en = weight_din_valid;  end else begin weight_h_wt_en = 1'b0; end
        STG2_BLK2:if((cnt_weight_tile>=288)&&(cnt_weight_tile<432)) begin   weight_h_wt_en = weight_din_valid;  end else begin weight_h_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_weight_tile>=1152)&&(cnt_weight_tile<1728)) begin weight_h_wt_en = weight_din_valid;  end else begin weight_h_wt_en = 1'b0; end
        STG3_BLK2:if((cnt_weight_tile>=1152)&&(cnt_weight_tile<1728)) begin weight_h_wt_en = weight_din_valid;  end else begin weight_h_wt_en = 1'b0; end
        STG4_BLK1:if((cnt_weight_tile>=4608)&&(cnt_weight_tile<6912)) begin weight_h_wt_en = weight_din_valid;  end else begin weight_h_wt_en = 1'b0; end
        default: begin weight_h_wt_en = 1'b0; end
    endcase
end

always @( *) begin
    case (current_state)
        STG1_BLK1:if((cnt_weight_tile>=108)&&(cnt_weight_tile<144)) begin weight_m_wt_en = weight_din_valid;    end else begin weight_m_wt_en = 1'b0;  end
        STG2_BLK1:if((cnt_weight_tile>=432)&&(cnt_weight_tile<576)) begin weight_m_wt_en = weight_din_valid;    end else begin weight_m_wt_en = 1'b0;  end
        STG2_BLK2:if((cnt_weight_tile>=432)&&(cnt_weight_tile<576)) begin weight_m_wt_en = weight_din_valid;    end else begin weight_m_wt_en = 1'b0;  end
        STG3_BLK1:if((cnt_weight_tile>=1728)&&(cnt_weight_tile<2304)) begin weight_m_wt_en = weight_din_valid;  end else begin weight_m_wt_en = 1'b0;  end
        STG3_BLK2:if((cnt_weight_tile>=1728)&&(cnt_weight_tile<2304)) begin weight_m_wt_en = weight_din_valid;  end else begin weight_m_wt_en = 1'b0;  end
        STG4_BLK1:if((cnt_weight_tile>=6912)&&(cnt_weight_tile<9216)) begin weight_m_wt_en = weight_din_valid; end else begin weight_m_wt_en = 1'b0;  end
        default: begin weight_m_wt_en = 1'b0; end
    endcase
end


always @( *) begin
    case (current_state)
        STG2_BLK1:if((cnt_weight_tile>=576)&&(cnt_weight_tile<720)) begin weight_o_wt_en = weight_din_valid;    end else begin weight_o_wt_en = 1'b0; end
        STG3_BLK1:if((cnt_weight_tile>=2304)&&(cnt_weight_tile<2880)) begin weight_o_wt_en = weight_din_valid;   end else begin weight_o_wt_en = 1'b0; end
        STG4_BLK1:if((cnt_weight_tile>=9216)&&(cnt_weight_tile<11520)) begin weight_o_wt_en = weight_din_valid; end else begin weight_o_wt_en = 1'b0; end
        default: begin weight_o_wt_en = 1'b0; end
    endcase
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         weight_qkv_wt_cmp <= 'd0;
//     end
//     else if(weight_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d53))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d53))
//          ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d215))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d215))
//          ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d863))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d863))
//          ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d863))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d863))
//          ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d863))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d863))
//          ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d3455))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d3455))))begin
//             weight_qkv_wt_cmp <= 'd1; 
//     end
//     else begin
//         weight_qkv_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(weight_din_valid&&
    (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d53))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d53))
    ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d215))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d215))
    ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d863))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d863))
    ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d863))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d863))
    ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d863))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d863))
    ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d3455))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d3455))))begin
        weight_qkv_wt_cmp = 'd1; 
    end
    else begin
        weight_qkv_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         weight_e_wt_cmp <= 'd0;
//     end
//     else if(weight_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d71))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d71))
//          ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d287))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d287))
//          ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d1151))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d1151))
//          ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d1151))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d1151))
//          ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d1151))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d1151))
//          ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d4607))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d4607))))begin
//             weight_e_wt_cmp <= 'd1; 
//     end
//     else begin
//         weight_e_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(weight_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d71))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d71))
         ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d287))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d287))
         ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d1151))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d1151))
         ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d1151))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d1151))
         ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d1151))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d1151))
         ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d4607))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d4607))))begin
            weight_e_wt_cmp = 'd1; 
    end
    else begin
        weight_e_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         weight_h_wt_cmp <= 'd0;
//     end
//     else if(weight_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d143))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d143))
//          ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d575))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d575))
//          ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d2303))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d2303))
//          ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d2303))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d2303))
//          ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d2303))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d2303))
//          ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d9215))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d9215))))begin
//             weight_h_wt_cmp <= 'd1; 
//     end
//     else begin
//         weight_h_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(weight_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d107))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d143))
         ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d431))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d431))
         ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d1727))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d1727))
         ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d2303))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d2303))
         ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d2303))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d2303))
         ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d6911))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d9215))))begin
            weight_h_wt_cmp = 'd1; 
    end
    else begin
        weight_h_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         weight_m_wt_cmp <= 'd0;
//     end
//     else if(weight_din_valid&&
//           (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d215))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d215))
//          ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d863))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d863))
//          ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d3455))
//          ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d3455))
//          ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d3455))
//          ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d13823))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d13823))))begin
//             weight_m_wt_cmp <= 'd1; 
//     end
//     else begin
//         weight_m_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(weight_din_valid&&
          (((current_state==STG1_BLK1)&&(cnt_weight_tile=='d143))||((current_state==STG1_BLK2)&&(cnt_weight_tile=='d215))
         ||((current_state==STG2_BLK1)&&(cnt_weight_tile=='d575))||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d575))
         ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d2303))||((current_state==STG3_BLK2)&&(cnt_weight_tile=='d2303))
         ||((current_state==STG3_BLK3)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK4)&&(cnt_weight_tile=='d3455))
         ||((current_state==STG3_BLK5)&&(cnt_weight_tile=='d3455))||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d3455))
         ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d9215))||((current_state==STG4_BLK2)&&(cnt_weight_tile=='d13823))))begin
            weight_m_wt_cmp = 'd1; 
    end
    else begin
        weight_m_wt_cmp = 'd0;
    end
end

// always @(posedge clk or negedge rstn) begin
//     if(!rstn)begin
//         weight_o_wt_cmp <= 'd0;
//     end
//     else if(weight_din_valid&&
//           (((current_state==STG1_BLK2)&&(cnt_weight_tile=='d365))
//          ||((current_state==STG2_BLK2)&&(cnt_weight_tile=='d1439))
//          ||((current_state==STG3_BLK6)&&(cnt_weight_tile=='d5759))))begin
//             weight_o_wt_cmp <= 'd1; 
//     end
//     else begin
//         weight_o_wt_cmp <= 'd0;
//     end
// end

always @( *) begin
    if(weight_din_valid&&
          (((current_state==STG2_BLK1)&&(cnt_weight_tile=='d719))
         ||((current_state==STG3_BLK1)&&(cnt_weight_tile=='d2879))
         ||((current_state==STG4_BLK1)&&(cnt_weight_tile=='d11519))))begin
            weight_o_wt_cmp = 'd1; 
    end
    else begin
        weight_o_wt_cmp = 'd0;
    end
end

reg weight_o_buffer_full;
always @( *) begin
    case (current_state)
        STG1_BLK1,STG1_BLK2,STG2_BLK2,STG3_BLK2,STG3_BLK3,STG3_BLK4,STG3_BLK5,STG3_BLK6,STG4_BLK2: weight_o_buffer_full = 1'b1;
        STG2_BLK1,STG3_BLK1,STG4_BLK1: weight_o_buffer_full = weight_o_buffer_full_i;
        default: weight_o_buffer_full = 1'b0;
    endcase
end


assign weight_qkv_wt_en_o  = weight_qkv_wt_en;
assign weight_qkv_wt_cmp_o = weight_qkv_wt_cmp;
assign weight_e_wt_en_o    = weight_e_wt_en;
assign weight_e_wt_cmp_o   = weight_e_wt_cmp;
assign weight_h_wt_en_o    = weight_h_wt_en;
assign weight_h_wt_cmp_o   = weight_h_wt_cmp;
assign weight_m_wt_en_o    = weight_m_wt_en;
assign weight_m_wt_cmp_o   = weight_m_wt_cmp;
assign weight_o_wt_en_o    = weight_o_wt_en;
assign weight_o_wt_cmp_o   = weight_o_wt_cmp;
assign weight_o_buffer_full_o = weight_o_buffer_full;

endmodule //ddr_in_weight_convert