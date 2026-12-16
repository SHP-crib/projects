// Burst controller: keeps CS low for burst_len bytes. div, cpol and cpha
// are sampled on start and held until the burst ends.
// If the burst stalls (TX FIFO empty or RX FIFO full) for `timeout` clock
// cycles, the burst is aborted: CS is released after the normal hold time,
// and `done` pulses. timeout = 0 disables. `timed_out` is high in the cycle
// before that `done` pulse, so a register fed by it is valid together with done.
module spi_fsm (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire [7:0]  burst_len,    // 1 to 255
    input  wire [7:0]  div,
    input  wire        cpol,
    input  wire        cpha,
    input  wire [15:0] timeout,      // stall limit in clk cycles, 0 = off
    input  wire        tx_empty,
    input  wire        rx_full,
    input  wire        byte_done,    // from spi_shift
    output wire        byte_start,   // to spi_shift, also pops TX FIFO
    output reg  [7:0]  div_q,        // divider held for the whole burst
    output reg         cpol_q,       // SPI mode held for the whole burst
    output reg         cpha_q,
    output reg         cs_n,
    output wire        busy,
    output reg         done,
    output wire        timed_out     // one-cycle pulse, cycle before done
);
    localparam IDLE = 3'd0, SETUP = 3'd1, LOAD = 3'd2,
               XFER = 3'd3, HOLD  = 3'd4;

    reg [2:0]  state;
    reg [7:0]  bytes_left, wait_cnt;
    reg [15:0] tmo_q, stall_cnt;
    reg        abort;                // burst is ending because of a timeout

    assign busy       = (state != IDLE);
    assign byte_start = (state == LOAD) && !tx_empty && !rx_full;
    assign timed_out  = (state == HOLD) && (wait_cnt == 0) && abort;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            cs_n       <= 1'b1;
            done       <= 1'b0;
            div_q      <= 8'd0;
            cpol_q     <= 1'b0;
            cpha_q     <= 1'b0;
            bytes_left <= 8'd0;
            wait_cnt   <= 8'd0;
            tmo_q      <= 16'd0;
            stall_cnt  <= 16'd0;
            abort      <= 1'b0;
        end else begin
            done      <= 1'b0;
            case (state)
                IDLE: if (start && burst_len != 0) begin
                    bytes_left <= burst_len;
                    div_q      <= div;
                    cpol_q     <= cpol;
                    cpha_q     <= cpha;
                    tmo_q      <= timeout;
                    wait_cnt   <= div;
                    stall_cnt  <= 16'd0;
                    abort      <= 1'b0;
                    cs_n       <= 1'b0;
                    state      <= SETUP;
                end
                SETUP: if (wait_cnt == 0) state <= LOAD;     // CS setup time
                       else wait_cnt <= wait_cnt - 8'd1;
                LOAD: if (byte_start) begin
                    stall_cnt <= 16'd0;
                    state     <= XFER;
                end else if (tmo_q != 0 && stall_cnt == tmo_q - 16'd1) begin
                    abort    <= 1'b1;                        // give up
                    wait_cnt <= div_q;
                    state    <= HOLD;
                end else
                    stall_cnt <= stall_cnt + 16'd1;          // stalled
                XFER: if (byte_done) begin
                    bytes_left <= bytes_left - 8'd1;
                    if (bytes_left == 8'd1) begin
                        wait_cnt <= div_q;
                        state    <= HOLD;
                    end else
                        state <= LOAD;
                end
                HOLD: if (wait_cnt == 0) begin               // CS hold time
                    cs_n      <= 1'b1;
                    done      <= 1'b1;
                    abort     <= 1'b0;
                    state     <= IDLE;
                end else
                    wait_cnt <= wait_cnt - 8'd1;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
