`timescale 1ns/1ps
module tb_clk_div;
    reg clk = 0, rst_n = 0, en = 0;
    reg [7:0] div = 8'd1;
    wire sclk, rise_tick, fall_tick;
    time t1, t2;

    clk_div dut (.clk(clk), .rst_n(rst_n), .en(en), .div(div),
                 .sclk(sclk), .rise_tick(rise_tick), .fall_tick(fall_tick));

    always #5 clk = ~clk;         // 100 MHz

    task check(input [7:0] d);
        begin
            en = 0; div = d;
            repeat (3) @(negedge clk);
            en = 1;
            @(posedge sclk) t1 = $time;
            @(posedge sclk) t2 = $time;
            if (t2 - t1 == 20*(d+1)) $display("PASS div=%0d period=%0d ns", d, t2-t1);
            else                     $display("FAIL div=%0d period=%0d ns", d, t2-t1);
        end
    endtask

    initial begin
        $dumpfile("clk_div.vcd");
        $dumpvars(0, tb_clk_div);
        repeat (2) @(negedge clk);
        rst_n = 1;
        check(0);
        check(1);
        check(4);
        $finish;
    end
endmodule
