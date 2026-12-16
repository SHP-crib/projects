`timescale 1ns/1ps
module tb_clk_div;
    reg clk = 0, rst_n = 0, en = 0, cpol = 0;
    reg [7:0] div = 8'd1;
    wire sclk, lead_tick, trail_tick;
    time t1, t2;

    clk_div dut (.clk(clk), .rst_n(rst_n), .en(en), .cpol(cpol), .div(div),
                 .sclk(sclk), .lead_tick(lead_tick), .trail_tick(trail_tick));

    always #5 clk = ~clk;         // 100 MHz

    task check(input p, input [7:0] d);
        reg idle_ok, first_ok;
        begin
            en = 0; div = d; cpol = p;
            repeat (3) @(negedge clk);
            idle_ok = (sclk === p);
            en = 1;
            @(sclk) first_ok = (sclk === !p);   // first edge leaves idle level
            t1 = $time;
            @(sclk); @(sclk) t2 = $time;
            @(negedge clk); en = 0; @(negedge clk);
            if (t2 - t1 == 20*(d+1) && idle_ok && first_ok && sclk === p)
                $display("PASS cpol=%0d div=%0d period=%0d ns", p, d, t2-t1);
            else
                $display("FAIL cpol=%0d div=%0d period=%0d ns idle_ok=%b first_ok=%b",
                         p, d, t2-t1, idle_ok, first_ok);
        end
    endtask

    initial begin
        $dumpfile("clk_div.vcd");
        $dumpvars(0, tb_clk_div);
        repeat (2) @(negedge clk);
        rst_n = 1;
        check(0, 0); check(0, 1); check(0, 4);
        check(1, 0); check(1, 1); check(1, 4);
        $finish;
    end
endmodule
