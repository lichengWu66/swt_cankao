module feat_rw_buffer #(
    parameter DATA_WIDTH = 64  // 数据位宽
) (
    input  wire                  clk,              // 时钟信号
    input  wire                  rst_n,            // 复位信号（低有效）
    input  wire [13:0]           win_rd_num_i,
    input  wire [13:0]           win_wr_num_i,

    input  wire                  fifo1_wr_en,      // FIFO1 写入使能
    input  wire [DATA_WIDTH-1:0] fifo1_wr_data,    // FIFO1 写入数据
    input  wire                  block_occupied_i,
    output wire                  fifo1_rd_data_valid,      // FIFO1 读有效
    output wire [DATA_WIDTH-1:0] fifo1_rd_data,  // FIFO1 读取数据
    output wire [13:0]           fifo1_count, 
    output wire                  fifo1_empty,

    input  wire                   fifo2_wr_en,   // FIFO2 读取使能
    input  wire [2*DATA_WIDTH-1:0]  fifo2_wr_data,
    input  wire                   fifo2_rd_en,      // FIFO2 读取使能
    output wire [DATA_WIDTH-1:0]  fifo2_rd_data,    // FIFO2 读取数据
    output wire [13:0]            fifo2_count,
    output wire                   wr_buffer_ready      
  
);

//rd_buffer读使能和读有效
reg fifo1_rd_en;
reg fifo1_rd_data_valid_r;
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        fifo1_rd_en <= 1'b0;
    end else if (~block_occupied_i &&  fifo1_count >= win_rd_num_i) begin //开始读信号，且fifo中有一个窗的数据
        fifo1_rd_en <= 1'b1;
    end else if (fifo1_count == 'd1) begin //读到最后一个数后停止读操作
        fifo1_rd_en <= 1'b0;
    end
end
always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        fifo1_rd_data_valid_r <= 0;
    end else begin
        fifo1_rd_data_valid_r <= fifo1_rd_en;
    end
end
assign fifo1_rd_data_valid = fifo1_rd_data_valid_r;

//wr_buffer写ready信号
assign wr_buffer_ready = fifo2_count >= win_wr_num_i ?  1 : 0;


// FIFO1 实例化
fifo_bram_64x16384 fifo1 (
    .clk(clk),
    .srst(~rst_n),
    .din(fifo1_wr_data),
    .wr_en(fifo1_wr_en),
    .dout(fifo1_rd_data),
    .rd_en(fifo1_rd_en),
    .full(),
    .empty(fifo1_empty),
    .data_count(fifo1_count)
);

// FIFO2 实例化
fifo_bram_128_64 fifo2 (
    .clk(clk),
    .srst(~rst_n),
    .din(fifo2_wr_data),
    .wr_en(fifo2_wr_en), // FIFO2 写使能
    .dout(fifo2_rd_data),
    .rd_en(fifo2_rd_en),
    .full(),
    .empty(),
    .rd_data_count(fifo2_count)
);
endmodule

