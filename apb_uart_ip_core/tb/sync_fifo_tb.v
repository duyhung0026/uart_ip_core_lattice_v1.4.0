`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/07/2026 08:06:46 PM
// Design Name: 
// Module Name: sync_fifo_tb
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


module sync_fifo_tb;
reg        clk = 0, rst_n = 0;
reg        wr_en = 0, rd_en = 0;
reg  [7:0] wr_data = 0;
wire       full, empty;
wire [7:0] rd_data;
integer    errors = 0;
integer    i;

sync_fifo #(.WIDTH(8), .DEPTH(16), .ADDR_W(4)) dut (
.clk_i(clk), .rst_n_i(rst_n),
.wr_en_i(wr_en), .wr_data_i(wr_data), .full_o(full),
.rd_en_i(rd_en), .rd_data_o(rd_data), .empty_o(empty)
);

always #5 clk = ~clk;

task check(input cond, input [255:0] msg);
begin
if (!cond) begin
errors = errors + 1;
$display("FAIL: %0s (t=%0t)", msg, $time);
    end
end
endtask

task push(input [7:0] d);
begin
@(negedge clk); wr_en = 1; wr_data = d;
@(negedge clk); wr_en = 0;
end
endtask

task pop_check(input [7:0] expect);
begin
@(negedge clk);
check(rd_data === expect, "pop data right order");
rd_en = 1;
@(negedge clk); rd_en = 0;
end
endtask

initial begin
repeat (3) @(negedge clk);
rst_n = 1;
@(negedge clk);
check(empty === 1 && full === 0, "after reset: empty=1 full=0");
for (i = 0; i < 16; i = i + 1) push(i + 8'h10);
check(full === 1 && empty === 0, "write 16 byte: full=1");
push(8'hFF);
check(full === 1, "write while FULL: still FULL");
for (i = 0; i < 16; i = i + 1) pop_check(i + 8'h10);
check(empty === 1 && full === 0, "doc het: empty=1");

@(negedge clk); rd_en = 1;
@(negedge clk); rd_en = 0;
check(empty === 1, "read while EMPTY: still EMPTY");

push(8'hA1);
@(negedge clk);
wr_en = 1; wr_data = 8'hB2; rd_en = 1;  
@(negedge clk);
wr_en = 0; rd_en = 0;
check(empty === 0, "write read: count not CHANGED");
check(rd_data === 8'hB2, "write read: first data B2");
pop_check(8'hB2);
check(empty === 1, "read final B2: empty");

for (i = 0; i < 40; i = i + 1) begin
push(i[7:0]);
pop_check(i[7:0]);
end
check(empty === 1, "pointer went back: empty");

if (errors == 0) $display("PASS: sync_fifo, all tests PASSED");
else $display("FAIL: %0d errors", errors);
$finish;
end
endmodule
