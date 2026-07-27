// Button debouncer for the Tang Nano 9K push buttons (idle high, press = low,
// external 10K pull-up to 1.8 V). 2-FF synchronizer + stable-time counter.
// `pressed` pulses one clk cycle on a debounced high->low transition.
module debounce #(
    parameter CLK_HZ    = 27_000_000,
    parameter STABLE_MS = 20
) (
    input  wire clk,
    input  wire rst_n,
    input  wire in,
    output reg  level,    // debounced level (1 = released, 0 = held)
    output reg  pressed   // 1-cycle pulse on press
);
    localparam integer CNT = (CLK_HZ / 1000) * STABLE_MS;

    reg [1:0]                 sync;
    reg [$clog2(CNT)-1:0]     cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync    <= 2'b11;
            level   <= 1'b1;
            pressed <= 1'b0;
            cnt     <= 0;
        end else begin
            sync    <= {sync[0], in};
            pressed <= 1'b0;
            if (sync[1] == level) begin
                cnt <= 0;
            end else if (cnt == CNT - 1) begin
                level   <= sync[1];
                cnt     <= 0;
                pressed <= level & ~sync[1];
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end
endmodule
