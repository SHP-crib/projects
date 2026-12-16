`timescale 1ns/1ps
module tb_spi_shift;
    reg clk = 0, rst_n = 0, start = 0, cs_n = 1, cpol = 0, cpha = 0;
    reg [7:0] tx_data = 0, div = 1;
    wire sclk, lead_tick, trail_tick, mosi, miso, busy, done;
    wire [7:0] rx_data;
    integer errors = 0, m;

    clk_div u_div (.clk(clk), .rst_n(rst_n), .en(busy), .cpol(cpol), .div(div),
                   .sclk(sclk), .lead_tick(lead_tick), .trail_tick(trail_tick));

    spi_shift dut (.clk(clk), .rst_n(rst_n), .start(start), .cpha(cpha),
                   .tx_data(tx_data), .lead_tick(lead_tick),
                   .trail_tick(trail_tick), .miso(miso), .mosi(mosi),
                   .rx_data(rx_data), .busy(busy), .done(done));

    spi_slave_model slave (.sclk(sclk), .cs_n(cs_n), .mosi(mosi),
                           .cpol(cpol), .cpha(cpha), .miso(miso));

    always #5 clk = ~clk;

    task transfer(input [1:0] mode, input [7:0] d, input [7:0] m_byte,
                  input [7:0] s_byte);
        integer e0;
        begin
            cpol = mode[1]; cpha = mode[0]; div = d; tx_data = m_byte;
            slave.tx_mem[0] = s_byte;
            e0 = slave.errors;
            repeat (2) @(negedge clk);
            cs_n = 0;
            @(negedge clk);
            start = 1;
            @(negedge clk);
            start = 0;
            @(posedge done);
            @(negedge clk);
            cs_n = 1;
            @(negedge clk);
            if (rx_data === s_byte && slave.rx_count == 1
                && slave.rx_mem[0] === m_byte && slave.errors == e0
                && sclk === cpol)
                $display("PASS mode %0d div=%0d sent=%h received=%h",
                         mode, d, m_byte, rx_data);
            else begin
                $display("FAIL mode %0d div=%0d sent=%h slave got=%h received=%h expected=%h",
                         mode, d, m_byte, slave.rx_mem[0], rx_data, s_byte);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("spi_shift.vcd");
        $dumpvars(0, tb_spi_shift);
        repeat (2) @(negedge clk);
        rst_n = 1;
        for (m = 0; m < 4; m = m + 1) begin
            transfer(m, 1, 8'hA5, 8'h5A);
            transfer(m, 0, 8'h0F, 8'hC3);
            transfer(m, 4, 8'h81, 8'h7E);
            transfer(m, 0, 8'h01, 8'h80);
        end
        $display("Errors: %0d", errors);
        $finish;
    end

    initial begin
        #100000 $display("FAIL: simulation hung");
        $finish;
    end
endmodule
