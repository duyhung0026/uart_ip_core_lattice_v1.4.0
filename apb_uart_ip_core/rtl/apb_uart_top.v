`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:
// Design Name: 
// Module Name: apb_uart_top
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

module apb_uart_top
#(parameter ADDR_W = 6,
parameter DATA_W = 32)
(
// System Clock & Active-Low Reset
input wire apb_pclk_i,
input wire apb_presetn_i,

// AMBA APB Slave Interface
input wire apb_psel_i,
input wire apb_penable_i,
input wire apb_pwrite_i,
input wire [ADDR_W-1:0] apb_paddr_i,
input wire [DATA_W-1:0] apb_pwdata_i,
output wire apb_pready_o,
output wire apb_pslverr_o,
output wire [DATA_W-1:0] apb_prdata_o,

// Interrupt & Serial UART Interface
output wire int_o,
input wire rxd_i,
output wire txd_o,
output wire rx_ready_n_o,
output wire tx_ready_n_o
);

// Internal Register Bus wires
wire reg_wr;
wire reg_rd;
wire [ADDR_W-1:0] reg_addr;
wire [DATA_W-1:0] reg_wdata;
wire [DATA_W-1:0] reg_rdata;

// Internal FIFO Flush & Count wires
wire tx_fifo_clr;
wire rx_fifo_clr;
wire [4:0] rx_fifo_cnt;

// Internal Control & Datapath wires
wire [7:0] dlr_lsb;
wire [7:0] dlr_msb;
wire [1:0] char_len_sel;
wire stop_bit_ctrl;
wire parity_en;
wire even_parity_sel;
wire stick_parity_en;
wire break_ctrl_en;

wire thr_wr;
wire [7:0] thr_data;
wire thr_empty;
wire xmitr_empty;

wire rbr_rd;
wire lsr_rd;
wire [7:0] rbr_data;
wire data_rdy;
wire overrun_err;
wire parity_err;
wire framing_err;
wire break_cond;

// =========================================================================
// 1. AMBA APB Slave Interface
apb_slave #(
.ADDR_W (ADDR_W),
.DATA_W (DATA_W)
) u_apb_slave (
.apb_psel_i    (apb_psel_i),
.apb_penable_i (apb_penable_i),
.apb_pwrite_i  (apb_pwrite_i),
.apb_paddr_i   (apb_paddr_i),
.apb_pwdata_i  (apb_pwdata_i),
.apb_pready_o  (apb_pready_o),
.apb_pslverr_o (apb_pslverr_o),
.apb_prdata_o  (apb_prdata_o),
.reg_wr_o      (reg_wr),
.reg_rd_o      (reg_rd),
.reg_addr_o    (reg_addr),
.reg_wdata_o   (reg_wdata),
.reg_rdata_i   (reg_rdata)
);

// =========================================================================
// 2. UART Register File & Priority Interrupt Controller
uart_reg_file #(
.ADDR_W (ADDR_W),
.DATA_W (DATA_W)
) u_uart_reg_file (
.clk_i             (apb_pclk_i),
.rst_n_i           (apb_presetn_i),
.reg_wr_i          (reg_wr),
.reg_rd_i          (reg_rd),
.reg_addr_i        (reg_addr),
.reg_wdata_i       (reg_wdata),
.reg_rdata_o       (reg_rdata),
.tx_fifo_clr_o     (tx_fifo_clr),
.rx_fifo_clr_o     (rx_fifo_clr),
.dlr_lsb_o         (dlr_lsb),
.dlr_msb_o         (dlr_msb),
.char_len_sel_o    (char_len_sel),
.stop_bit_ctrl_o   (stop_bit_ctrl),
.parity_en_o       (parity_en),
.even_parity_sel_o (even_parity_sel),
.stick_parity_en_o (stick_parity_en),
.break_ctrl_en_o   (break_ctrl_en),
.thr_wr_o          (thr_wr),
.thr_data_o        (thr_data),
.thr_empty_i       (thr_empty),
.xmitr_empty_i     (xmitr_empty),
.rbr_rd_o          (rbr_rd),
.lsr_rd_o          (lsr_rd),
.rbr_data_i        (rbr_data),
.data_rdy_i        (data_rdy),
.overrun_err_i     (overrun_err),
.parity_err_i      (parity_err),
.framing_err_i     (framing_err),
.break_cond_i      (break_cond),
.rx_fifo_cnt_i     (rx_fifo_cnt),
.int_o             (int_o)
);

// =========================================================================
// 3. UART Core Datapath (Baud Gen + 16-word TX FIFO + 16-word RX FIFO)
uart_top u_uart_top (
.clk_i             (apb_pclk_i),
.rst_n_i           (apb_presetn_i),
.tx_fifo_clr_i     (tx_fifo_clr),
.rx_fifo_clr_i     (rx_fifo_clr),
.dlr_lsb_i         (dlr_lsb),
.dlr_msb_i         (dlr_msb),
.char_len_sel_i    (char_len_sel),
.stop_bit_ctrl_i   (stop_bit_ctrl),
.parity_en_i       (parity_en),
.even_parity_sel_i (even_parity_sel),
.stick_parity_en_i (stick_parity_en),
.break_ctrl_en_i   (break_ctrl_en),
.thr_wr_i          (thr_wr),
.thr_data_i        (thr_data),
.thr_empty_o       (thr_empty),
.xmitr_empty_o     (xmitr_empty),
.tx_ready_n_o      (tx_ready_n_o),
.rbr_rd_i          (rbr_rd),
.lsr_rd_i          (lsr_rd),
.rbr_data_o        (rbr_data),
.data_rdy_o        (data_rdy),
.overrun_err_o     (overrun_err),
.parity_err_o      (parity_err),
.framing_err_o     (framing_err),
.break_cond_o      (break_cond),
.rx_ready_n_o      (rx_ready_n_o),
.rx_fifo_cnt_o     (rx_fifo_cnt),
.rxd_i             (rxd_i),
.txd_o             (txd_o)
);
endmodule