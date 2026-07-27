// Pulls one 16-bit little-endian sample from the byte FIFO per pacer tick
// and presents it to fm_mod with an aligned tick. On underrun (fewer than
// 2 bytes buffered) the last sample is held — the carrier stays clean —
// and an underrun counter increments for observability.
module audio_feed (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               en,            // count underruns only while
                                             // actually playing (= ~mute)
    input  wire               tick,          // from sample_pacer
    input  wire [11:0]        fifo_count,
    output reg                fifo_rd,
    input  wire [7:0]         fifo_rdata,    // valid 1 cycle after fifo_rd
    output reg signed [15:0]  sample,
    output reg                sample_tick,   // to fm_mod (3 clks after tick)
    output reg  [15:0]        underruns
);
    localparam [2:0] S_IDLE = 3'd0,
                     S_RD_LO = 3'd1,
                     S_CAP_LO = 3'd2,
                     S_CAP_HI = 3'd3;

    reg [2:0] state;
    reg [7:0] lo;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= S_IDLE;
            fifo_rd     <= 1'b0;
            sample      <= 16'sd0;
            sample_tick <= 1'b0;
            underruns   <= 0;
            lo          <= 8'h0;
        end else begin
            fifo_rd     <= 1'b0;
            sample_tick <= 1'b0;
            case (state)
                S_IDLE: if (tick) begin
                    if (fifo_count >= 12'd2) begin
                        fifo_rd <= 1'b1;          // read low byte
                        state   <= S_RD_LO;
                    end else begin
                        if (en) underruns <= underruns + 1'b1;
                        sample_tick <= 1'b1;      // hold last sample
                    end
                end
                S_RD_LO: begin
                    fifo_rd <= 1'b1;              // read high byte
                    state   <= S_CAP_LO;
                end
                S_CAP_LO: begin
                    lo    <= fifo_rdata;
                    state <= S_CAP_HI;
                end
                S_CAP_HI: begin
                    sample      <= {fifo_rdata, lo};
                    sample_tick <= 1'b1;
                    state       <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
