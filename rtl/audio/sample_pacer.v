// Sample-rate pacer: emits one `tick` pulse per audio sample period using a
// fractional accumulator, so any rate that divides unevenly into CLK_HZ is
// exact on average (e.g. 44100 Hz from 27 MHz). `rate` comes from the WAV
// header (or a constant in test tops) and may be 8000..48000.
module sample_pacer #(
    parameter CLK_HZ = 27_000_000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [19:0] rate,   // samples per second
    output reg         tick
);
    reg  [25:0] pace;
    wire [25:0] nxt = pace + {6'b0, rate};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pace <= 0;
            tick <= 1'b0;
        end else begin
            tick <= 1'b0;
            if (nxt >= CLK_HZ) begin
                pace <= nxt - CLK_HZ;
                tick <= 1'b1;
            end else begin
                pace <= nxt;
            end
        end
    end
endmodule
