// Playlist sequencing: waits for the SD scan, starts track 0, advances on
// button press or end-of-track (wrapping), and coordinates the flush of the
// audio pipeline (FIFO clear + WAV parser restart) around every track
// start. `mute` holds the carrier deviation at zero whenever PCM isn't
// actually flowing (between tracks, during headers, SD errors).
module player_ctrl (
    input  wire       clk,
    input  wire       rst_n,
    // SD player
    input  wire       scan_done,
    input  wire [4:0] track_count,
    input  wire       playing,
    input  wire       eof,
    output reg  [3:0] track_index,
    output reg        track_start,   // pulse
    // audio pipeline
    input  wire       hdr_done,
    input  wire       fifo_empty,
    output reg        flush,         // pulse: FIFO clear + parser restart
    output wire       mute,
    // UI
    input  wire       next_req      // debounced "next track" press
);
    localparam [1:0] W_SCAN  = 2'd0,
                     T_START = 2'd1,
                     T_PLAY  = 2'd2;

    reg [1:0] st;
    reg       eof_seen;   // eof means the SD finished STREAMING the file;
                          // the FIFO still holds the tail — only advance
                          // once it has drained, or the track end is cut off

    assign mute = ~(playing & hdr_done) & ~eof_seen;   // keep playing the tail

    wire [4:0] nxt = {1'b0, track_index} + 5'd1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st          <= W_SCAN;
            track_index <= 0;
            track_start <= 1'b0;
            flush       <= 1'b0;
            eof_seen    <= 1'b0;
        end else begin
            track_start <= 1'b0;
            flush       <= 1'b0;
            case (st)
                W_SCAN: if (scan_done && track_count != 0) begin
                    track_index <= 0;
                    st          <= T_START;
                end
                T_START: begin
                    flush       <= 1'b1;
                    track_start <= 1'b1;
                    eof_seen    <= 1'b0;
                    st          <= T_PLAY;
                end
                T_PLAY: begin
                    if (eof) eof_seen <= 1'b1;
                    if (next_req || ((eof_seen | eof) && fifo_empty)) begin
                        track_index <= (nxt >= track_count) ? 4'd0 : nxt[3:0];
                        st          <= T_START;
                    end
                end
                default: st <= W_SCAN;
            endcase
        end
    end
endmodule
