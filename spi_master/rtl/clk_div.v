module clk_div (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    input  wire [7:0] div,        // SCLK = clk / (2*(div+1))
    output reg        sclk,
    output wire       rise_tick,  // high in the cycle before SCLK rises
    output wire       fall_tick   // high in the cycle before SCLK falls
);
    reg [7:0] cnt;
    wire tick = en && (cnt >= div);

    assign rise_tick = tick && !sclk;
    assign fall_tick = tick &&  sclk;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt  <= 8'd0;
            sclk <= 1'b0;
        end else if (!en) begin
            cnt  <= 8'd0;
            sclk <= 1'b0;         // idle low (mode 0)
        end else if (tick) begin
            cnt  <= 8'd0;
            sclk <= ~sclk;
        end else begin
            cnt <= cnt + 8'd1;
        end
    end
endmodule
