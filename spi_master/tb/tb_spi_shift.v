`timescale 1ns/1ps
module tb_spi_shift;
    reg clk = 0, rst_n = 0, start = 0, loopback = 1;
    reg [7:0] tx_data = 0, div = 1;
    wire sclk, rise_tick, fall_tick, mosi, miso, busy, done;
    wire [7:0] rx_data;
    integer errors = 0;

    // simple slave: sends slave_tx, records what it receives
    reg [7:0] slave_tx = 0, slave_sh = 0, slave_rx = 0;
    always @(posedge sclk) slave_rx <= {slave_rx[6:0], mosi};
    always @(negedge sclk) slave_sh <= {slave_sh[6:0], 1'b0};

    assign miso = loopback ? mosi : slave_sh[7];

    clk_div u_div (.clk(clk), .rst_n(rst_n), .en(busy), .div(div),
                   .sclk(sclk), .rise_tick(rise_tick), .fall_tick(fall_tick));

    spi_shift dut (.clk(clk), .rst_n(rst_n), .start(start), .tx_data(tx_data),
                   .rise_tick(rise_tick), .fall_tick(fall_tick), .miso(miso),
                   .mosi(mosi), .rx_data(rx_data), .busy(busy), .done(done));

    always #5 clk = ~clk;

    task transfer(input lb, input [7:0] d, input [7:0] m, input [7:0] s);
        reg [7:0] expected;
        begin
            loopback = lb; div = d; tx_data = m; slave_tx = s;
            @(negedge clk);
            slave_sh = s;
            start = 1;
            @(negedge clk);
            start = 0;
            @(posedge done);
            @(negedge clk);
            expected = lb ? m : s;
            if (rx_data === expected && slave_rx === m)
                $display("PASS %0s div=%0d sent=%h received=%h",
                         lb ? "loopback" : "slave   ", d, m, rx_data);
            else begin
                $display("FAIL div=%0d sent=%h received=%h expected=%h",
                         d, m, rx_data, expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("spi_shift.vcd");
        $dumpvars(0, tb_spi_shift);
        repeat (2) @(negedge clk);
        rst_n = 1;
        transfer(1, 1, 8'hA5, 8'h00);
        transfer(1, 0, 8'h3C, 8'h00);
        transfer(1, 4, 8'h81, 8'h00);
        transfer(0, 1, 8'hA5, 8'h5A);
        transfer(0, 0, 8'h0F, 8'hC3);
        $display("Errors: %0d", errors);
        $finish;
    end

    initial begin
        #100000 $display("FAIL: simulation hung");
        $finish;
    end
endmodule
