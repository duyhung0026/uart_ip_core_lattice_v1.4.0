`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:
// Design Name: 
// Module Name: apb_uart_top_tb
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


module apb_uart_top_tb;
parameter CLK_PERIOD = 20; // 50 MHz APB PCLK
parameter ADDR_W = 6;
parameter DATA_W = 32;

// Register Offsets
localparam [5:0] ADDR_RBR_THR = 6'h00;
localparam [5:0] ADDR_IER     = 6'h04;
localparam [5:0] ADDR_IIR_FCR = 6'h08;
localparam [5:0] ADDR_LCR     = 6'h0C;
localparam [5:0] ADDR_RSVD    = 6'h10;
localparam [5:0] ADDR_LSR     = 6'h14;
localparam [5:0] ADDR_DLR_LSB = 6'h20;
localparam [5:0] ADDR_DLR_MSB = 6'h24;

reg apb_pclk_i;
reg apb_presetn_i;

reg apb_psel_i;
reg apb_penable_i;
reg apb_pwrite_i;
reg [ADDR_W-1:0] apb_paddr_i;
reg [DATA_W-1:0] apb_pwdata_i;
wire apb_pready_o;
wire apb_pslverr_o;
wire [DATA_W-1:0] apb_prdata_o;

wire int_o;
wire rxd_i;
wire txd_o;
wire rx_ready_n_o;
wire tx_ready_n_o;

reg loopback_en;
reg ext_rxd;
reg [31:0] rdata_tmp;

integer pass_cnt = 0;
integer fail_cnt = 0;
integer k;

// Bug-hunting variables
integer seed = 2026;
integer r_idx;
reg [7:0] rand_tx_data;
reg [7:0] rand_mask;
reg [1:0] rand_wlen;
reg       rand_stop;
reg       rand_pen;
reg       rand_eps;
reg       rand_sp;
reg [7:0] lcr_cfg;
integer   rand_delay;

assign rxd_i = loopback_en ? txd_o : ext_rxd;

apb_uart_top #(
.ADDR_W (ADDR_W),
.DATA_W (DATA_W)
) u_dut (
.apb_pclk_i    (apb_pclk_i),
.apb_presetn_i (apb_presetn_i),
.apb_psel_i    (apb_psel_i),
.apb_penable_i (apb_penable_i),
.apb_pwrite_i  (apb_pwrite_i),
.apb_paddr_i   (apb_paddr_i),
.apb_pwdata_i  (apb_pwdata_i),
.apb_pready_o  (apb_pready_o),
.apb_pslverr_o (apb_pslverr_o),
.apb_prdata_o  (apb_prdata_o),
.int_o         (int_o),
.rxd_i         (rxd_i),
.txd_o         (txd_o),
.rx_ready_n_o  (rx_ready_n_o),
.tx_ready_n_o  (tx_ready_n_o)
);

initial begin
apb_pclk_i = 0;
forever #(CLK_PERIOD/2) apb_pclk_i = ~apb_pclk_i;
end

task reset_dut;
begin
apb_presetn_i = 1'b0;
apb_psel_i    = 1'b0;
apb_penable_i = 1'b0;
apb_pwrite_i  = 1'b0;
apb_paddr_i   = 6'h00;
apb_pwdata_i  = 32'h0000_0000;
loopback_en   = 1'b1;
ext_rxd       = 1'b1;
repeat (10) @(posedge apb_pclk_i);
apb_presetn_i = 1'b1;
repeat (5) @(posedge apb_pclk_i);
end
endtask

task apb_write;
input [5:0] addr;
input [31:0] data;
begin
// Setup Phase
@(posedge apb_pclk_i);
apb_psel_i    = 1'b1;
apb_penable_i = 1'b0;
apb_pwrite_i  = 1'b1;
apb_paddr_i   = addr;
apb_pwdata_i  = data;

// Access Phase
@(posedge apb_pclk_i);
apb_penable_i = 1'b1;
while (!apb_pready_o) @(posedge apb_pclk_i);

// Return to Idle
@(posedge apb_pclk_i);
apb_psel_i    = 1'b0;
apb_penable_i = 1'b0;
apb_pwrite_i  = 1'b0;
end
endtask

task apb_read;
input [5:0] addr;
output [31:0] data;
begin
// Setup Phase
@(posedge apb_pclk_i);
apb_psel_i    = 1'b1;
apb_penable_i = 1'b0;
apb_pwrite_i  = 1'b0;
apb_paddr_i   = addr;

// Access Phase
@(posedge apb_pclk_i);
apb_penable_i = 1'b1;
while (!apb_pready_o) @(posedge apb_pclk_i);
#1;
data = apb_prdata_o;

// Return to Idle
@(posedge apb_pclk_i);
apb_psel_i    = 1'b0;
apb_penable_i = 1'b0;
end
endtask

task check_val;
input [319:0] tc_name;
input [31:0] got;
input [31:0] exp;
begin
if (got === exp) begin
$display("[PASS] %0s | Got=0x%h", tc_name, got);
pass_cnt = pass_cnt + 1;
end else begin
$display("[FAIL] %0s | Exp=0x%h, Got=0x%h", tc_name, exp, got);
fail_cnt = fail_cnt + 1;
end
end
endtask

// External UART Frame Driver (8-N-1 at divisor=32 -> 32 clks/bit)
task send_ext_frame_8n1;
input [7:0] data;
input inject_fe;
integer i;
begin
// Start bit
ext_rxd = 1'b0;
repeat (32) @(posedge apb_pclk_i);

// 8 Data bits
for (i = 0; i < 8; i = i + 1) begin
ext_rxd = data[i];
repeat (32) @(posedge apb_pclk_i);
end

// Stop bit
ext_rxd = inject_fe ? 1'b0 : 1'b1;
repeat (32) @(posedge apb_pclk_i);

ext_rxd = 1'b1;
repeat (4) @(posedge apb_pclk_i);
end
endtask

initial begin
reset_dut();

// ---------------------------------------------------------------------
// 1. APB Register Reset, Read/Write & Access Permission Verification
apb_read(ADDR_LCR, rdata_tmp);
check_val("TC_APB_01: Reset LCR = 0x03", rdata_tmp, 32'h0000_0003);

apb_read(ADDR_LSR, rdata_tmp);
check_val("TC_APB_02: Reset LSR = 0x60", rdata_tmp, 32'h0000_0060);

apb_read(ADDR_IIR_FCR, rdata_tmp);
check_val("TC_APB_03: Reset IIR = 0xC1", rdata_tmp, 32'h0000_00C1);

// Write WO registers (DLR_LSB, DLR_MSB) & verify reading them returns 0
apb_write(ADDR_DLR_LSB, 32'h0000_0020); // divisor = 32
apb_write(ADDR_DLR_MSB, 32'h0000_0000);
apb_read(ADDR_DLR_LSB, rdata_tmp);
check_val("TC_APB_04a: WO DLR_LSB Reads 0", rdata_tmp, 32'h0000_0000);

apb_read(ADDR_RSVD, rdata_tmp);
check_val("TC_APB_04b: Reserved Reads 0", rdata_tmp, 32'h0000_0000);

// ---------------------------------------------------------------------
// 2. Single-Byte & 16-Byte Burst Loopback over APB
loopback_en = 1'b1;
apb_write(ADDR_LCR, 32'h0000_001B); // 8-bit, 1 stop, Even Parity (0x1B)
apb_write(ADDR_RBR_THR, 32'h0000_005A);

// Poll LSR[0] (Data Ready) via APB
rdata_tmp = 32'h0;
while (rdata_tmp[0] == 1'b0) begin
apb_read(ADDR_LSR, rdata_tmp);
end
apb_read(ADDR_RBR_THR, rdata_tmp);
check_val("TC_APB_05: APB Loopback 0x5A", rdata_tmp, 32'h0000_005A);

// 16-Byte Burst Streaming through XMIT & RCVR FIFOs
apb_write(ADDR_LCR, 32'h0000_0003); // 8-N-1
for (k = 0; k < 16; k = k + 1) begin
while (tx_ready_n_o == 1'b1) @(posedge apb_pclk_i);
apb_write(ADDR_RBR_THR, 32'h10 + k);
end

// Wait until all 16 bytes arrive in RCVR FIFO
wait (u_dut.rx_fifo_cnt == 5'd16);
apb_read(ADDR_RBR_THR, rdata_tmp);
check_val("TC_APB_06: 16B Burst Head 0x10", rdata_tmp, 32'h0000_0010);

// Flush remaining 15 bytes via FCR[1] (RCVR FIFO Reset)
apb_write(ADDR_IIR_FCR, 32'h0000_0006); // Flush both TX & RX FIFOs
apb_read(ADDR_LSR, rdata_tmp);
check_val("TC_APB_07: FCR Flush Clears DR", {31'd0, rdata_tmp[0]}, 32'h0000_0000);

// ---------------------------------------------------------------------
// 3. Priority Interrupt Controller Tests (THRE, RDA, Timeout, RLS)
// TC_APB_08: THRE Interrupt (IER[1] = 1) & Clear on IIR Read
apb_write(ADDR_IER, 32'h0000_0002); // Enable THRE interrupt
#1;
check_val("TC_APB_08a: THRE int_o = 1", {31'd0, int_o}, 32'h0000_0001);

apb_read(ADDR_IIR_FCR, rdata_tmp);
check_val("TC_APB_08b: IIR = 0xC2 (THRE)", rdata_tmp, 32'h0000_00C2);
#1;
check_val("TC_APB_08c: IIR Read Clears THRE", {31'd0, int_o}, 32'h0000_0000);
apb_write(ADDR_IER, 32'h0000_0000); // Disable interrupts

// TC_APB_09: RDA Trigger Level = 4 Bytes (FCR[7:6] = 2'b01 -> 0x40)
loopback_en = 1'b0;
ext_rxd = 1'b1;
apb_write(ADDR_IIR_FCR, 32'h0000_0046); // Trigger=4, flush FIFOs
apb_write(ADDR_IER, 32'h0000_0001);     // Enable RDA / Timeout interrupt

// Send 3 bytes -> below threshold (4), int_o must remain 0
send_ext_frame_8n1(8'hA1, 0);
send_ext_frame_8n1(8'hA2, 0);
send_ext_frame_8n1(8'hA3, 0);
check_val("TC_APB_09a: 3B < Trig(4) No Int", {31'd0, int_o}, 32'h0000_0000);

// Send 4th byte -> reaches threshold (4), int_o asserts with IIR = 0xC4
send_ext_frame_8n1(8'hA4, 0);
check_val("TC_APB_09b: 4B == Trig(4) Int=1", {31'd0, int_o}, 32'h0000_0001);
apb_read(ADDR_IIR_FCR, rdata_tmp);
check_val("TC_APB_09c: IIR = 0xC4 (RDA)", rdata_tmp, 32'h0000_00C4);

// TC_APB_10: Character Timeout Interrupt (IIR = 0xCC)
// Drain 2 bytes -> 2 bytes remain (< trigger 4), wait 4 char times (~1280 clks)
apb_read(ADDR_RBR_THR, rdata_tmp); // pops 0xA1
apb_read(ADDR_RBR_THR, rdata_tmp); // pops 0xA2
check_val("TC_APB_10a: Below Trig Int=0", {31'd0, int_o}, 32'h0000_0000);

repeat (1400) @(posedge apb_pclk_i); // Exceed 40 * divisor (1280 clks)
check_val("TC_APB_10b: Char Timeout Int=1", {31'd0, int_o}, 32'h0000_0001);
apb_read(ADDR_IIR_FCR, rdata_tmp);
check_val("TC_APB_10c: IIR = 0xCC (Timeout)", rdata_tmp, 32'h0000_00CC);

// Reading RBR clears Timeout interrupt
apb_read(ADDR_RBR_THR, rdata_tmp); // pops 0xA3
#1;
check_val("TC_APB_10d: RBR Rd Clears Tout", {31'd0, int_o}, 32'h0000_0000);
apb_read(ADDR_RBR_THR, rdata_tmp); // pops 0xA4

// TC_APB_11: Highest Priority Receiver Line Status Interrupt (IIR = 0xC6)
apb_write(ADDR_IER, 32'h0000_0007); // Enable RLS + THRE + RDA
send_ext_frame_8n1(8'hEE, 1);       // Inject Framing Error (FE=1)
apb_read(ADDR_IIR_FCR, rdata_tmp);
check_val("TC_APB_11a: RLS Preempts IIR=0xC6", rdata_tmp, 32'h0000_00C6);

// Read RBR then LSR to clear Framing Error -> IIR drops to THRE (0xC2)
apb_read(ADDR_RBR_THR, rdata_tmp);
apb_read(ADDR_LSR, rdata_tmp);
apb_read(ADDR_IIR_FCR, rdata_tmp);
check_val("TC_APB_11b: LSR Clr -> THRE 0xC2", rdata_tmp, 32'h0000_00C2);
apb_write(ADDR_IER, 32'h0000_0000);

// ---------------------------------------------------------------------
// 4. 16-Byte FIFO Overrun Error Verification via APB LSR
apb_write(ADDR_IIR_FCR, 32'h0000_0006); // Flush FIFOs
for (k = 0; k < 16; k = k + 1) begin
send_ext_frame_8n1(8'h30 + k[7:0], 0);
end
send_ext_frame_8n1(8'hFF, 0); // 17th byte overflows RCVR FIFO
apb_read(ADDR_LSR, rdata_tmp);
check_val("TC_APB_12: 16B Overrun LSR[1]=1", {31'd0, rdata_tmp[1]}, 32'h0000_0001);

// =========================================================================
// 5. Advanced Bug-Hunting Tests (Glitch, Clock Drift, Constrained-Random)
// -------------------------------------------------------------------------
// TC_BUG_01: False Start Bit Glitch Rejection
loopback_en = 1'b0;
ext_rxd     = 1'b1;
apb_write(ADDR_DLR_LSB, 32'h0000_0020); // divisor = 32 (1 baud_tick = 2 clks, 1 bit = 32 clks)
apb_write(ADDR_DLR_MSB, 32'h0000_0000);
apb_write(ADDR_LCR,     32'h0000_0003); // 8-N-1
apb_write(ADDR_IIR_FCR, 32'h0000_0006); // Flush TX & RX FIFOs

// Inject short negative glitches (< 16 clks = half bit time)
repeat (3) begin
ext_rxd = 1'b0;
repeat (10) @(posedge apb_pclk_i); // 5 baud_ticks (< 8 ticks mid-bit sample)
ext_rxd = 1'b1;
repeat (40) @(posedge apb_pclk_i);
end

apb_read(ADDR_LSR, rdata_tmp);
check_val("TC_BUG_01: Glitch Filtered (DR=0)", {31'd0, rdata_tmp[0]}, 32'h0000_0000);

// -------------------------------------------------------------------------
// TC_BUG_02: Baud Rate Drift (+3.1% & -3.1% Mismatch) Back-to-Back Burst
// Send 8 back-to-back bytes with 33 clks/bit (+3.125% slower) & 31 clks/bit (-3.125% faster)
for (r_idx = 0; r_idx < 8; r_idx = r_idx + 1) begin : DRIFT_TX
integer b_i;
integer bit_clks;
reg [7:0] tx_b;
bit_clks = (r_idx < 4) ? 33 : 31;
tx_b     = 8'hB0 + r_idx[7:0];

// Start bit (no idle gap between frames!)
ext_rxd = 1'b0;
repeat (bit_clks) @(posedge apb_pclk_i);

// 8 Data bits
for (b_i = 0; b_i < 8; b_i = b_i + 1) begin
ext_rxd = tx_b[b_i];
repeat (bit_clks) @(posedge apb_pclk_i);
end

// 1 Stop bit
ext_rxd = 1'b1;
repeat (bit_clks) @(posedge apb_pclk_i);
end

// Verify all 8 drifted frames arrived cleanly without Framing Error
for (r_idx = 0; r_idx < 8; r_idx = r_idx + 1) begin
apb_read(ADDR_LSR, rdata_tmp);
if (rdata_tmp[3] !== 1'b0) begin
$display("[FAIL] TC_BUG_02: Drift Framing Error at byte %0d | LSR=0x%h", r_idx, rdata_tmp);
fail_cnt = fail_cnt + 1;
end
apb_read(ADDR_RBR_THR, rdata_tmp);
if (rdata_tmp[7:0] !== (8'hB0 + r_idx[7:0])) begin
$display("[FAIL] TC_BUG_02: Drift Data Mismatch at byte %0d | Exp=0x%h Got=0x%h",
r_idx, (8'hB0 + r_idx[7:0]), rdata_tmp[7:0]);
fail_cnt = fail_cnt + 1;
end
end
$display("[PASS] TC_BUG_02: +/-3.1%% Baud Drift 8B Burst Completed");
pass_cnt = pass_cnt + 1;

// -------------------------------------------------------------------------
// TC_BUG_03: 50-Frame Constrained-Random Multi-Format Loopback
loopback_en = 1'b1;
apb_write(ADDR_IIR_FCR, 32'h0000_0006); // Flush FIFOs

for (r_idx = 0; r_idx < 50; r_idx = r_idx + 1) begin
// Randomize frame parameters
rand_wlen    = {$random(seed)} % 4;   // 0:5-bit, 1:6-bit, 2:7-bit, 3:8-bit
rand_stop    = {$random(seed)} % 2;   // 0:1 stop, 1:2 stop (1.5 for 5-bit)
rand_pen     = {$random(seed)} % 2;   // Parity enable
rand_eps     = {$random(seed)} % 2;   // Even/Odd parity
rand_sp      = {$random(seed)} % 2;   // Stick parity
rand_tx_data = {$random(seed)} % 256;

lcr_cfg = {2'b00, rand_sp, rand_eps, rand_pen, rand_stop, rand_wlen};

// Bit-mask according to character word length
case (rand_wlen)
2'b00: rand_mask = 8'h1F;
2'b01: rand_mask = 8'h3F;
2'b10: rand_mask = 8'h7F;
2'b11: rand_mask = 8'hFF;
endcase

// Random APB bus stall before configuration
rand_delay = {$random(seed)} % 12;
repeat (rand_delay) @(posedge apb_pclk_i);

apb_write(ADDR_LCR, {24'd0, lcr_cfg});
apb_write(ADDR_RBR_THR, {24'd0, rand_tx_data});

// Poll LSR[0] (Data Ready) with random polling intervals
rdata_tmp = 32'h0;
while (rdata_tmp[0] == 1'b0) begin
rand_delay = ({$random(seed)} % 8) + 1;
repeat (rand_delay) @(posedge apb_pclk_i);
apb_read(ADDR_LSR, rdata_tmp);
end

// Check no unexpected Parity/Framing/Break errors occurred in loopback
if (rdata_tmp[4:1] !== 4'b0000) begin
$display("[FAIL] TC_BUG_03 Iter %0d: Unexpected LSR Error = 0x%h (LCR=0x%h)",
r_idx, rdata_tmp[7:0], lcr_cfg);
fail_cnt = fail_cnt + 1;
end

apb_read(ADDR_RBR_THR, rdata_tmp);
if ((rdata_tmp[7:0] & rand_mask) !== (rand_tx_data & rand_mask)) begin
$display("[FAIL] TC_BUG_03 Iter %0d: Data Mismatch | LCR=0x%h Exp=0x%h Got=0x%h",
r_idx, lcr_cfg, (rand_tx_data & rand_mask), (rdata_tmp[7:0] & rand_mask));
fail_cnt = fail_cnt + 1;
end
end
$display("[PASS] TC_BUG_03: 50 Constrained-Random Frames Verified");
pass_cnt = pass_cnt + 1;

repeat (10) @(posedge apb_pclk_i);
$display("============================================");
$display("APB_UART_TOP TEST SUMMARY: PASS = %0d | FAIL = %0d", pass_cnt, fail_cnt);
$finish;
end
endmodule
