// SPI master: SPI modes 0-3 (MSB first), burst transfers, 16-deep TX/RX FIFOs, clock divider,
// stall timeout and sticky error flags.
//
// err bits (sticky until err_clr; a new error in the same cycle as err_clr
// stays set):
//   [0] timeout      burst stalled for `timeout` cycles and was aborted
//   [1] tx_overflow  tx_wr while tx_full (byte dropped)
//   [2] rx_underflow rx_rd while rx_empty (read ignored)
//   [3] bad_len      start with burst_len == 0 (start ignored)
//   [4] start_busy   start while busy (start ignored)
// SPI mode: cpol/cpha are sampled on start and held for the burst. Between
// bursts SCLK idles at the cpol input, so set the mode before start (it then
// shows on SCLK at least div+1 clocks before the first edge).
// FIFO flush: on a timeout the TX FIFO is emptied in the same cycle that
// `timed_out` pulses (one cycle before `done`), so unsent bytes of the
// aborted burst never leak into the next one. Bytes already received stay in
// the RX FIFO. tx_flush / rx_flush empty a FIFO at any time; a write or read
// in the same cycle is dropped. Flushing TX during a burst makes it stall.
module spi_top (
    input  wire        clk,
    input  wire        rst_n,
    // host side
    input  wire        start,
    input  wire [7:0]  burst_len,
    input  wire [7:0]  div,
    input  wire        cpol,         // SPI mode = {cpol, cpha}
    input  wire        cpha,
    input  wire [15:0] timeout,      // stall limit in clk cycles, 0 = off
    input  wire        tx_wr,
    input  wire [7:0]  tx_data,
    output wire        tx_full,
    input  wire        rx_rd,
    output wire [7:0]  rx_data,
    output wire        rx_empty,
    output wire        busy,
    output wire        done,
    input  wire        err_clr,
    input  wire        tx_flush,     // empty the TX FIFO
    input  wire        rx_flush,     // empty the RX FIFO
    output reg  [4:0]  err,
    output wire        error,        // OR of all err bits
    // SPI pins
    output wire        sclk,
    output wire        mosi,
    input  wire        miso,
    output wire        cs_n
);
    wire       tx_empty, rx_full;
    wire [7:0] tx_byte, rx_byte, div_q;
    wire       byte_start, byte_done, shift_busy;
    wire       lead_tick, trail_tick;
    wire       timed_out;
    wire       cpol_q, cpha_q;
    // SCLK idles at the cpol input between bursts, so a mode change shows on
    // SCLK before the next CS falling edge; during a burst the latched value.
    wire       sclk_pol = busy ? cpol_q : cpol;

    sync_fifo u_tx (.clk(clk), .rst_n(rst_n), .flush(tx_flush || timed_out),
        .wr_en(tx_wr), .wr_data(tx_data), .full(tx_full),
        .rd_en(byte_start), .rd_data(tx_byte), .empty(tx_empty));

    sync_fifo u_rx (.clk(clk), .rst_n(rst_n), .flush(rx_flush),
        .wr_en(byte_done), .wr_data(rx_byte), .full(rx_full),
        .rd_en(rx_rd), .rd_data(rx_data), .empty(rx_empty));

    spi_fsm u_fsm (.clk(clk), .rst_n(rst_n), .start(start),
        .burst_len(burst_len), .div(div), .cpol(cpol), .cpha(cpha),
        .timeout(timeout),
        .tx_empty(tx_empty), .rx_full(rx_full), .byte_done(byte_done),
        .byte_start(byte_start), .div_q(div_q), .cpol_q(cpol_q),
        .cpha_q(cpha_q), .cs_n(cs_n), .busy(busy),
        .done(done), .timed_out(timed_out));

    clk_div u_div (.clk(clk), .rst_n(rst_n), .en(shift_busy), .cpol(sclk_pol),
        .div(div_q), .sclk(sclk), .lead_tick(lead_tick),
        .trail_tick(trail_tick));

    spi_shift u_shift (.clk(clk), .rst_n(rst_n), .start(byte_start),
        .cpha(cpha_q), .tx_data(tx_byte), .lead_tick(lead_tick),
        .trail_tick(trail_tick),
        .miso(miso), .mosi(mosi), .rx_data(rx_byte),
        .busy(shift_busy), .done(byte_done));

    // error detection
    wire [4:0] err_set = {
        start && busy,                          // [4] start_busy
        start && !busy && (burst_len == 8'd0),  // [3] bad_len
        rx_rd && rx_empty,                      // [2] rx_underflow
        tx_wr && tx_full,                       // [1] tx_overflow
        timed_out                               // [0] timeout
    };

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)       err <= 5'd0;
        else if (err_clr) err <= err_set;
        else              err <= err | err_set;
    end

    assign error = |err;
endmodule
