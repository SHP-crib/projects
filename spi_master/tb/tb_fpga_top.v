// Testbench for the Basys 3 board wrapper (fpga/basys3/fpga_top.v).
// Debounce is shortened. Checks: external loopback passes in all 4 modes
// and at slow SCLK, internal loopback (SW15) passes with MISO stuck high,
// an open MISO (no jumper, pulled up) fails, and a held start button runs
// only one test.
`timescale 1ns/1ps
module tb_fpga_top;
    reg         clk = 0, btnC = 1, btnU = 0;
    reg  [15:0] sw = 0;
    wire [15:0] led;
    wire        cs_n, mosi, sclk;
    reg         jumper = 1;              // 1 = JA2-JA3 wire fitted
    wire        miso = jumper ? mosi : 1'b1;   // open pin reads the pull-up

    integer errors = 0, checks = 0, runs = 0;

    fpga_top #(.DEBOUNCE_BITS(4)) dut (.clk(clk), .btnC(btnC), .btnU(btnU),
        .sw(sw), .led(led), .spi_cs_n(cs_n), .spi_mosi(mosi),
        .spi_miso(miso), .spi_sclk(sclk));

    always #5 clk = ~clk;                // 100 MHz
    always @(negedge cs_n) runs = runs + 1;

    task press; begin
        btnU = 1; repeat (100) @(posedge clk);
        btnU = 0; repeat (100) @(posedge clk);
        wait (led[0] == 1'b0);           // test finished
        repeat (5) @(posedge clk);
    end endtask

    task check(input exp_pass, input [255:0] name); begin
        checks = checks + 1;
        if (led[1] === exp_pass && led[2] === !exp_pass)
            $display("PASS %0s  (pass=%b fail=%b err=%b rx0=%h)", name,
                     led[1], led[2], led[7:3], led[15:8]);
        else begin
            errors = errors + 1;
            $display("FAIL %0s  (pass=%b fail=%b err=%b rx0=%h)", name,
                     led[1], led[2], led[7:3], led[15:8]);
        end
    end endtask

    integer m, r0;
    initial begin
        $dumpfile("tb_fpga_top.vcd");
        $dumpvars(0, tb_fpga_top);
        repeat (10) @(posedge clk);
        btnC = 0;
        repeat (10) @(posedge clk);

        for (m = 0; m < 4; m = m + 1) begin
            sw = m;
            repeat (5) @(posedge clk);
            press;
            check(1, m == 0 ? "external loopback, mode 0" : m == 1 ? "external loopback, mode 1" : m == 2 ? "external loopback, mode 2" : "external loopback, mode 3");
        end

        sw = 16'h0004;                   // mode 0, slow SCLK
        repeat (5) @(posedge clk);
        press;
        check(1, "external loopback, slow SCLK");

        jumper = 0; sw = 16'h0003;       // no jumper: MISO reads 1s
        repeat (5) @(posedge clk);
        press;
        check(0, "no jumper fails");

        sw = 16'h8003;                   // internal loopback, still no jumper
        repeat (5) @(posedge clk);
        press;
        check(1, "internal loopback (SW15)");

        // held button: one press, one burst
        r0 = runs;
        btnU = 1; repeat (20000) @(posedge clk);
        btnU = 0; repeat (100) @(posedge clk);
        wait (led[0] == 1'b0);
        checks = checks + 1;
        if (runs - r0 == 1) $display("PASS held button runs once");
        else begin
            errors = errors + 1;
            $display("FAIL held button ran %0d bursts", runs - r0);
        end

        if (errors == 0) $display("tb_fpga_top: ALL %0d CHECKS PASSED", checks);
        else             $display("tb_fpga_top: %0d of %0d checks FAILED", errors, checks);
        $finish;
    end

    initial begin #20_000_000; $display("FAIL timeout"); $finish; end
endmodule
