`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/07/2026 07:39:52 PM
// Design Name: 
// Module Name: sync_fifo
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


module sync_fifo
#(parameter DATA_W = 8,
parameter DEPTH  = 16,
parameter ADDR_W = 4)
(
input wire clk_i,
input wire rst_n_i,
input wire clear_i, // Synchronous FIFO flush/reset

input wire wr_en_i,
input wire [DATA_W-1:0] wr_data_i,

input wire rd_en_i,
output wire [DATA_W-1:0] rd_data_o,

output wire full_o,
output wire empty_o,
output reg [ADDR_W:0] count_o
);

reg [DATA_W-1:0] mem [0:DEPTH-1];
reg [ADDR_W-1:0] wr_ptr;
reg [ADDR_W-1:0] rd_ptr;

wire do_write = wr_en_i && (!full_o || rd_en_i);
wire do_read  = rd_en_i && !empty_o;

assign full_o    = (count_o == DEPTH);
assign empty_o   = (count_o == 0);
assign rd_data_o = mem[rd_ptr];

integer i;
always @(posedge clk_i or negedge rst_n_i) begin
if (!rst_n_i) begin
wr_ptr  <= {ADDR_W{1'b0}};
rd_ptr  <= {ADDR_W{1'b0}};
count_o <= {(ADDR_W+1){1'b0}};
for (i = 0; i < DEPTH; i = i + 1)
mem[i] <= {DATA_W{1'b0}};
end else if (clear_i) begin
wr_ptr  <= {ADDR_W{1'b0}};
rd_ptr  <= {ADDR_W{1'b0}};
count_o <= {(ADDR_W+1){1'b0}};
end else begin
if (do_write) begin
mem[wr_ptr] <= wr_data_i;
wr_ptr <= wr_ptr + 1'b1;
end
if (do_read) begin
rd_ptr <= rd_ptr + 1'b1;
end
case ({do_write, do_read})
2'b10:   count_o <= count_o + 1'b1;
2'b01:   count_o <= count_o - 1'b1;
default: count_o <= count_o;
endcase
end
end

endmodule
