module PatchMerge #(
    parameter URAM_DATA_WIDTH = 64,
    parameter TWO_ROW_NUM= 28 // 14 -> 28
) (
    input  wire                           clk,
    input  wire                           rst_n,
    input  wire [URAM_DATA_WIDTH-1  : 0]  uram_data_i,
    input  wire                           uram_data_val_i,
    output wire [URAM_DATA_WIDTH-1 : 0]   pcmerged_data_o,
    output wire                           pcmerged_data_val_o,

    input  wire [9:0]                     col_max_i,
    input  wire [6:0]                     uram_data_num_i
);

wire [7:0] two_uram_data_num;
// assign two_uram_data_num = uram_data_num_i << 1;
assign two_uram_data_num = uram_data_num_i;
//wire
wire                         fifo1_wr_en;
wire [URAM_DATA_WIDTH-1 : 0] fifo1_din;
wire                         fifo1_rd_en;
wire [URAM_DATA_WIDTH-1 : 0] fifo1_dout;
wire                         fifo1_empty;
wire [9:0]                   fifo1_count;

wire                         fifo2_wr_en;
wire [URAM_DATA_WIDTH-1 : 0] fifo2_din;
wire                         fifo2_rd_en;
wire [URAM_DATA_WIDTH-1 : 0] fifo2_dout;
wire [9:0]                   fifo2_count;

//reg
reg [9:0] wr_col_cnt;
reg wr_row_flag;

//select which fifo to store with a cnt
//for cnt = 0 in the last time
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        wr_col_cnt <= 'd0;
        wr_row_flag <= 1'b0;
    end else if (uram_data_val_i) begin
        if (wr_col_cnt == col_max_i - 1) begin
            wr_col_cnt <= 'd0;
            wr_row_flag <= ~ wr_row_flag;  
        end else begin
            wr_col_cnt <= wr_col_cnt + 'd1;
            wr_row_flag <= wr_row_flag;
        end
    end
end

// assign fifo1_wr_en = is_pcmerged_i ? (~wr_row_flag & uram_data_val_i) : 1'b0;
assign fifo1_wr_en = ~wr_row_flag & uram_data_val_i;
assign fifo1_din   = uram_data_i;
// assign fifo2_wr_en = is_pcmerged_i ? (wr_row_flag & uram_data_val_i) : 1'b0;
assign fifo2_wr_en = wr_row_flag & uram_data_val_i;
assign fifo2_din   = uram_data_i;

//when store two row begin to read
reg rd_start;
reg [7:0] rd_cnt1;
reg [4:0] rd_cnt2;

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        rd_start <= 1'b0;
    end else if (fifo2_count >= col_max_i & ~rd_start) begin //row 2 last one begin to rd
        rd_start <= 1'b1;
    end else if (rd_cnt1 == two_uram_data_num - 1 & rd_cnt2 == TWO_ROW_NUM - 1) begin
        rd_start <= 1'b0;
    end else begin
        rd_start <= rd_start;
    end
end

reg rd_row_flag;
//read data from fifo
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        rd_cnt1 <= 'd0;
        rd_cnt2 <= 'd0;
        rd_row_flag <= 1'b0;
    end else if (rd_start) begin
        if (rd_cnt1 == two_uram_data_num - 1) begin
            rd_cnt1 <= 'd0;
            rd_row_flag <= ~rd_row_flag;
            if (rd_cnt2 == TWO_ROW_NUM - 1) begin
                rd_cnt2 <= 'd0;    
            end else begin
                rd_cnt2 <= rd_cnt2 + 'd1;
            end
        end else begin
            rd_cnt1 <= rd_cnt1 + 'd1;
            rd_row_flag <= rd_row_flag;
        end
    end
end

reg fifo1_rd_en_dly;
reg fifo2_rd_en_dly;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        fifo1_rd_en_dly <= 1'b0;
        fifo2_rd_en_dly <= 1'b0;
    end else begin
        fifo1_rd_en_dly <= fifo1_rd_en;
        fifo2_rd_en_dly <= fifo2_rd_en;
    end
end
assign fifo1_rd_en = rd_start & ~rd_row_flag;
assign fifo2_rd_en = rd_start & rd_row_flag;
assign pcmerged_data_val_o = fifo1_rd_en_dly | fifo2_rd_en_dly;
assign pcmerged_data_o = fifo1_rd_en_dly ? fifo1_dout : fifo2_dout;

//Store the row1 data
row_fifo row1_fifo (
    .srst         (~rst_n     ),            
    .clk          (clk        ),                       
    .din          (fifo1_din  ),             
    .wr_en        (fifo1_wr_en),        
    .rd_en        (fifo1_rd_en),           
    .dout         (fifo1_dout ),               
    .full         (           ),                
    .empty        (fifo1_empty),
    .data_count   (fifo1_count)  
);

//Store the row2 data
row_fifo row2_fifo (
    .srst         (~rst_n     ),            
    .clk          (clk        ),                       
    .din          (fifo2_din  ),             
    .wr_en        (fifo2_wr_en),        
    .rd_en        (fifo2_rd_en),           
    .dout         (fifo2_dout ),               
    .full         (           ),                
    .empty        (           ),  
    .data_count   (fifo2_count)  
);
    
endmodule