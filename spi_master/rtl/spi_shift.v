// One byte, SPI mode 0 (CPOL=0, CPHA=0), MSB first
module spi_shift (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,       // one-cycle pulse
    input  wire [7:0] tx_data,
    input  wire       rise_tick,   // from clk_div
    input  wire       fall_tick,   // from clk_div
    input  wire       miso,
    output wire       mosi,
    output reg  [7:0] rx_data,
    output reg        busy,        // also enables clk_div
    output reg        done         // one-cycle pulse
);
    reg [7:0] tx_sh, rx_sh;
    reg [2:0] bit_cnt;

    assign mosi = tx_sh[7];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_sh   <= 8'd0;
            rx_sh   <= 8'd0;
            rx_data <= 8'd0;
            bit_cnt <= 3'd0;
            busy    <= 1'b0;
            done    <= 1'b0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                if (start) begin
                    tx_sh   <= tx_data;
                    bit_cnt <= 3'd0;
                    busy    <= 1'b1;
                end
            end else if (rise_tick) begin
                rx_sh <= {rx_sh[6:0], miso};        // sample on rising edge
            end else if (fall_tick) begin
                if (bit_cnt == 3'd7) begin
                    rx_data <= rx_sh;
                    busy    <= 1'b0;
                    done    <= 1'b1;
                end else begin
                    tx_sh   <= {tx_sh[6:0], 1'b0};  // shift on falling edge
                    bit_cnt <= bit_cnt + 3'd1;
                end
            end
        end
    end
endmodule
