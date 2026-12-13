`timescale 1ns / 1ps

module rx_buf_tb;
    reg         clk_i;
    reg         rst_n_i;

    reg         rx_valid_i;
    reg  [7:0]  rx_data_i;
    reg         rx_parity_err_i;
    reg         rx_framing_err_i;
    reg         rx_break_i;

    reg         rbr_rd_i;
    reg         lsr_rd_i;

    wire [7:0]  rbr_data_o;
    wire        data_rdy_o;
    wire        overrun_err_o;
    wire        parity_err_o;
    wire        framing_err_o;
    wire        break_cond_o;
    wire        rx_ready_n_o;

    integer err_cnt;

    //==================================================
    // 2. DUT INSTANTIATION
    //==================================================
    rx_buf dut (
        .clk_i           (clk_i),
        .rst_n_i         (rst_n_i),

        .rx_valid_i      (rx_valid_i),
        .rx_data_i       (rx_data_i),
        .rx_parity_err_i (rx_parity_err_i),
        .rx_framing_err_i(rx_framing_err_i),
        .rx_break_i      (rx_break_i),

        .rbr_rd_i        (rbr_rd_i),
        .lsr_rd_i        (lsr_rd_i),

        .rbr_data_o      (rbr_data_o),
        .data_rdy_o      (data_rdy_o),
        .overrun_err_o   (overrun_err_o),
        .parity_err_o    (parity_err_o),
        .framing_err_o   (framing_err_o),
        .break_cond_o    (break_cond_o),
        .rx_ready_n_o    (rx_ready_n_o)
    );

    //==================================================
    // 3. CLOCK GENERATION
    //==================================================
    initial clk_i = 1'b0;
    always #5 clk_i = ~clk_i;

    //==================================================
    // 4. TASK: SEND RX DATA
    // Drive inputs at negedge.
    // DUT samples inputs at posedge.
    //==================================================
    task send_rx;
        input [7:0] data;
        input       parity_error;
        input       framing_error;
        input       break_error;

        begin
            @(negedge clk_i);
            rx_valid_i       = 1'b1;
            rx_data_i        = data;
            rx_parity_err_i  = parity_error;
            rx_framing_err_i = framing_error;
            rx_break_i       = break_error;

            @(posedge clk_i);
            #1;

            @(negedge clk_i);
            rx_valid_i       = 1'b0;
            rx_data_i        = 8'h00;
            rx_parity_err_i  = 1'b0;
            rx_framing_err_i = 1'b0;
            rx_break_i       = 1'b0;
        end
    endtask

    //==================================================
    // 5. TASK: READ RBR
    //==================================================
    task read_rbr;
        begin
            @(negedge clk_i);
            rbr_rd_i = 1'b1;

            @(posedge clk_i);
            #1;

            @(negedge clk_i);
            rbr_rd_i = 1'b0;
        end
    endtask

    //==================================================
    // 6. TASK: READ LSR
    //==================================================
    task read_lsr;
        begin
            @(negedge clk_i);
            lsr_rd_i = 1'b1;

            @(posedge clk_i);
            #1;

            @(negedge clk_i);
            lsr_rd_i = 1'b0;
        end
    endtask

    //==================================================
    // 7. MAIN TEST
    //==================================================
    initial begin

        err_cnt = 0;

        // Initialize inputs
        rst_n_i          = 1'b0;

        rx_valid_i       = 1'b0;
        rx_data_i        = 8'h00;
        rx_parity_err_i  = 1'b0;
        rx_framing_err_i = 1'b0;
        rx_break_i       = 1'b0;

        rbr_rd_i         = 1'b0;
        lsr_rd_i         = 1'b0;

        // Reset
        #20;
        rst_n_i = 1'b1;

        @(posedge clk_i);
        #1;

        $display("==================================================");
        $display("          RX BUFFER TESTBENCH");
        $display("==================================================");

        //==================================================
        // TEST 0: RESET
        //==================================================
        $display("\nTEST 0: RESET");

        if (rbr_data_o      === 8'h00 &&
            data_rdy_o      === 1'b0  &&
            overrun_err_o   === 1'b0  &&
            parity_err_o    === 1'b0  &&
            framing_err_o   === 1'b0  &&
            break_cond_o    === 1'b0  &&
            rx_ready_n_o    === 1'b1) begin

            $display("[PASS] Test 0: Reset values are correct.");

        end else begin

            $display("[FAIL] Test 0: Reset values are incorrect.");
            err_cnt = err_cnt + 1;

        end

        //==================================================
        // TEST 1: NORMAL RX DATA
        //==================================================
        $display("\nTEST 1: NORMAL RX DATA");

        send_rx(8'h55, 1'b0, 1'b0, 1'b0);

        if (rbr_data_o === 8'h55 &&
            data_rdy_o === 1'b1  &&
            rx_ready_n_o === 1'b0) begin

            $display("[PASS] Test 1: RX data 0x55 received correctly.");

        end else begin

            $display("[FAIL] Test 1: Normal RX data failed.");
            $display("       rbr_data = 0x%h", rbr_data_o);
            $display("       data_rdy = %b", data_rdy_o);
            $display("       rx_ready_n = %b", rx_ready_n_o);

            err_cnt = err_cnt + 1;

        end

        // Clear RBR
        read_rbr();

        if (data_rdy_o === 1'b0 &&
            rx_ready_n_o === 1'b1) begin

            $display("[PASS] Test 1.1: RBR read clears data_ready.");

        end else begin

            $display("[FAIL] Test 1.1: RBR read failed.");
            err_cnt = err_cnt + 1;

        end

        //==================================================
        // TEST 2: SIMULTANEOUS READ AND WRITE
        //==================================================
        $display("\nTEST 2: SIMULTANEOUS READ AND WRITE");

        // Fill buffer with first byte
        send_rx(8'h11, 1'b0, 1'b0, 1'b0);

        // Read old data and receive new data simultaneously
        @(negedge clk_i);
        rbr_rd_i   = 1'b1;
        rx_valid_i = 1'b1;
        rx_data_i  = 8'h22;

        @(posedge clk_i);
        #1;

        if (rbr_data_o === 8'h22 &&
            data_rdy_o === 1'b1  &&
            overrun_err_o === 1'b0) begin

            $display("[PASS] Test 2: Simultaneous read/write successful.");
            $display("       New data = 0x%h", rbr_data_o);

        end else begin

            $display("[FAIL] Test 2: Simultaneous read/write failed.");
            $display("       rbr_data = 0x%h", rbr_data_o);
            $display("       data_rdy = %b", data_rdy_o);
            $display("       overrun  = %b", overrun_err_o);

            err_cnt = err_cnt + 1;

        end

        @(negedge clk_i);
        rbr_rd_i   = 1'b0;
        rx_valid_i = 1'b0;
        rx_data_i  = 8'h00;

        // Clear RBR
        read_rbr();

        //==================================================
        // TEST 3: OVERRUN ERROR
        //==================================================
        $display("\nTEST 3: OVERRUN ERROR");

        // First byte fills the buffer
        send_rx(8'h33, 1'b0, 1'b0, 1'b0);

        // Second byte arrives while buffer is full
        send_rx(8'h44, 1'b0, 1'b0, 1'b0);

        if (overrun_err_o === 1'b1 &&
            rbr_data_o === 8'h33 &&
            data_rdy_o === 1'b1) begin

            $display("[PASS] Test 3: Overrun detected.");
            $display("       Old data retained = 0x%h", rbr_data_o);
            $display("       New data 0x44 rejected.");

        end else begin

            $display("[FAIL] Test 3: Overrun detection failed.");
            $display("       rbr_data = 0x%h", rbr_data_o);
            $display("       data_rdy = %b", data_rdy_o);
            $display("       overrun  = %b", overrun_err_o);

            err_cnt = err_cnt + 1;

        end

        // LSR read clears overrun flag
        read_lsr();

        if (overrun_err_o === 1'b0) begin

            $display("[PASS] Test 3.1: Overrun flag cleared by LSR read.");

        end else begin

            $display("[FAIL] Test 3.1: Overrun flag not cleared.");
            err_cnt = err_cnt + 1;

        end

        read_rbr();

        //==================================================
        // TEST 4: PARITY ERROR
        //==================================================
        $display("\nTEST 4: PARITY ERROR");

        send_rx(8'h55, 1'b1, 1'b0, 1'b0);

        if (parity_err_o === 1'b1 &&
            rbr_data_o === 8'h55 &&
            data_rdy_o === 1'b1) begin

            $display("[PASS] Test 4: Parity error detected.");

        end else begin

            $display("[FAIL] Test 4: Parity error expected but not detected.");
            $display("       data_rdy  = %b", data_rdy_o);
            $display("       parity_err = %b", parity_err_o);
            $display("       rbr_data  = 0x%h", rbr_data_o);

            err_cnt = err_cnt + 1;

        end

        // Clear parity flag and RBR
        read_lsr();
        read_rbr();

        if (parity_err_o === 1'b0) begin

            $display("[PASS] Test 4.1: Parity error cleared.");

        end else begin

            $display("[FAIL] Test 4.1: Parity error not cleared.");
            err_cnt = err_cnt + 1;

        end

        //==================================================
        // TEST 5: FRAMING ERROR
        //==================================================
        $display("\nTEST 5: FRAMING ERROR");

        send_rx(8'hAA, 1'b0, 1'b1, 1'b0);

        if (framing_err_o === 1'b1 &&
            rbr_data_o === 8'hAA &&
            data_rdy_o === 1'b1) begin

            $display("[PASS] Test 5: Framing error detected.");

        end else begin

            $display("[FAIL] Test 5: Framing error expected but not detected.");
            $display("       data_rdy   = %b", data_rdy_o);
            $display("       framing_err = %b", framing_err_o);
            $display("       rbr_data   = 0x%h", rbr_data_o);

            err_cnt = err_cnt + 1;

        end

        // Clear framing flag and RBR
        read_lsr();
        read_rbr();

        if (framing_err_o === 1'b0) begin

            $display("[PASS] Test 5.1: Framing error cleared.");

        end else begin

            $display("[FAIL] Test 5.1: Framing error not cleared.");
            err_cnt = err_cnt + 1;

        end

        //==================================================
        // TEST 6: BREAK CONDITION
        //==================================================
        $display("\nTEST 6: BREAK CONDITION");

        send_rx(8'h00, 1'b0, 1'b0, 1'b1);

        if (break_cond_o === 1'b1 &&
            data_rdy_o === 1'b1) begin

            $display("[PASS] Test 6: Break condition detected.");

        end else begin

            $display("[FAIL] Test 6: Break condition expected but not detected.");
            $display("       data_rdy  = %b", data_rdy_o);
            $display("       break_cond = %b", break_cond_o);

            err_cnt = err_cnt + 1;

        end

        // Clear break flag and RBR
        read_lsr();
        read_rbr();

        if (break_cond_o === 1'b0) begin

            $display("[PASS] Test 6.1: Break condition cleared.");

        end else begin

            $display("[FAIL] Test 6.1: Break condition not cleared.");
            err_cnt = err_cnt + 1;

        end

        //==================================================
        // FINAL RESULT
        //==================================================
        $display("\n==================================================");

        if (err_cnt == 0) begin

            $display("       ALL TESTS PASSED!");
            $display("       Error count = %0d", err_cnt);

        end else begin

            $display("       SOME TESTS FAILED!");
            $display("       Error count = %0d", err_cnt);

        end

        $display("==================================================");
        #20;
        $finish;
    end
endmodule