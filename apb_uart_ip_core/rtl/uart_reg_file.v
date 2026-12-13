`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:
// Design Name: 
// Module Name: uart_reg_file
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

module uart_reg_file
#(parameter ADDR_W = 6,
parameter DATA_W = 32)
(
input wire clk_i,
input wire rst_n_i,

// Register bus from apb_slave
input wire reg_wr_i,
input wire reg_rd_i,
input wire [ADDR_W-1:0] reg_addr_i,
input wire [DATA_W-1:0] reg_wdata_i,
output reg [DATA_W-1:0] reg_rdata_o,

// Self-clearing FIFO flush strobes (from FCR)
output wire tx_fifo_clr_o,
output wire rx_fifo_clr_o,

// Divisor Latch outputs to baud_gen
output reg [7:0] dlr_lsb_o,
output reg [7:0] dlr_msb_o,

// Line Control outputs to uart_tx & rx_top
output wire [1:0] char_len_sel_o,
output wire stop_bit_ctrl_o,
output wire parity_en_o,
output wire even_parity_sel_o,
output wire stick_parity_en_o,
output wire break_ctrl_en_o,

// Transmitter Holding Register interface to uart_tx (XMIT FIFO)
output wire thr_wr_o,
output wire [7:0] thr_data_o,
input wire thr_empty_i,
input wire xmitr_empty_i,

// Receiver Buffer & Status interface from rx_top (RCVR FIFO)
output wire rbr_rd_o,
output wire lsr_rd_o,
input wire [7:0] rbr_data_i,
input wire data_rdy_i,
input wire overrun_err_i,
input wire parity_err_i,
input wire framing_err_i,
input wire break_cond_i,
input wire [4:0] rx_fifo_cnt_i,

// Common Interrupt Request output
output wire int_o
);

// Register Address Offsets (Word-aligned 6-bit address)
localparam [ADDR_W-1:0] ADDR_RBR_THR = 6'h00; // 0x00: RBR (RO) / THR (WO)
localparam [ADDR_W-1:0] ADDR_IER     = 6'h04; // 0x04: Interrupt Enable Register (RW)
localparam [ADDR_W-1:0] ADDR_IIR_FCR = 6'h08; // 0x08: IIR (RO) / FCR (WO)
localparam [ADDR_W-1:0] ADDR_LCR     = 6'h0C; // 0x0C: Line Control Register (RW)
localparam [ADDR_W-1:0] ADDR_LSR     = 6'h14; // 0x14: Line Status Register (RO)
localparam [ADDR_W-1:0] ADDR_DLR_LSB = 6'h20; // 0x20: Divisor Latch LSB (WO)
localparam [ADDR_W-1:0] ADDR_DLR_MSB = 6'h24; // 0x24: Divisor Latch MSB (WO)

// Internal Configuration Registers
reg [2:0] ier_reg;      // [2]: rls_int_en, [1]: thre_int_en, [0]: rda_int_en
reg [6:0] lcr_reg;      // [6]: break, [5]: stick, [4]: even, [3]: par_en, [2]: stop, [1:0]: len
reg [1:0] fcr_trig_lvl; // FCR[7:6]: RCVR FIFO trigger level

// Read/Write strobes
assign thr_wr_o      = reg_wr_i && (reg_addr_i == ADDR_RBR_THR);
assign thr_data_o    = reg_wdata_i[7:0];
assign rbr_rd_o      = reg_rd_i && (reg_addr_i == ADDR_RBR_THR);
assign lsr_rd_o      = reg_rd_i && (reg_addr_i == ADDR_LSR);
wire iir_rd          = reg_rd_i && (reg_addr_i == ADDR_IIR_FCR);
wire fcr_wr          = reg_wr_i && (reg_addr_i == ADDR_IIR_FCR);

// Self-clearing FIFO reset strobes from FCR[2] (XMIT) & FCR[1] (RCVR)
assign tx_fifo_clr_o = fcr_wr && reg_wdata_i[2];
assign rx_fifo_clr_o = fcr_wr && reg_wdata_i[1];

// LCR field mappings
assign char_len_sel_o    = lcr_reg[1:0];
assign stop_bit_ctrl_o   = lcr_reg[2];
assign parity_en_o       = lcr_reg[3];
assign even_parity_sel_o = lcr_reg[4];
assign stick_parity_en_o = lcr_reg[5];
assign break_ctrl_en_o   = lcr_reg[6];

// Line Status Register (LSR) assembly
wire [7:0] lsr_val = {1'b0, xmitr_empty_i, thr_empty_i, break_cond_i, framing_err_i, parity_err_i, overrun_err_i, data_rdy_i};

// =========================================================================
// Register Write Logic (IER, FCR, LCR, DLR_LSB, DLR_MSB)
always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
ier_reg      <= 3'b000;
fcr_trig_lvl <= 2'b00;      // Default trigger level = 1 byte
lcr_reg      <= 7'b0000011; // Default: 8-bit data, 1 stop bit, no parity
dlr_lsb_o    <= 8'h20;      // Default divisor = 32
dlr_msb_o    <= 8'h00;
end else if (reg_wr_i) begin
case (reg_addr_i)
ADDR_IER:     ier_reg      <= reg_wdata_i[2:0];
ADDR_IIR_FCR: fcr_trig_lvl <= reg_wdata_i[7:6];
ADDR_LCR:     lcr_reg      <= reg_wdata_i[6:0];
ADDR_DLR_LSB: dlr_lsb_o    <= reg_wdata_i[7:0];
ADDR_DLR_MSB: dlr_msb_o    <= reg_wdata_i[7:0];
default: ;
endcase
end
end

// =========================================================================
// RCVR FIFO Trigger Level Decoder
reg [4:0] trig_threshold;
always @(*) begin
case (fcr_trig_lvl)
2'b00: trig_threshold = 5'd1;
2'b01: trig_threshold = 5'd4;
2'b10: trig_threshold = 5'd8;
2'b11: trig_threshold = 5'd14;
endcase
end

wire rda_trig_met = (rx_fifo_cnt_i >= trig_threshold);

// =========================================================================
// Character Timeout Counter (4 character times idle with non-empty RCVR FIFO)
reg [4:0] prev_rx_cnt;
always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i)
prev_rx_cnt <= 5'd0;
else
prev_rx_cnt <= rx_fifo_cnt_i;
end

wire rx_fifo_activity = (rx_fifo_cnt_i != prev_rx_cnt) || rbr_rd_o || rx_fifo_clr_o;

// 4 character times ~ 4 * 10 bits * divisor system clock cycles
wire [15:0] divisor_val   = {dlr_msb_o, dlr_lsb_o};
wire [21:0] timeout_limit = {divisor_val, 5'b00000} + {divisor_val, 3'b000};
reg [21:0] timeout_cnt;
reg timeout_pending;

always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
timeout_cnt     <= 22'd0;
timeout_pending <= 1'b0;
end else if ((rx_fifo_cnt_i == 5'd0) || rx_fifo_activity) begin
timeout_cnt     <= 22'd0;
timeout_pending <= 1'b0;
end else if (!timeout_pending) begin
if (timeout_cnt >= timeout_limit)
timeout_pending <= 1'b1;
else
timeout_cnt <= timeout_cnt + 1'b1;
end
end

// =========================================================================
// Priority Interrupt Controller (FIFO Mode)
wire rls_cond = overrun_err_i || parity_err_i || framing_err_i || break_cond_i;
wire rls_int  = ier_reg[2] && rls_cond;
wire rda_int  = ier_reg[0] && rda_trig_met;
wire tout_int = ier_reg[0] && timeout_pending && !rda_trig_met;

// THRE interrupt clears on THR write OR reading IIR when THRE is active
reg thre_int_cleared;
wire thre_raw    = ier_reg[1] && thr_empty_i;
wire thre_int    = thre_raw && !thre_int_cleared;
wire iir_is_thre = (!rls_int) && (!rda_int) && (!tout_int) && thre_int;

always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
thre_int_cleared <= 1'b0;
end else if (!thr_empty_i || thr_wr_o || !ier_reg[1]) begin
thre_int_cleared <= 1'b0;
end else if (iir_rd && iir_is_thre) begin
thre_int_cleared <= 1'b1;
end
end

// Priority Encoder for IIR[3:0]
reg [3:0] iir_low;
always @(*) begin
if (rls_int)
iir_low = 4'b0110; // Priority 1 (Highest): Receiver Line Status
else if (rda_int)
iir_low = 4'b0100; // Priority 2a: Received Data Available (Trigger Reached)
else if (tout_int)
iir_low = 4'b1100; // Priority 2b: Character Timeout Indication
else if (thre_int)
iir_low = 4'b0010; // Priority 3: Transmitter Holding Register Empty
else
iir_low = 4'b0001; // No pending interrupt
end

// IIR[7:6] = 2'b11 indicates 16-word XMIT & RCVR FIFOs are enabled
wire [7:0] iir_val = {2'b11, 2'b00, iir_low};
assign int_o = !iir_low[0];

// =========================================================================
// Register Read Multiplexer
always @(*) begin
reg_rdata_o = {DATA_W{1'b0}};
case (reg_addr_i)
ADDR_RBR_THR: reg_rdata_o = {{(DATA_W-8){1'b0}}, rbr_data_i}; // RBR (RO)
ADDR_IER:     reg_rdata_o = {{(DATA_W-3){1'b0}}, ier_reg};    // IER (RW)
ADDR_IIR_FCR: reg_rdata_o = {{(DATA_W-8){1'b0}}, iir_val};    // IIR (RO)
ADDR_LCR:     reg_rdata_o = {{(DATA_W-7){1'b0}}, lcr_reg};    // LCR (RW)
ADDR_LSR:     reg_rdata_o = {{(DATA_W-8){1'b0}}, lsr_val};    // LSR (RO)
ADDR_DLR_LSB: reg_rdata_o = {DATA_W{1'b0}};                   // DLR_LSB (WO -> reads 0)
ADDR_DLR_MSB: reg_rdata_o = {DATA_W{1'b0}};                   // DLR_MSB (WO -> reads 0)
default:      reg_rdata_o = {DATA_W{1'b0}};                   // Reserved -> reads 0
endcase
end
endmodule
