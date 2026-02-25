
`timescale 1ns / 1ps

module em_bias_buffer_ceil #(
    parameter RAM_DEPTH = 24,
    parameter RAM_WIDTH = 256
)(
    input wire                               clk,
    input wire                               rstn,

    input wire                               ena,
    input wire                               wea,
    input wire [$clog2(RAM_DEPTH)-1:0]       addra,
    input wire [RAM_WIDTH-1:0]               dina,

    output wire [RAM_WIDTH-1:0]              douta                          
);

reg [RAM_WIDTH-1:0]      ram[RAM_DEPTH-1:0];

// write logic
genvar i;
generate
    for (i =0 ; i<RAM_DEPTH; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                ram[i] <= 'd0;
            end
            else if(ena&&wea&&(addra==i))begin
                ram[i] <= dina;
            end
            else begin
                ram[i] <= ram[i];
            end
        end
    end
endgenerate

reg [RAM_WIDTH-1:0]              rd_dout;    

// read logic
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        rd_dout <= 'd0;
    end
    else if(ena&&(!wea))begin
        case (addra)
            'd0:  rd_dout <= ram[0];
            'd1:  rd_dout <= ram[1];
            'd2:  rd_dout <= ram[2];
            'd3:  rd_dout <= ram[3];
            'd4:  rd_dout <= ram[4];
            'd5:  rd_dout <= ram[5];
            'd6:  rd_dout <= ram[6];
            'd7:  rd_dout <= ram[7];
            'd8:  rd_dout <= ram[8];
            'd9:  rd_dout <= ram[9];
            'd10: rd_dout <= ram[10];
            'd11: rd_dout <= ram[11];
            'd12: rd_dout <= ram[12];
            'd13: rd_dout <= ram[13];
            'd14: rd_dout <= ram[14];
            'd15: rd_dout <= ram[15];
            'd16: rd_dout <= ram[16];
            'd17: rd_dout <= ram[17];
            'd18: rd_dout <= ram[18];
            'd19: rd_dout <= ram[19];
            'd20: rd_dout <= ram[20];
            'd21: rd_dout <= ram[21];
            'd22: rd_dout <= ram[22];
            'd23: rd_dout <= ram[23];
            default: rd_dout <= 'd0;
        endcase
    end
    else begin
        rd_dout <= rd_dout;
    end
end

assign douta = rd_dout;

endmodule