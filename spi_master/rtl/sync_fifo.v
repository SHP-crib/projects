module sync_fifo #(
    parameter WIDTH = 8,
    parameter AW    = 4                  // depth = 2**AW = 16
)(
    input  wire             clk,
    input  wire             rst_n,
    input  wire             flush,       // empties the FIFO, wins over wr_en/rd_en
    input  wire             wr_en,
    input  wire [WIDTH-1:0] wr_data,
    input  wire             rd_en,
    output wire [WIDTH-1:0] rd_data,     // oldest word, visible before rd_en
    output wire             full,
    output wire             empty
);
    reg [WIDTH-1:0] mem [0:(1<<AW)-1];
    reg [AW:0] wr_ptr, rd_ptr;           // one extra bit tells full from empty

    assign empty = (wr_ptr == rd_ptr);
    assign full  = (wr_ptr[AW] != rd_ptr[AW]) &&
                   (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);
    assign rd_data = mem[rd_ptr[AW-1:0]];

    wire do_wr = wr_en && !full;         // write when full is ignored
    wire do_rd = rd_en && !empty;        // read when empty is ignored

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
        end else if (flush) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
        end else begin
            if (do_wr) wr_ptr <= wr_ptr + 1'b1;
            if (do_rd) rd_ptr <= rd_ptr + 1'b1;
        end
    end

    always @(posedge clk)
        if (do_wr && !flush) mem[wr_ptr[AW-1:0]] <= wr_data;
endmodule
