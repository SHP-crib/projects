// Board top level for the SPI master: loopback self-test on a Digilent
// Basys 3 (Artix-7 XC7A35T, 100 MHz clock). See fpga/basys3/README.md.
//
// Press BTNU: the test writes 8 bytes to the TX FIFO, sends them as one
// burst, then reads the 8 received bytes and compares them with what was
// sent. With MOSI looped back to MISO (a jumper wire on Pmod JA, or SW15 on
// for an internal loopback) every byte must come back unchanged.
//
//   BTNC        reset (hold)          BTNU        start one test
//   SW1:SW0     SPI mode {cpol,cpha}  SW2         slow SCLK (~195 kHz) instead of 1 MHz
//   SW15        internal loopback (no jumper needed)
//   LD0         test running          LD1         PASS (all bytes matched, no error)
//   LD2         FAIL                  LD7:LD3     spi_top err[4:0] of the last test
//   LD15:LD8    first received byte of the last test
//
// Pmod JA (top row, standard Digilent SPI order):
//   JA1 CS_N   JA2 MOSI   JA3 MISO   JA4 SCLK   (pin 5 GND, pin 6 3V3)
// For the external loopback, put a jumper wire between JA2 and JA3.
module fpga_top (
    input  wire        clk,          // 100 MHz
    input  wire        btnC,         // reset, active high
    input  wire        btnU,         // start, active high
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire        spi_cs_n,
    output wire        spi_mosi,
    input  wire        spi_miso,
    output wire        spi_sclk
);
    localparam [7:0]  N_BYTES  = 8'd8;
    localparam [7:0]  DIV_FAST = 8'd49;     // 100 MHz / (2*50)  = 1 MHz
    localparam [7:0]  DIV_SLOW = 8'd255;    // 100 MHz / (2*256) = 195 kHz
    localparam [15:0] TIMEOUT  = 16'd10000; // 100 us stall limit
    parameter         DEBOUNCE_BITS = 20;   // 2^20 clocks = ~10 ms

    // ---------------- reset: async assert, sync release ----------------
    reg [2:0] rst_sync;
    always @(posedge clk or posedge btnC)
        if (btnC) rst_sync <= 3'b000;
        else      rst_sync <= {rst_sync[1:0], 1'b1};
    wire rst_n = rst_sync[2];

    // ---------------- start button: sync, debounce, rising edge ----------------
    reg [1:0] btn_sync;
    reg       btn_stable, btn_prev;
    reg [DEBOUNCE_BITS-1:0] db_cnt;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btn_sync   <= 2'b00;
            btn_stable <= 1'b0;
            btn_prev   <= 1'b0;
            db_cnt     <= 0;
        end else begin
            btn_sync <= {btn_sync[0], btnU};
            btn_prev <= btn_stable;
            if (btn_sync[1] == btn_stable)
                db_cnt <= 0;
            else if (&db_cnt) begin
                btn_stable <= btn_sync[1];
                db_cnt     <= 0;
            end else
                db_cnt <= db_cnt + 1'b1;
        end
    end
    wire go = btn_stable && !btn_prev;

    // switches are slow and only read when a test starts; two flops anyway
    reg [15:0] sw_s1, sw_q;
    always @(posedge clk) begin
        sw_s1 <= sw;
        sw_q  <= sw_s1;
    end

    // ---------------- SPI master ----------------
    reg        start, tx_wr, rx_rd, err_clr;
    reg  [7:0] tx_data;
    wire [7:0] rx_data;
    wire       tx_full, rx_empty, busy, done, error;
    wire [4:0] err;
    reg        cpol_q, cpha_q, slow_q, int_lb_q;
    wire       mosi_w;

    // SW15: feed MOSI straight back to MISO inside the FPGA
    wire miso_w = int_lb_q ? mosi_w : spi_miso;
    assign spi_mosi = mosi_w;

    spi_top u_spi (
        .clk(clk), .rst_n(rst_n),
        .start(start), .burst_len(N_BYTES),
        .div(slow_q ? DIV_SLOW : DIV_FAST),
        .cpol(cpol_q), .cpha(cpha_q), .timeout(TIMEOUT),
        .tx_wr(tx_wr), .tx_data(tx_data), .tx_full(tx_full),
        .rx_rd(rx_rd), .rx_data(rx_data), .rx_empty(rx_empty),
        .busy(busy), .done(done),
        .err_clr(err_clr), .tx_flush(1'b0), .rx_flush(1'b0),
        .err(err), .error(error),
        .sclk(spi_sclk), .mosi(mosi_w), .miso(miso_w), .cs_n(spi_cs_n));

    // ---------------- self-test sequencer ----------------
    localparam S_IDLE = 3'd0, S_FILL = 3'd1, S_GO = 3'd2,
               S_WAIT = 3'd3, S_READ = 3'd4;

    reg [2:0] state;
    reg [7:0] idx;           // byte index within the test
    reg [7:0] seed;          // changes every run so stale data can't pass
    reg       mismatch, pass, fail;
    reg [4:0] err_q;
    reg [7:0] first_rx;

    // test pattern: different for every byte and every run
    function [7:0] pattern;
        input [7:0] s, i;
        pattern = (i * 8'h3B) ^ (s + 8'hA5);
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            idx      <= 8'd0;
            seed     <= 8'd0;
            start    <= 1'b0;
            tx_wr    <= 1'b0;
            tx_data  <= 8'd0;
            rx_rd    <= 1'b0;
            err_clr  <= 1'b0;
            mismatch <= 1'b0;
            pass     <= 1'b0;
            fail     <= 1'b0;
            err_q    <= 5'd0;
            first_rx <= 8'd0;
            cpol_q   <= 1'b0;
            cpha_q   <= 1'b0;
            slow_q   <= 1'b0;
            int_lb_q <= 1'b0;
        end else begin
            start   <= 1'b0;
            tx_wr   <= 1'b0;
            rx_rd   <= 1'b0;
            err_clr <= 1'b0;
            case (state)
                S_IDLE: begin
                    // mode/speed follow the switches between tests
                    cpol_q   <= sw_q[1];
                    cpha_q   <= sw_q[0];
                    slow_q   <= sw_q[2];
                    int_lb_q <= sw_q[15];
                    if (go) begin
                        pass     <= 1'b0;
                        fail     <= 1'b0;
                        mismatch <= 1'b0;
                        err_clr  <= 1'b1;
                        idx      <= 8'd0;
                        seed     <= seed + 8'd1;
                        state    <= S_FILL;
                    end
                end
                S_FILL: begin                   // one TX write per clock
                    tx_wr   <= 1'b1;
                    tx_data <= pattern(seed, idx);
                    if (idx == N_BYTES - 1) begin
                        idx   <= 8'd0;
                        state <= S_GO;
                    end else
                        idx <= idx + 8'd1;
                end
                S_GO: begin                     // last tx_wr lands this cycle
                    start <= 1'b1;
                    state <= S_WAIT;
                end
                S_WAIT: if (done) state <= S_READ;
                S_READ: if (!rx_rd) begin
                    // rx_data shows the oldest byte before rx_rd; the pop
                    // happens a clock later, so compare every other cycle
                    if (idx == N_BYTES || rx_empty) begin   // all read, or short
                        err_q <= err;
                        // short = burst ended before all bytes came back
                        pass  <= (idx == N_BYTES) && !mismatch && !error;
                        fail  <= (idx != N_BYTES) ||  mismatch ||  error;
                        state <= S_IDLE;
                    end else begin
                        if (idx == 8'd0) first_rx <= rx_data;
                        if (rx_data != pattern(seed, idx)) mismatch <= 1'b1;
                        rx_rd <= 1'b1;
                        idx   <= idx + 8'd1;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

    assign led[0]    = (state != S_IDLE);
    assign led[1]    = pass;
    assign led[2]    = fail;
    assign led[7:3]  = err_q;
    assign led[15:8] = first_rx;
endmodule
