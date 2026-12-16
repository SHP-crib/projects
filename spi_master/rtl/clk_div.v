// SCLK generator. SCLK idles at `cpol`. The first edge after `en` rises is
// the leading edge (rising for CPOL=0, falling for CPOL=1), the next one the
// trailing edge, and so on.
module clk_div (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    input  wire       cpol,       // SCLK idle level
    input  wire [7:0] div,        // SCLK = clk / (2*(div+1))
    output wire       sclk,
    output wire       lead_tick,  // high in the cycle before a leading edge
    output wire       trail_tick  // high in the cycle before a trailing edge
);
    reg [7:0] cnt;
    reg       phase;              // 0 = SCLK at idle level, 1 = active
    wire tick = en && (cnt >= div);

    assign sclk       = phase ^ cpol;
    assign lead_tick  = tick && !phase;
    assign trail_tick = tick &&  phase;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt   <= 8'd0;
            phase <= 1'b0;
        end else if (!en) begin
            cnt   <= 8'd0;
            phase <= 1'b0;        // back to idle level
        end else if (tick) begin
            cnt   <= 8'd0;
            phase <= ~phase;
        end else begin
            cnt <= cnt + 8'd1;
        end
    end
endmodule
