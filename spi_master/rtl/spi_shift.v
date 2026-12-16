// One byte, MSB first, any SPI mode. CPOL is handled by clk_div; this module
// only needs CPHA (lead_tick / trail_tick are mode independent):
//   CPHA=0: MOSI valid before the first edge, sample MISO on leading edges,
//           change MOSI on trailing edges.
//   CPHA=1: change MOSI on leading edges, sample MISO on trailing edges.
// In both cases the byte ends on the 8th trailing edge, with SCLK back at its
// idle level. `cpha` must be stable while busy.
module spi_shift (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,       // one-cycle pulse
    input  wire       cpha,
    input  wire [7:0] tx_data,
    input  wire       lead_tick,   // from clk_div
    input  wire       trail_tick,  // from clk_div
    input  wire       miso,
    output reg        mosi,
    output reg  [7:0] rx_data,
    output reg        busy,        // also enables clk_div
    output reg        done         // one-cycle pulse
);
    reg [7:0] tx_sh, rx_sh;        // tx_sh: bits not yet driven on MOSI
    reg [2:0] bit_cnt;
    wire [7:0] rx_next = {rx_sh[6:0], miso};
    wire last = (bit_cnt == 3'd7);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_sh   <= 8'd0;
            rx_sh   <= 8'd0;
            rx_data <= 8'd0;
            bit_cnt <= 3'd0;
            mosi    <= 1'b0;
            busy    <= 1'b0;
            done    <= 1'b0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                if (start) begin
                    bit_cnt <= 3'd0;
                    busy    <= 1'b1;
                    if (cpha)
                        tx_sh <= tx_data;               // first bit on lead edge
                    else begin
                        mosi  <= tx_data[7];            // first bit right away
                        tx_sh <= {tx_data[6:0], 1'b0};
                    end
                end
            end else if (lead_tick) begin
                if (cpha) begin
                    mosi  <= tx_sh[7];
                    tx_sh <= {tx_sh[6:0], 1'b0};
                end else
                    rx_sh <= rx_next;
            end else if (trail_tick) begin
                if (cpha)
                    rx_sh <= rx_next;
                if (last) begin
                    rx_data <= cpha ? rx_next : rx_sh;
                    busy    <= 1'b0;
                    done    <= 1'b1;
                end else begin
                    if (!cpha) begin
                        mosi  <= tx_sh[7];
                        tx_sh <= {tx_sh[6:0], 1'b0};
                    end
                    bit_cnt <= bit_cnt + 3'd1;
                end
            end
        end
    end
endmodule
