`timescale 1ns/1ps
// Behavioural SPI slave for the testbenches, any mode, MSB first.
// Before a transfer, fill tx_mem with the bytes to send; afterwards rx_mem
// holds the bytes received and rx_count how many. `errors` counts protocol
// violations: SCLK not at its idle level when CS changes, and MOSI changing
// in the same instant as a sampling edge (no setup time).
module spi_slave_model (
    input  wire sclk,
    input  wire cs_n,
    input  wire mosi,
    input  wire cpol,
    input  wire cpha,
    output reg  miso
);
    reg [7:0] tx_mem [0:255];
    reg [7:0] rx_mem [0:255];
    reg [7:0] sh_in;
    integer   byte_idx, bit_idx, rx_count, errors;
    time      t_mosi, t_sample;
    reg       lead;

    initial begin
        miso = 1'b0; errors = 0; rx_count = 0; byte_idx = 0; bit_idx = 0;
        t_mosi = 0; sh_in = 0;
    end

    always @(mosi) t_mosi = $time;

    always @(negedge cs_n) begin
        byte_idx = 0; bit_idx = 0; rx_count = 0;
        if (sclk !== cpol) begin
            $display("SLAVE: SCLK=%b at CS fall, expected idle %b", sclk, cpol);
            errors = errors + 1;
        end
        if (!cpha) miso = tx_mem[0][7];
    end

    always @(posedge cs_n) begin
        if ($time > 0 && sclk !== cpol) begin
            $display("SLAVE: SCLK=%b at CS rise, expected idle %b", sclk, cpol);
            errors = errors + 1;
        end
    end

    task sample;
        begin
            sh_in = {sh_in[6:0], mosi};
            t_sample = $time;
            #1 if (t_mosi == t_sample) begin
                $display("SLAVE: MOSI changed on the sampling edge at %0t", t_sample);
                errors = errors + 1;
            end
        end
    endtask

    task end_bit;
        begin
            if (bit_idx == 7) begin
                rx_mem[byte_idx] = sh_in;
                byte_idx = byte_idx + 1;
                rx_count = byte_idx;
                bit_idx  = 0;
            end else
                bit_idx = bit_idx + 1;
        end
    endtask

    always @(sclk) if (cs_n === 1'b0) begin
        lead = (sclk !== cpol);                  // moved away from idle
        if (!cpha) begin
            if (lead) sample;
            else begin
                end_bit;
                miso = tx_mem[byte_idx][7 - bit_idx];
            end
        end else begin
            if (lead) miso = tx_mem[byte_idx][7 - bit_idx];
            else begin
                sample;
                end_bit;
            end
        end
    end
endmodule
