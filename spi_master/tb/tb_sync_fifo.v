`timescale 1ns/1ps
module tb_sync_fifo;
    reg clk = 0, rst_n = 0, wr_en = 0, rd_en = 0, flush = 0;
    reg [7:0] wr_data = 0;
    wire [7:0] rd_data;
    wire full, empty;
    integer i, errors = 0;

    sync_fifo dut (.clk(clk), .rst_n(rst_n), .flush(flush), .wr_en(wr_en), .wr_data(wr_data),
                   .rd_en(rd_en), .rd_data(rd_data), .full(full), .empty(empty));

    always #5 clk = ~clk;

    task check(input ok, input [8*32-1:0] name);
        begin
            if (ok) $display("PASS %0s", name);
            else begin $display("FAIL %0s", name); errors = errors + 1; end
        end
    endtask

    // inputs change on the falling edge, FIFO acts on the rising edge
    task push(input [7:0] d);
        begin wr_en = 1; wr_data = d; @(negedge clk); wr_en = 0; end
    endtask

    task pop;
        begin rd_en = 1; @(negedge clk); rd_en = 0; end
    endtask

    reg ok;
    initial begin
        $dumpfile("sync_fifo.vcd");
        $dumpvars(0, tb_sync_fifo);
        repeat (2) @(negedge clk);
        rst_n = 1;
        @(negedge clk);
        check(empty && !full, "empty after reset");

        for (i = 0; i < 16; i = i + 1) push(i);
        check(full && !empty, "full after 16 writes");

        push(8'hFF);                       // must be ignored
        check(full, "write when full ignored");

        ok = 1;
        for (i = 0; i < 16; i = i + 1) begin
            if (rd_data !== i) ok = 0;
            pop;
        end
        check(ok, "data comes out in order");
        check(empty, "empty after 16 reads");

        pop;                               // must be ignored
        check(empty && !full, "read when empty ignored");

        push(8'hA0);
        wr_en = 1; wr_data = 8'hB1; rd_en = 1;   // both at once
        @(negedge clk);
        wr_en = 0; rd_en = 0;
        check(rd_data === 8'hB1 && !empty, "simultaneous read and write");
        pop;
        check(empty, "count unchanged by both");

        for (i = 0; i < 5; i = i + 1) push(8'h30 + i);
        flush = 1; @(negedge clk); flush = 0;
        check(empty && !full, "flush empties FIFO");
        push(8'h44);
        check(rd_data === 8'h44 && !empty, "write after flush comes out");
        pop;

        for (i = 0; i < 16; i = i + 1) push(i);
        flush = 1; wr_en = 1; wr_data = 8'h55; rd_en = 1;   // flush wins
        @(negedge clk);
        flush = 0; wr_en = 0; rd_en = 0;
        check(empty && !full, "flush wins over write and read");

        $display("Errors: %0d", errors);
        $finish;
    end
endmodule
