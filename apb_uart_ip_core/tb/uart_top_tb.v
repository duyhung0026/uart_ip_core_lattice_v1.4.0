`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:
// Design Name: 
// Module Name: uart_top_tb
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


module uart_top_tb;
parameter CLK_PERIOD = 20; // 50 MHz system clock

reg clk_i;
reg rst_n_i;
reg tx_fifo_clr_i;
reg rx_fifo_clr_i;

reg [7:0] dlr_lsb_i;
reg [7:0] dlr_msb_i;

reg [1:0] char_len_sel_i;
reg stop_bit_ctrl_i;
reg parity_en_i;
reg even_parity_sel_i;
reg stick_parity_en_i;
reg break_ctrl_en_i;

reg thr_wr_i;
reg [7:0] thr_data_i;
wire thr_empty_o;
wire xmitr_empty_o;
wire tx_ready_n_o;

reg rbr_rd_i;
reg lsr_rd_i;
wire [7:0] rbr_data_o;
wire data_rdy_o;
wire overrun_err_o;
wire parity_err_o;
wire framing_err_o;
wire break_cond_o;
wire rx_ready_n_o;
wire [4:0] rx_fifo_cnt_o;

reg loopback_en;
reg ext_rxd;
wire rxd_i;
wire txd_o;

integer pass_cnt = 0;
integer fail_cnt = 0;
integer k;

// Mux between internal loopback (txd_o) and external stimulus (ext_rxd)
assign rxd_i = loopback_en ? txd_o : ext_rxd;

uart_top u_dut (
.clk_i (clk_i),
.rst_n_i (rst_n_i),
.tx_fifo_clr_i (tx_fifo_clr_i),
.rx_fifo_clr_i (rx_fifo_clr_i),
.dlr_lsb_i (dlr_lsb_i),
.dlr_msb_i (dlr_msb_i),
.char_len_sel_i (char_len_sel_i),
.stop_bit_ctrl_i (stop_bit_ctrl_i),
.parity_en_i (parity_en_i),
.even_parity_sel_i (even_parity_sel_i),
.stick_parity_en_i (stick_parity_en_i),
.break_ctrl_en_i (break_ctrl_en_i),
.thr_wr_i (thr_wr_i),
.thr_data_i (thr_data_i),
.thr_empty_o (thr_empty_o),
.xmitr_empty_o (xmitr_empty_o),
.tx_ready_n_o (tx_ready_n_o),
.rbr_rd_i (rbr_rd_i),
.lsr_rd_i (lsr_rd_i),
.rbr_data_o (rbr_data_o),
.data_rdy_o (data_rdy_o),
.overrun_err_o (overrun_err_o),
.parity_err_o (parity_err_o),
.framing_err_o (framing_err_o),
.break_cond_o (break_cond_o),
.rx_ready_n_o (rx_ready_n_o),
.rx_fifo_cnt_o (rx_fifo_cnt_o),
.rxd_i (rxd_i),
.txd_o (txd_o)
);

initial begin
clk_i = 0;
forever #(CLK_PERIOD/2) clk_i = ~clk_i;
end

task reset_dut;
begin
rst_n_i = 1'b0;
tx_fifo_clr_i = 1'b0;
rx_fifo_clr_i = 1'b0;
{dlr_msb_i, dlr_lsb_i} = 16'd32; // divisor = 32 -> 2 clks/tick -> 32 clks/bit
char_len_sel_i = 2'b11; // 8-bit
stop_bit_ctrl_i = 1'b0; // 1 stop bit
parity_en_i = 1'b0;
even_parity_sel_i = 1'b0;
stick_parity_en_i = 1'b0;
break_ctrl_en_i = 1'b0;
thr_wr_i = 1'b0;
thr_data_i = 8'h00;
rbr_rd_i = 1'b0;
lsr_rd_i = 1'b0;
loopback_en = 1'b1; // Default to loopback mode
ext_rxd = 1'b1;
repeat (10) @(posedge clk_i);
rst_n_i = 1'b1;
repeat (5) @(posedge clk_i);
end
endtask

// Scoreboard check for RX status & data
task check_rx;
input [319:0] tc_name;
input [7:0] exp_data;
input exp_rdy;
input exp_ov;
input exp_pe;
input exp_fe;
input exp_brk;
input [4:0] exp_cnt;
begin
#1;
if ((rbr_data_o === exp_data) &&
(data_rdy_o === exp_rdy) &&
(rx_ready_n_o === ~exp_rdy) &&
(overrun_err_o === exp_ov) &&
(parity_err_o === exp_pe) &&
(framing_err_o === exp_fe) &&
(break_cond_o === exp_brk) &&
(rx_fifo_cnt_o === exp_cnt)) begin
$display("[PASS] %0s | Data=0x%h, Rdy=%b, Cnt=%0d, Err(O/P/F/B)=%b%b%b%b",
tc_name, rbr_data_o, data_rdy_o, rx_fifo_cnt_o, overrun_err_o, parity_err_o, framing_err_o, break_cond_o);
pass_cnt = pass_cnt + 1;
end else begin
$display("[FAIL] %0s", tc_name);
$display("EXP: Data=0x%h, Rdy=%b, Cnt=%0d, Err(O/P/F/B)=%b%b%b%b",
exp_data, exp_rdy, exp_cnt, exp_ov, exp_pe, exp_fe, exp_brk);
$display("GOT: Data=0x%h, Rdy=%b, Cnt=%0d, Err(O/P/F/B)=%b%b%b%b",
rbr_data_o, data_rdy_o, rx_fifo_cnt_o, overrun_err_o, parity_err_o, framing_err_o, break_cond_o);
fail_cnt = fail_cnt + 1;
end
end
endtask

// Scoreboard check for TX status (in FIFO mode: tx_ready_n_o == XMIT FIFO full)
task check_tx_status;
input [319:0] tc_name;
input exp_thr_empty;
input exp_xmitr_empty;
input exp_tx_ready_n;
begin
#1;
if ((thr_empty_o === exp_thr_empty) &&
(xmitr_empty_o === exp_xmitr_empty) &&
(tx_ready_n_o === exp_tx_ready_n)) begin
$display("[PASS] %0s | THR_Emp=%b, XMITR_Emp=%b, TX_Rdy_n=%b",
tc_name, thr_empty_o, xmitr_empty_o, tx_ready_n_o);
pass_cnt = pass_cnt + 1;
end else begin
$display("[FAIL] %0s", tc_name);
$display("EXP: THR_Emp=%b, XMITR_Emp=%b, TX_Rdy_n=%b", exp_thr_empty, exp_xmitr_empty, exp_tx_ready_n);
$display("GOT: THR_Emp=%b, XMITR_Emp=%b, TX_Rdy_n=%b", thr_empty_o, xmitr_empty_o, tx_ready_n_o);
fail_cnt = fail_cnt + 1;
end
end
endtask

// Write 1 byte to XMIT FIFO (waits until XMIT FIFO is not full)
task write_thr;
input [7:0] data;
begin
wait (tx_ready_n_o == 1'b0);
@(posedge clk_i);
thr_data_i = data;
thr_wr_i = 1'b1;
@(posedge clk_i);
thr_wr_i = 1'b0;
end
endtask

// Read RBR (1-cycle strobe)
task read_rbr;
begin
@(posedge clk_i);
rbr_rd_i = 1'b1;
@(posedge clk_i);
rbr_rd_i = 1'b0;
end
endtask

// Read LSR to clear latched errors (1-cycle strobe)
task read_lsr;
begin
@(posedge clk_i);
lsr_rd_i = 1'b1;
@(posedge clk_i);
lsr_rd_i = 1'b0;
end
endtask

// Flush both FIFOs
task flush_fifos;
begin
@(posedge clk_i);
tx_fifo_clr_i = 1'b1;
rx_fifo_clr_i = 1'b1;
@(posedge clk_i);
tx_fifo_clr_i = 1'b0;
rx_fifo_clr_i = 1'b0;
end
endtask

// External UART Frame Driver (used when loopback_en = 0)
task send_ext_frame;
input [7:0] data;
input inject_pe;
input inject_fe;
input integer clks_per_bit;
integer i, num_bits;
reg p_bit;
reg [7:0] masked_data;
begin
num_bits = char_len_sel_i + 5;
masked_data = 8'h00;

// Start bit
ext_rxd = 1'b0;
repeat (clks_per_bit) @(posedge clk_i);

// Data bits
for (i = 0; i < num_bits; i = i + 1) begin
ext_rxd = data[i];
masked_data[i] = data[i];
repeat (clks_per_bit) @(posedge clk_i);
end

// Parity bit
if (parity_en_i) begin
if (stick_parity_en_i)
p_bit = ~even_parity_sel_i;
else
p_bit = even_parity_sel_i ? (^masked_data) : (~^masked_data);

ext_rxd = inject_pe ? ~p_bit : p_bit;
repeat (clks_per_bit) @(posedge clk_i);
end

// Stop bit
ext_rxd = inject_fe ? 1'b0 : 1'b1;
repeat (clks_per_bit) @(posedge clk_i);

ext_rxd = 1'b1;
repeat (4) @(posedge clk_i);
end
endtask

initial begin
// ---------------------------------------------------------------------
// 1. Reset & Idle Status Verification
reset_dut();
check_tx_status("TC_TOP_01: TX Initial Idle", 1'b1, 1'b1, 1'b0);
check_rx("TC_TOP_02: RX Initial Idle", 8'h00, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 5'd0);

// ---------------------------------------------------------------------
// 2. Loopback Data Length Tests (8-bit, 5-bit, 6-bit, 7-bit)
loopback_en = 1'b1;
parity_en_i = 1'b0;
stop_bit_ctrl_i = 1'b0;

// 8-bit Loopback
char_len_sel_i = 2'b11;
write_thr(8'hA5);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_03: Loopback 8-bit 0xA5", 8'hA5, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

// 5-bit Loopback
char_len_sel_i = 2'b00;
write_thr(8'hFF);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_04: Loopback 5-bit 0x1F", 8'h1F, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

// 6-bit Loopback
char_len_sel_i = 2'b01;
write_thr(8'hFF);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_05: Loopback 6-bit 0x3F", 8'h3F, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

// 7-bit Loopback
char_len_sel_i = 2'b10;
write_thr(8'hFF);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_06: Loopback 7-bit 0x7F", 8'h7F, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

// ---------------------------------------------------------------------
// 3. Parity Modes & Stop Bit Variations (Loopback)
char_len_sel_i = 2'b11;
parity_en_i = 1'b1;

// Even Parity
even_parity_sel_i = 1'b1;
stick_parity_en_i = 1'b0;
write_thr(8'h5A);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_07: Loopback Even Parity", 8'h5A, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

// Odd Parity
even_parity_sel_i = 1'b0;
write_thr(8'hC3);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_08: Loopback Odd Parity", 8'hC3, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

// Stick Parity (Space = 0) + 2 Stop Bits
stick_parity_en_i = 1'b1;
even_parity_sel_i = 1'b1;
stop_bit_ctrl_i = 1'b1;
write_thr(8'h96);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_09: Stick Parity + 2 Stop", 8'h96, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);

stick_parity_en_i = 1'b0;
parity_en_i = 1'b0;
stop_bit_ctrl_i = 1'b0;

// ---------------------------------------------------------------------
// 4. 16-Word XMIT & RCVR FIFO Burst Streaming (Loopback)
// Byte 0 moves to TSR; next 16 bytes fill XMIT FIFO completely
write_thr(8'hA0);
repeat (3) @(posedge clk_i); // Wait for 0xA0 to load into TSR
for (k = 1; k <= 16; k = k + 1) begin
write_thr(8'hA0 + k[7:0]);
end
check_tx_status("TC_TOP_10: XMIT FIFO Full (16B)", 1'b0, 1'b0, 1'b1);

// Wait until 16 bytes arrive in RCVR FIFO (0xA0..0xAF)
wait (rx_fifo_cnt_o == 5'd16);
check_rx("TC_TOP_11: 16B Burst RCVR Full", 8'hA0, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd16);

// Drain 15 bytes from RCVR FIFO while 17th byte (0xB0) finishes shifting
for (k = 0; k < 15; k = k + 1) begin
read_rbr();
end
wait (xmitr_empty_o == 1'b1);
repeat (5) @(posedge clk_i);
// 2 bytes left in RCVR FIFO: 0xAF (head) and 0xB0
check_rx("TC_TOP_12: Burst Tail Verify 0xAF", 8'hAF, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd2);
read_rbr();
check_rx("TC_TOP_12b: Last Byte 0xB0", 8'hB0, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();

// TC_TOP_13: Flush FIFOs mid-operation
write_thr(8'hD1);
write_thr(8'hD2);
flush_fifos();
check_tx_status("TC_TOP_13a: Flush XMIT FIFO", 1'b1, u_dut.xmitr_empty_o, 1'b0);
wait (xmitr_empty_o == 1'b1);
flush_fifos();
check_rx("TC_TOP_13b: Flush RCVR FIFO", 8'h00, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 5'd0);

// ---------------------------------------------------------------------
// 5. Dynamic Baud Rate Reconfiguration
{dlr_msb_i, dlr_lsb_i} = 16'd64; // Slow down baud rate by 2x
repeat (10) @(posedge clk_i);
write_thr(8'hE7);
wait (data_rdy_o == 1'b1);
check_rx("TC_TOP_14: Dynamic Baud DLR=64", 8'hE7, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();
wait (xmitr_empty_o == 1'b1);
{dlr_msb_i, dlr_lsb_i} = 16'd32; // Restore divisor = 32

// ---------------------------------------------------------------------
// 6. Full-Duplex Simultaneous TX & RX (Independent Data Streams)
loopback_en = 1'b0;
ext_rxd = 1'b1;
repeat (10) @(posedge clk_i);

fork
begin
write_thr(8'h55);
wait (xmitr_empty_o == 1'b1);
end
begin
send_ext_frame(8'hAA, 0, 0, 32);
end
join
check_rx("TC_TOP_15: Full-Duplex RX 0xAA", 8'hAA, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 5'd1);
read_rbr();

// ---------------------------------------------------------------------
// 7. Break Condition Generation (TX) & Detection (RX)
loopback_en = 1'b1;
break_ctrl_en_i = 1'b1;
repeat (10 * 32) @(posedge clk_i);
break_ctrl_en_i = 1'b0;
repeat (2 * 32) @(posedge clk_i);
check_rx("TC_TOP_16: TX->RX Break Detect", 8'h00, 1'b1, 1'b0, 1'b0, 1'b1, 1'b1, 5'd1);
read_rbr();
read_lsr();

// ---------------------------------------------------------------------
// 8. External Error Injection & 16-Byte Overrun Verification
loopback_en = 1'b0;
parity_en_i = 1'b1;
even_parity_sel_i = 1'b1;

// Inject Parity + Framing Error
send_ext_frame(8'h77, 1, 1, 32);
check_rx("TC_TOP_17: Ext Parity+Frame Err", 8'h77, 1'b1, 1'b0, 1'b1, 1'b1, 1'b0, 5'd1);
read_rbr();
read_lsr();
check_rx("TC_TOP_18: LSR Errors Cleared", 8'h77, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 5'd0);
parity_en_i = 1'b0;

// Inject Overrun Error on 16-word RCVR FIFO (send 17 bytes)
for (k = 0; k < 16; k = k + 1) begin
send_ext_frame(8'h30 + k[7:0], 0, 0, 32);
end
send_ext_frame(8'h99, 0, 0, 32); // 17th byte overflows FIFO
check_rx("TC_TOP_19: Ext 16B Overrun Err", 8'h30, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 5'd16);
flush_fifos();
read_lsr();

repeat (10) @(posedge clk_i);
$display("============================================");
$display("UART_TOP FIFO TEST SUMMARY: PASS = %0d | FAIL = %0d", pass_cnt, fail_cnt);

$finish;
end
endmodule
