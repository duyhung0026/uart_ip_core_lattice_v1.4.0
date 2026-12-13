`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/14/2026 08:19:49 PM
// Design Name: 
// Module Name: uart_top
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


module uart_top(
input  wire       clk_i,
input  wire       rst_n_i,
input  wire       tx_fifo_clr_i,
input  wire       rx_fifo_clr_i,

input  wire [7:0] dlr_lsb_i,
input  wire [7:0] dlr_msb_i,

input  wire [1:0] char_len_sel_i,
input  wire       stop_bit_ctrl_i,
input  wire       parity_en_i,
input  wire       even_parity_sel_i,
input  wire       stick_parity_en_i,
input  wire       break_ctrl_en_i,

input  wire       thr_wr_i,
input  wire [7:0] thr_data_i,
output wire       thr_empty_o,
output wire       xmitr_empty_o,
output wire       tx_ready_n_o,

input  wire       rbr_rd_i,
input  wire       lsr_rd_i,
output wire [7:0] rbr_data_o,
output wire       data_rdy_o,
output wire       overrun_err_o,
output wire       parity_err_o,
output wire       framing_err_o,
output wire       break_cond_o,
output wire       rx_ready_n_o,
output wire [4:0] rx_fifo_cnt_o,

input  wire       rxd_i,
output wire       txd_o
);

wire baud_tick;

baud_gen u_baud_gen (
.clk_i       (clk_i),
.rst_n_i     (rst_n_i),
.dlr_lsb_i   (dlr_lsb_i),
.dlr_msb_i   (dlr_msb_i),
.baud_tick_o (baud_tick)
);

uart_tx u_uart_tx (
.clk_i             (clk_i),
.rst_n_i           (rst_n_i),
.fifo_clr_i        (tx_fifo_clr_i),
.baud_tick_i       (baud_tick),
.char_len_sel_i    (char_len_sel_i),
.stop_bit_ctrl_i   (stop_bit_ctrl_i),
.parity_en_i       (parity_en_i),
.even_parity_sel_i (even_parity_sel_i),
.stick_parity_en_i (stick_parity_en_i),
.break_ctrl_en_i   (break_ctrl_en_i),
.thr_wr_i          (thr_wr_i),
.thr_data_i        (thr_data_i),
.thr_empty_o       (thr_empty_o),
.xmitr_empty_o     (xmitr_empty_o),
.tx_ready_n_o      (tx_ready_n_o),
.txd_o             (txd_o)
);

rx_top u_rx_top (
.clk_i             (clk_i),
.rst_n_i           (rst_n_i),
.fifo_clr_i        (rx_fifo_clr_i),
.baud_tick_i       (baud_tick),
.rxd_i             (rxd_i),
.char_len_sel_i    (char_len_sel_i),
.parity_en_i       (parity_en_i),
.even_parity_sel_i (even_parity_sel_i),
.stick_parity_en_i (stick_parity_en_i),
.rbr_rd_i          (rbr_rd_i),
.lsr_rd_i          (lsr_rd_i),
.rbr_data_o        (rbr_data_o),
.data_rdy_o        (data_rdy_o),
.overrun_err_o     (overrun_err_o),
.parity_err_o      (parity_err_o),
.framing_err_o     (framing_err_o),
.break_cond_o      (break_cond_o),
.rx_ready_n_o      (rx_ready_n_o),
.rx_fifo_cnt_o     (rx_fifo_cnt_o)
);

endmodule
