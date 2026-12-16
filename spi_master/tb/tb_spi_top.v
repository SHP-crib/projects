`timescale 1ns/1ps
module tb_spi_top;
    reg clk = 0, rst_n = 0, start = 0, tx_wr = 0, rx_rd = 0, err_clr = 0,
        tx_flush = 0, rx_flush = 0, cpol = 0, cpha = 0, use_slave = 0,
        s_cpol = 0, s_cpha = 0;            // mode the slave model expects
    reg [7:0] burst_len = 0, div = 0, tx_data = 0;
    reg [15:0] timeout = 0;
    reg [7:0]  rx_xor = 0;                  // slave sends master byte ^ rx_xor
    wire tx_full, rx_empty, busy, done, sclk, mosi, cs_n, error;
    wire [4:0] err;
    wire [7:0] rx_data;
    wire slave_miso;
    wire miso = use_slave ? slave_miso : mosi;  // slave model or loopback
    integer i, m, errors = 0, sclk_count, cs_rises;

    localparam E_TIMEOUT = 5'd1, E_TXOVF = 5'd2, E_RXUNF = 5'd4,
               E_BADLEN = 5'd8, E_BUSY  = 5'd16;

    spi_top dut (.clk(clk), .rst_n(rst_n), .start(start), .burst_len(burst_len),
        .div(div), .cpol(cpol), .cpha(cpha), .timeout(timeout), .tx_wr(tx_wr), .tx_data(tx_data),
        .tx_full(tx_full), .rx_rd(rx_rd), .rx_data(rx_data),
        .rx_empty(rx_empty), .busy(busy), .done(done), .err_clr(err_clr),
        .err(err), .error(error), .tx_flush(tx_flush), .rx_flush(rx_flush), .sclk(sclk), .mosi(mosi), .miso(miso),
        .cs_n(cs_n));

    spi_slave_model slave (.sclk(sclk), .cs_n(cs_n), .mosi(mosi),
        .cpol(s_cpol), .cpha(s_cpha), .miso(slave_miso));

    always #5 clk = ~clk;
    always @(posedge sclk) sclk_count = sclk_count + 1;
    always @(posedge cs_n) cs_rises = cs_rises + 1;

    task check(input ok, input [8*48-1:0] name);
        begin
            if (ok) $display("PASS %0s", name);
            else begin
                $display("FAIL %0s (err=%b sclk=%0d cs_rises=%0d)",
                         name, err, sclk_count, cs_rises);
                errors = errors + 1;
            end
        end
    endtask

    task clear_err;
        begin err_clr = 1; @(negedge clk); err_clr = 0; end
    endtask

    task push(input [7:0] d);               // waits for room
        begin
            while (tx_full) @(negedge clk);
            tx_wr = 1; tx_data = d; @(negedge clk); tx_wr = 0;
        end
    endtask

    task push_raw(input [7:0] d);           // writes even if full
        begin tx_wr = 1; tx_data = d; @(negedge clk); tx_wr = 0; end
    endtask

    task go(input [7:0] n, input [7:0] d, input [15:0] t);
        begin
            sclk_count = 0; cs_rises = 0;
            burst_len = n; div = d; timeout = t;
            start = 1; @(negedge clk); start = 0;
        end
    endtask

    task pop_check(input [7:0] expected, inout ok);
        begin
            while (rx_empty) @(negedge clk);
            if (rx_data !== (expected ^ rx_xor)) ok = 0;
            rx_rd = 1; @(negedge clk); rx_rd = 0;
        end
    endtask

    task report(input [7:0] n, input [7:0] d, input ok);
        begin
            if (ok && sclk_count == 8*n && cs_rises == 1 && cs_n && !busy
                && rx_empty && err == 0 && !error)
                $display("PASS burst=%0d div=%0d sclk_pulses=%0d", n, d, sclk_count);
            else begin
                $display("FAIL burst=%0d div=%0d sclk_pulses=%0d cs_rises=%0d err=%b",
                         n, d, sclk_count, cs_rises, err);
                errors = errors + 1;
            end
        end
    endtask

    // fill TX first, then start (n up to 16)
    task burst(input [7:0] n, input [7:0] d, input [15:0] t);
        reg ok;
        begin
            ok = 1;
            for (i = 0; i < n; i = i + 1) push(8'hA0 + i);
            go(n, d, t);
            wait (done); @(negedge clk);
            for (i = 0; i < n; i = i + 1) pop_check(8'hA0 + i, ok);
            report(n, d, ok);
        end
    endtask

    // longer than the FIFO: host runs late, so the master must stall
    task long_burst(input [7:0] n, input [7:0] d, input [15:0] t);
        reg ok;
        integer w, r;
        begin
            ok = 1;
            go(n, d, t);
            fork
                for (w = 0; w < n; w = w + 1) begin
                    repeat (10) @(negedge clk);
                    push(w);
                end
                begin
                    wait (done);
                end
                begin
                    repeat (1500) @(negedge clk);   // RX fills up meanwhile
                    for (r = 0; r < n; r = r + 1) pop_check(r, ok);
                end
            join
            @(negedge clk);
            report(n, d, ok);
        end
    endtask

    // load the slave with (base + i) ^ rx_xor, the bytes the master expects
    task slave_load(input [7:0] base);
        begin
            for (i = 0; i < 256; i = i + 1)
                slave.tx_mem[i] = (base + i) ^ rx_xor;
        end
    endtask

    task slave_check(input [7:0] n, input [7:0] base, input [8*48-1:0] name);
        reg ok2;
        begin
            ok2 = (slave.rx_count == n) && (slave.errors == 0);
            for (i = 0; i < n; i = i + 1)
                if (slave.rx_mem[i] !== base + i) ok2 = 0;
            check(ok2 && sclk === s_cpol, name);
        end
    endtask

    reg ok;
    initial begin
        $dumpfile("spi_top.vcd");
        $dumpvars(0, tb_spi_top);
        repeat (2) @(negedge clk);
        rst_n = 1;
        @(negedge clk);

        // ---- normal bursts, timeout off and on ----
        burst(4, 1, 0);
        burst(1, 0, 0);
        burst(16, 0, 0);
        burst(3, 4, 0);
        long_burst(24, 1, 0);
        burst(4, 1, 16'd50);                 // timeout armed, never trips
        long_burst(24, 1, 16'd4000);         // stalls shorter than timeout

        // ---- timeout: TX runs dry (2 of 4 bytes supplied) ----
        push(8'h11); push(8'h22);
        go(4, 1, 16'd100);
        wait (done); @(negedge clk);
        ok = 1;
        pop_check(8'h11, ok); pop_check(8'h22, ok);
        check(ok && err == E_TIMEOUT && error && cs_n && !busy && rx_empty
              && sclk_count == 16 && cs_rises == 1,
              "timeout when TX FIFO runs dry");
        clear_err;
        check(err == 0 && !error, "err_clr clears flags");

        // ---- timeout: RX FIFO full and host not reading ----
        for (i = 0; i < 16; i = i + 1) push(i);
        go(16, 0, 0);
        wait (done); @(negedge clk);         // RX now full
        push(8'h77);
        go(1, 0, 16'd50);
        wait (done); @(negedge clk);
        check(err == E_TIMEOUT && sclk_count == 0 && cs_n && !busy,
              "timeout when RX FIFO full");
        ok = 1;
        for (i = 0; i < 16; i = i + 1) pop_check(i, ok);
        check(ok && rx_empty, "RX data intact after timeout");
        check(dut.tx_empty, "timeout flushed unsent TX byte");
        // next burst must send only its own byte, not the stale 0x77
        push(8'h88);
        go(1, 0, 0);
        wait (done); @(negedge clk);
        ok = 1; pop_check(8'h88, ok);
        check(ok && rx_empty && sclk_count == 8 && dut.tx_empty,
              "next burst sends only its own byte");
        clear_err;

        // ---- timeout with TX partly loaded mid-burst (RX full) ----
        for (i = 0; i < 16; i = i + 1) push(i);
        go(16, 0, 0);
        wait (done); @(negedge clk);         // RX full again
        push(8'h61); push(8'h62); push(8'h63);
        go(3, 0, 16'd40);
        wait (done); @(negedge clk);
        check(err == E_TIMEOUT && dut.tx_empty && sclk_count == 0,
              "timeout flushes all 3 unsent TX bytes");
        ok = 1;
        for (i = 0; i < 16; i = i + 1) pop_check(i, ok);
        check(ok && rx_empty, "RX kept on timeout");
        clear_err;

        // ---- explicit flush inputs ----
        push(8'h91); push(8'h92);
        tx_flush = 1; @(negedge clk); tx_flush = 0;
        check(dut.tx_empty && err == 0, "tx_flush empties TX FIFO");
        push(8'h93);
        go(1, 0, 0);
        wait (done); @(negedge clk);
        check(!rx_empty && rx_data == 8'h93, "burst after tx_flush sends new byte");
        rx_flush = 1; @(negedge clk); rx_flush = 0;
        check(rx_empty && err == 0, "rx_flush empties RX FIFO");

        // ---- TX overflow ----
        for (i = 0; i < 16; i = i + 1) push_raw(8'hC0 + i);
        check(tx_full && err == 0, "TX full, no error yet");
        push_raw(8'hEE);
        check(err == E_TXOVF, "tx_overflow flagged");
        go(16, 0, 0);
        wait (done); @(negedge clk);
        ok = 1;
        for (i = 0; i < 16; i = i + 1) pop_check(8'hC0 + i, ok);
        check(ok, "overflowing byte was dropped, rest intact");
        clear_err;

        // ---- RX underflow ----
        rx_rd = 1; @(negedge clk); rx_rd = 0;
        check(err == E_RXUNF, "rx_underflow flagged");
        clear_err;

        // ---- bad burst length ----
        go(0, 0, 0);
        @(negedge clk);
        check(err == E_BADLEN && !busy && cs_n, "burst_len=0 flagged and ignored");
        clear_err;

        // ---- start while busy ----
        push(8'h5A); push(8'hA5);
        go(2, 1, 0);
        start = 1; @(negedge clk); start = 0;
        check(err == E_BUSY && busy, "start while busy flagged");
        wait (done); @(negedge clk);
        ok = 1; pop_check(8'h5A, ok); pop_check(8'hA5, ok);
        check(ok && sclk_count == 16 && cs_rises == 1,
              "busy burst unaffected by second start");

        // ---- flags are sticky and accumulate ----
        rx_rd = 1; @(negedge clk); rx_rd = 0;
        check(err == (E_BUSY | E_RXUNF), "flags accumulate until cleared");
        // error arriving during err_clr is kept
        err_clr = 1; rx_rd = 1; @(negedge clk); err_clr = 0; rx_rd = 0;
        check(err == E_RXUNF, "new error during err_clr is kept");
        clear_err;

        // ---- all four SPI modes against a slave model ----
        use_slave = 1; rx_xor = 8'hFF;
        for (m = 0; m < 4; m = m + 1) begin
            cpol = m[1]; cpha = m[0]; s_cpol = cpol; s_cpha = cpha;
            repeat (3) @(negedge clk);
            check(sclk === cpol && cs_n, "SCLK idles at CPOL before start");
            $display("----- mode %0d (CPOL=%0d CPHA=%0d)", m, cpol, cpha);
            slave_load(8'hA0);
            burst(4, 1, 0);   slave_check(4,  8'hA0, "slave got 4-byte burst");
            burst(1, 0, 0);   slave_check(1,  8'hA0, "slave got 1-byte burst");
            burst(16, 0, 0);  slave_check(16, 8'hA0, "slave got 16-byte burst");
            burst(3, 4, 0);   slave_check(3,  8'hA0, "slave got 3-byte burst, div 4");
            slave_load(8'h00);
            long_burst(24, 1, 0);
            slave_check(24, 8'h00, "slave got stalled 24-byte burst");
        end

        // mode is latched at start: changing it mid-burst has no effect
        cpol = 0; cpha = 1; s_cpol = 0; s_cpha = 1; slave_load(8'hA0);
        repeat (3) @(negedge clk);
        for (i = 0; i < 4; i = i + 1) push(8'hA0 + i);
        go(4, 1, 0);
        repeat (5) @(negedge clk);
        cpol = 1; cpha = 0;                  // ignored until done
        wait (done);
        ok = (sclk_count == 32);             // new CPOL only shows after CS rise
        @(negedge clk);
        for (i = 0; i < 4; i = i + 1) pop_check(8'hA0 + i, ok);
        check(ok && slave.rx_count == 4 && slave.errors == 0
              && slave.rx_mem[3] == 8'hA3, "mode change mid-burst ignored");
        check(sclk === 1'b1, "SCLK follows new CPOL after burst");
        use_slave = 0; rx_xor = 0; cpol = 0; cpha = 0;

        $display("Errors: %0d", errors);
        $finish;
    end

    initial begin
        #2000000 $display("FAIL: simulation hung");
        $finish;
    end
endmodule
