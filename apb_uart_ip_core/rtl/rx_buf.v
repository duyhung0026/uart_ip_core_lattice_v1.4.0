`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:
// Design Name: 
// Module Name: rx_buf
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


module rx_buf(
input wire clk_i,
input wire rst_n_i,
input wire fifo_clr_i, // Flush RCVR FIFO (from FCR)

input wire rx_valid_i,
input wire [7:0] rx_data_i,
input wire rx_parity_err_i,
input wire rx_framing_err_i,
input wire rx_break_i,

input wire rbr_rd_i,
input wire lsr_rd_i,

output wire [7:0] rbr_data_o,
output wire data_rdy_o,
output reg overrun_err_o,
output wire parity_err_o,
output wire framing_err_o,
output wire break_cond_o,
output wire rx_ready_n_o,
output wire [4:0] rx_fifo_cnt_o
);

wire fifo_full;
wire fifo_empty;
wire [10:0] fifo_din  = {rx_break_i, rx_framing_err_i, rx_parity_err_i, rx_data_i};
wire [10:0] fifo_dout;

// Latch last read byte when FIFO becomes empty (per Section 2.4.1 spec)
reg [7:0] last_rbr_data;
reg lsr_err_masked; // Masks head character errors after LSR read until next pop/push

sync_fifo #(.DATA_W (11),.DEPTH  (16),.ADDR_W (4)) 
u_rcvr_fifo (
.clk_i     (clk_i),
.rst_n_i   (rst_n_i),
.clear_i   (fifo_clr_i),
.wr_en_i   (rx_valid_i),
.wr_data_i (fifo_din),
.rd_en_i   (rbr_rd_i),
.rd_data_o (fifo_dout),
.full_o    (fifo_full),
.empty_o   (fifo_empty),
.count_o   (rx_fifo_cnt_o)
);

// Retain last valid byte when FIFO is empty
always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
last_rbr_data <= 8'h00;
end else if (fifo_clr_i) begin
last_rbr_data <= 8'h00;
end else if (rbr_rd_i && !fifo_empty) begin
last_rbr_data <= fifo_dout[7:0];
end
end

// Overrun error flag (asserts when FIFO is full and new char arrives without simultaneous pop)
always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
overrun_err_o <= 1'b0;
end else if (fifo_clr_i) begin
overrun_err_o <= 1'b0;
end else begin
if (rx_valid_i && fifo_full && !rbr_rd_i)
overrun_err_o <= 1'b1;
else if (lsr_rd_i)
overrun_err_o <= 1'b0;
end
end

// Mask head character error flags upon LSR read; re-enable on new FIFO pop or push into empty FIFO
always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
lsr_err_masked <= 1'b0;
end else if (fifo_clr_i || rbr_rd_i || (rx_valid_i && fifo_empty)) begin
lsr_err_masked <= 1'b0;
end else if (lsr_rd_i) begin
lsr_err_masked <= 1'b1;
end
end

assign rbr_data_o    = fifo_empty ? last_rbr_data : fifo_dout[7:0];
assign data_rdy_o    = !fifo_empty;
assign rx_ready_n_o  = fifo_empty;

// Error flags reflect the character currently at the output head of RCVR FIFO
assign parity_err_o  = (!fifo_empty && !lsr_err_masked) ? fifo_dout[8]  : 1'b0;
assign framing_err_o = (!fifo_empty && !lsr_err_masked) ? fifo_dout[9]  : 1'b0;
assign break_cond_o  = (!fifo_empty && !lsr_err_masked) ? fifo_dout[10] : 1'b0;

endmodule
