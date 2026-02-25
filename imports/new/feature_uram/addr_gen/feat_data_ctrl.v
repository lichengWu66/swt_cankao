// `default_nettype wire
module feat_data_ctrl #(
    parameter URAM_DATA_WIDTH = 64,
    parameter URAM_ADDR_WIDTH = 20,
    parameter ROM_ADDR_WIDTH = 14   //dim48: 
)(
    input  wire                         clk,
    input  wire                         rst_n,
    //外部网口信号
    input  wire                         init_img_rdy,
    input  wire                         BRAM_PORTA_0_en_i,
    input  wire                         ext_wr_en_i,
    input  wire [URAM_ADDR_WIDTH-1 : 0] ext_wr_addr_i, 
    input  wire [URAM_DATA_WIDTH-1 : 0] ext_wr_dinb_i,
    input  wire                         eth_rx_ready_i,
    output wire                         eth_rx_start_o,
    output wire                         final_rx_start_o,
    output wire [URAM_DATA_WIDTH-1 : 0] eth_wr_dout_o,
    //block相关信号
    input  wire                         block_occupied_i,
    output wire                         rd_buffer_rd_data_vaild_o,
    output wire [URAM_DATA_WIDTH-1:0]   rd_buffer_rd_data_o,
    input  wire                         wr_buffer_wr_en_i,
    input  wire [2*URAM_DATA_WIDTH-1:0]   wr_buffer_wr_data_i,

    //转换模块状态
    output wire [3:0]                   state_o
);

//addr_rom
wire                            rom_en;
wire [ROM_ADDR_WIDTH-1 : 0]     rom_addr;
//stage_sel
wire                            is_pcmerged_w;
wire [6:0]                      uram_data_num_w;
wire [9:0]                      win_local_col_max_w;
wire [3:0]                      win_local_row_rd_max_w;
wire [3:0]                      win_local_row_wr_max_w;
wire [4:0]                      win_global_col_max_w;
wire [4:0]                      win_global_row_max_w;
wire [ROM_ADDR_WIDTH-1 : 0]     rom_first_addr_rd_w;
wire [ROM_ADDR_WIDTH-1 : 0]     rom_first_addr_wr_w;
wire                            is_shifted_w;
wire [9:0]                      shift_num_w;
//uram_rw_addr_ctrl
wire                            layer_switch_w;
wire                            layer_switch_finish_w;
wire [13:0]                     win_rd_num_w;
wire [13:0]                     win_wr_num_w;
//uram
wire [URAM_ADDR_WIDTH - 1:0]    uram_rw_first_addr_w;
wire                            uram_rd_en_w;
wire                            uram_wr_en_w;
wire [URAM_ADDR_WIDTH - 1:0]    uram_rw_addr_w;
wire [URAM_DATA_WIDTH - 1:0]    uram_dina;
wire [URAM_DATA_WIDTH - 1:0]    uram_dout;
//rw_buffer
wire                            rd_buffer_wr_en_w1;//addr_gen模块产生的
wire                            rd_buffer_wr_en_w2;//最终进入fifo的
wire [URAM_DATA_WIDTH-1:0]      rd_buffer_wr_data_w;
wire [URAM_DATA_WIDTH-1:0]      rd_buffer_rd_data_w;
wire                            wr_buffer_rd_en_w;
// wire                            wr_buffer_wr_en_w;
wire [2*URAM_DATA_WIDTH-1:0]      wr_buffer_wr_data_w;
wire [13:0]                     fifo1_count;
wire [13:0]                     fifo2_count;
//patchmerge
wire                            pcmerge_data_val_w;
wire                            pcmerged_data_val_w;
wire [URAM_DATA_WIDTH-1:0]      pcmerged_data_w;
wire                            rd_buffer_empty;
wire                            wr_buffer_ready;

uram_rw_addr_gen #(
    .URAM_ADDR_WIDTH(URAM_ADDR_WIDTH),
    .ROM_ADDR_WIDTH(ROM_ADDR_WIDTH)
) u_uram_rw_addr_gen (
    .clk                      (clk                   ),
    .rst_n                    (rst_n                 ),
    // .init_img_rdy             (init_img_rdy          ),
    //stage_sel                                  
    .win_local_col_max_i      (win_local_col_max_w   ),
    .win_local_row_rd_max_i   (win_local_row_rd_max_w),
    .win_local_row_wr_max_i   (win_local_row_wr_max_w),
    .win_global_col_max_i     (win_global_col_max_w  ),
    .win_global_row_max_i     (win_global_row_max_w  ),
    .rom_first_addr_rd_i      (rom_first_addr_rd_w   ),
    .rom_first_addr_wr_i      (rom_first_addr_wr_w   ),
    .is_shifted_i             (is_shifted_w          ),
    .shift_num_i              (shift_num_w           ),
    .layer_switch_finish_i    (layer_switch_finish_w ),
    .layer_switch_o           (layer_switch_w        ),
    //addr_rom 
    .rom_en_o                 (rom_en                ),
    .rom_addr_o               (rom_addr              ),
    //uram
    .uram_rw_first_addr_i     (uram_rw_first_addr_w  ),
    .uram_rw_addr_o           (uram_rw_addr_w        ),
    .uram_rd_en_o             (uram_rd_en_w          ),
    .uram_wr_en_o             (uram_wr_en_w          ),
    //rw_buffer 
    .rd_buffer_empty_i        (rd_buffer_empty       ),
    .wr_buffer_ready_i        (wr_buffer_ready       ),
    .rd_buffer_wr_en_o        (rd_buffer_wr_en_w1    ),
    .wr_buffer_rd_en_o        (wr_buffer_rd_en_w     )
);

addr_rom u_addr_rom (
    .clka                     (clk                   ),   
    .ena                      (rom_en                ),    
    .addra                    (rom_addr              ),      
    .douta                    (uram_rw_first_addr_w  )       
);

stage_sel #(
    .ROM_ADDR_WIDTH(ROM_ADDR_WIDTH)
) u_stage_sel (
    .clk                      (clk                   ),
    .rst_n                    (rst_n                 ),
    .layer_switch_i           (layer_switch_w        ),
    .layer_switch_finish_o    (layer_switch_finish_w ),
    .init_img_rdy             (init_img_rdy          ),
    
    .is_pcmerged_o            (is_pcmerged_w         ),
    .uram_data_num_o          (uram_data_num_w       ),
    .win_local_col_max_o      (win_local_col_max_w   ),
    .win_local_row_rd_max_o   (win_local_row_rd_max_w), 
    .win_local_row_wr_max_o   (win_local_row_wr_max_w), 
    .win_global_col_max_o     (win_global_col_max_w  ),
    .win_global_row_max_o     (win_global_row_max_w  ),
      
    .rom_first_addr_rd_o      (rom_first_addr_rd_w   ),
    .rom_first_addr_wr_o      (rom_first_addr_wr_w   ),
    .is_shifted_o             (is_shifted_w          ),
    .shift_num_o              (shift_num_w           ),
         
    .win_rd_num_o             (win_rd_num_w          ),
    .win_wr_num_o             (win_wr_num_w          ),
    .state_o                  (state_o               ),

    .eth_rx_ready_i           (eth_rx_ready_i        ),
    .eth_rx_start_o           (eth_rx_start_o        ),
    .final_rx_start_o         (final_rx_start_o      )
);

assign rd_buffer_wr_en_w2  = is_pcmerged_w ? pcmerged_data_val_w : rd_buffer_wr_en_w1;
assign rd_buffer_wr_data_w = is_pcmerged_w ? pcmerged_data_w : uram_dout; 
assign wr_buffer_wr_data_w = {wr_buffer_wr_data_i[URAM_DATA_WIDTH-1:0],wr_buffer_wr_data_i[2*URAM_DATA_WIDTH-1:URAM_DATA_WIDTH]};
feat_rw_buffer #(
    .DATA_WIDTH (URAM_DATA_WIDTH) 
) u_feat_rw_buffer(
    .clk                      (clk                 ),        
    .rst_n                    (rst_n               ),
    .win_rd_num_i             (win_rd_num_w       ),
    .win_wr_num_i             (win_wr_num_w       ),
        
    .fifo1_wr_en              (rd_buffer_wr_en_w2  ),
    .fifo1_wr_data            (rd_buffer_wr_data_w ),        
    // .fifo1_wr_en              (rd_buffer_wr_en_w1  ),
    // .fifo1_wr_data            (uram_dout ), 

    .block_occupied_i         (block_occupied_i     ),
    .fifo1_rd_data_valid      (rd_buffer_rd_data_vaild_o),
    .fifo1_rd_data            (rd_buffer_rd_data_o ),
    .fifo1_count              (fifo1_count         ),
    .fifo1_empty              (rd_buffer_empty     ),  

    .fifo2_wr_en              (wr_buffer_wr_en_i   ),
    .fifo2_wr_data            (wr_buffer_wr_data_w ),//高位先存          
    .fifo2_rd_data            (uram_dina           ),        
    .fifo2_rd_en              (wr_buffer_rd_en_w   ), 
    .fifo2_count              (fifo2_count         ),
    .wr_buffer_ready          (wr_buffer_ready     )
);

// trans_block #(
//     .DATA_WIDTH (URAM_DATA_WIDTH) 
// ) u_trans_block(
//     .clk                      (clk                ),        
//     .rst_n                    (rst_n              ),

//     .win_rd_num_i             (win_rd_num_w       ),
//     .win_wr_num_i             (win_wr_num_w       ),

//     .fifo1_rd_en              (rd_buffer_rd_en_w  ), 
//     .fifo1_rd_data            (rd_buffer_rd_data_w),
//     .fifo1_count              (fifo1_count        ),
                
//     .fifo2_wr_en              (wr_buffer_wr_en_w  ),
//     .fifo2_wr_data            (wr_buffer_wr_data_w),
//     .fifo2_count              (fifo2_count        ),
//     .wr_buffer_ready          (wr_buffer_ready    )
// );

// wire [0:0] wea;
// assign ena = uram_rd_en_w | uram_wr_en_w;
// b_uram u_b_uram(
//     .clka                     (clk           ),
//     .ena                      (1             ),//NOTE:对于bram来说ena需要一直使能,不然加寄存器后，最后一位读出会有问题
//     .wea                      (uram_wr_en_w  ),
//     .addra                    (uram_rw_addr_w),
//     .dina                     (uram_dina     ),
//     .douta                    (uram_dout     )
// );

dual_port_uram u_dual_port_uram(
    .clka                     (clk           ),
    //on chip
    .rsta                     (~rst_n        ),
    .ena                      (1             ),
    .wea                      (uram_wr_en_w  ),
    .addra                    (uram_rw_addr_w),
    .dina                     (uram_dina     ),
    .douta                    (uram_dout     ),
    //off chip
    .rstb                     (~rst_n        ),
    .enb                      (BRAM_PORTA_0_en_i             ),
    .web                      (ext_wr_en_i   ),
    .addrb                    (ext_wr_addr_i ),
    .dinb                     (ext_wr_dinb_i ),
    .doutb                    (eth_wr_dout_o)
);


assign pcmerge_data_val_w = rd_buffer_wr_en_w1 & is_pcmerged_w;
PatchMerge #(
    .URAM_DATA_WIDTH (URAM_DATA_WIDTH)
) u_patch_merge(
    .clk                      (clk                ),
    .rst_n                    (rst_n              ),
    .uram_data_i              (uram_dout          ),
    .uram_data_val_i          (pcmerge_data_val_w ),       
    // .uram_data_val_i          (0 ),       
    .pcmerged_data_o          (pcmerged_data_w    ),
    .pcmerged_data_val_o      (pcmerged_data_val_w),
    .col_max_i                (win_local_col_max_w),
    .uram_data_num_i          (uram_data_num_w    )
);

endmodule
