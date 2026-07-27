// Debug UART channel: small byte FIFO in front of uart_tx, so tops can push
// short messages without caring about baud timing. Bytes pushed while full
// are dropped (debug channel must never stall the design).
module uart_dbg #(
    parameter CLK_HZ = 27_000_000,
    parameter BAUD   = 115_200,
    parameter DEPTH  = 64            // power of two
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       wr,
    input  wire [7:0] wdata,
    output wire       full,
    output wire       txd
);
    localparam AW = $clog2(DEPTH);

    (* ram_style = "block" *)          // BSRAM: relieves RAM16 placement
    reg [7:0]  mem [0:DEPTH-1];        // pressure in the full m7 design
    reg [AW:0] wptr, rptr;

    assign full  = (wptr - rptr) == DEPTH[AW:0];
    wire   empty = (wptr == rptr);

    wire       tx_ready;
    reg        tx_valid;
    reg  [7:0] tx_data;

    // memory write in its own sync-only block — an async reset in the
    // sensitivity list blocks RAM inference and explodes into FFs
    always @(posedge clk)
        if (wr && !full)
            mem[wptr[AW-1:0]] <= wdata;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wptr     <= 0;
            rptr     <= 0;
            tx_valid <= 1'b0;
            tx_data  <= 8'h0;
        end else begin
            if (wr && !full)
                wptr <= wptr + 1'b1;
            if (tx_valid && tx_ready) begin
                tx_valid <= 1'b0;
            end else if (!tx_valid && !empty && tx_ready) begin
                tx_data  <= mem[rptr[AW-1:0]];
                tx_valid <= 1'b1;
                rptr     <= rptr + 1'b1;
            end
        end
    end

    uart_tx #(
        .CLK_HZ (CLK_HZ),
        .BAUD   (BAUD)
    ) u_tx (
        .clk   (clk),
        .rst_n (rst_n),
        .data  (tx_data),
        .valid (tx_valid),
        .ready (tx_ready),
        .txd   (txd)
    );
endmodule
