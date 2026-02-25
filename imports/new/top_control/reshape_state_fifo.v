`timescale 1ns / 1ps

//`default_nettype none

module reshape_state_fifo #(
    parameter FIFO_DEPTH         = 'd10,
    parameter NUM_ICHL_GROUP     = 'd192, // 3072/16   max_ichal/tile_ichal
    parameter NUM_OCHL_GROUP     = 'd96
)(
    input wire                                   clk,
    input wire                                   rstn,
    
    input wire                                   fifo_push_i,
    input wire                                   fifo_pop_i,
    input wire [3:0]                             reshape_state_i,
    // input wire [$clog2(NUM_ICHL_GROUP)-1:0]      num_ichal_group_i,
    input wire [$clog2(NUM_OCHL_GROUP)-1:0]      num_ochal_group_i,
    
    output wire                                  fifo_empty_o,
    output wire                                  fifo_full_o,
    output wire [3:0]                            reshape_state_o,
    // output wire [$clog2(NUM_ICHL_GROUP)-1:0]     num_ichal_group_o,
    output wire [$clog2(NUM_OCHL_GROUP)-1:0]     num_ochal_group_o 
);

reg [$clog2(FIFO_DEPTH)-1:0]    push_addr;
reg [$clog2(FIFO_DEPTH)-1:0]    pop_addr;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        push_addr <='d0;
    end
    else if(fifo_push_i)begin
        if((push_addr+1'b1)==FIFO_DEPTH)begin
            push_addr <='d0;
        end
        else begin
            push_addr <=push_addr+1'b1;
        end
    end
end
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        pop_addr <='d0;
    end
    else if(fifo_pop_i)begin
        if((pop_addr+1'b1)==FIFO_DEPTH)begin
            pop_addr <='d0;
        end
        else begin
            pop_addr <=pop_addr+1'b1;
        end
    end
end

reg [3:0]                          reshape_state_reg[FIFO_DEPTH-1:0];
// reg [$clog2(NUM_ICHL_GROUP)-1:0]   num_ichal_group_reg[FIFO_DEPTH-1:0];
reg [$clog2(NUM_OCHL_GROUP)-1:0]   num_ochal_group_reg[FIFO_DEPTH-1:0];


genvar i;
generate
    for ( i=0; i<FIFO_DEPTH; i=i+1) begin
        always @(posedge clk or negedge rstn) begin
            if(!rstn)begin
                reshape_state_reg[i] <='d0;
                // num_ichal_group_reg[i] <='d0;
                num_ochal_group_reg[i] <='d0;
            end
            // else if(fifo_push_i&&(push_addr==i))begin
            else if(push_addr==i)begin
                reshape_state_reg[i] <= reshape_state_i;
                // num_ichal_group_reg[i] <=num_ichal_group_i;
                num_ochal_group_reg[i] <=num_ochal_group_i;
            end
        end
    end
endgenerate

// genvar i;
// generate
//     for ( i=0; i<FIFO_DEPTH; i=i+1) begin
//         always @( *) begin
//             if(push_addr==i)begin
//                 reshape_state_reg[i] <= reshape_state_i;
//                 num_ochal_group_reg[i] <=num_ochal_group_i;
//             end
//         end
//     end
// endgenerate

reg [$clog2(FIFO_DEPTH):0]    pushed_data;
always @(posedge clk or negedge rstn) begin
    if(!rstn)begin
        pushed_data <='d0;
    end
    else begin
        case({fifo_push_i,fifo_pop_i})
            2'b01:  pushed_data <=pushed_data-1'b1;
            2'b10:  pushed_data <=pushed_data+1'b1;
        endcase
    end
end

assign fifo_empty_o =(pushed_data=='d0)?1'b1:1'b0;
assign fifo_full_o =(pushed_data==FIFO_DEPTH)?1'b1:1'b0;

reg [3:0]   reshape_state_selected;
// reg [3:0]   num_ichal_group_selected;
reg [$clog2(NUM_OCHL_GROUP)-1:0]   num_ochal_group_selected;


always @( *) begin
    case (pop_addr)
        'd0: begin reshape_state_selected = reshape_state_reg[0];  num_ochal_group_selected = num_ochal_group_reg[0]; end 
        'd1: begin reshape_state_selected = reshape_state_reg[1];  num_ochal_group_selected = num_ochal_group_reg[1]; end
        'd2: begin reshape_state_selected = reshape_state_reg[2];  num_ochal_group_selected = num_ochal_group_reg[2]; end
        'd3: begin reshape_state_selected = reshape_state_reg[3];  num_ochal_group_selected = num_ochal_group_reg[3]; end
        'd4: begin reshape_state_selected = reshape_state_reg[4];  num_ochal_group_selected = num_ochal_group_reg[4]; end
        'd5: begin reshape_state_selected = reshape_state_reg[5];  num_ochal_group_selected = num_ochal_group_reg[5]; end
        'd6: begin reshape_state_selected = reshape_state_reg[6];  num_ochal_group_selected = num_ochal_group_reg[6]; end
        'd7: begin reshape_state_selected = reshape_state_reg[7];  num_ochal_group_selected = num_ochal_group_reg[7]; end
        'd8: begin reshape_state_selected = reshape_state_reg[8];  num_ochal_group_selected = num_ochal_group_reg[8]; end
        'd9: begin reshape_state_selected = reshape_state_reg[9];  num_ochal_group_selected = num_ochal_group_reg[9]; end
        default:begin reshape_state_selected = 'd0;  num_ochal_group_selected = 'd0; end
    endcase
end

assign reshape_state_o = reshape_state_selected;  
// assign num_ichal_group_o = num_ichal_group_selected; 
assign num_ochal_group_o = num_ochal_group_selected;


endmodule //reshape_state_fifo