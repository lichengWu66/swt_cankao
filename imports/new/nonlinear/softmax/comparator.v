`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/07/06 10:07:12
// Design Name: 
// Module Name: comparator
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

module comparator#(
    parameter BW_DATA = 8
)(
    input wire                   clk,
    input wire                   rstn,
    input wire [BW_DATA-1:0]     data1,   //signed
    input wire [BW_DATA-1:0]     data2,   //signed

    output wire [BW_DATA-1:0]    max       
    );

//输入输出都是补码

// assign max = (data1>data2)? data1:data2;

reg [BW_DATA-1:0]   max_reg;
always @( *) begin
    case({data2[BW_DATA-1],data1[BW_DATA-1]})
        2'b01: max_reg = data2;
        2'b10: max_reg = data1;
        2'b00,2'b11:
            if(data1[BW_DATA-2:0]>data2[BW_DATA-2:0])begin
                max_reg = data1;
            end
            else begin
                max_reg = data2;
            end
        // 2'b11:
        //     if(data1[BW_DATA-2:0]>data2[BW_DATA-2:0])begin
        //         max_reg = data2;
        //     end
        //     else begin
        //         max_reg = data1;
        //     end
        default: max_reg = 'd0;
    endcase
end

assign max = max_reg;

endmodule
