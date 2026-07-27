// WAV header parser for the canonical 44-byte PCM header the prep script
// writes (RIFF + fmt + data, no extra chunks). Skips the header, extracts
// the sample rate (bytes 24..27, little-endian), then passes PCM bytes
// through. `restart` re-arms it for the next track.
module wav_parser (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        restart,      // pulse on track change
    input  wire        inen,
    input  wire [7:0]  inbyte,
    output reg         pcm_en,
    output reg  [7:0]  pcm_byte,
    output reg  [19:0] sample_rate,  // Hz; 32000 default until parsed
    output reg         hdr_done
);
    reg [5:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt         <= 0;
            sample_rate <= 20'd32_000;
            hdr_done    <= 1'b0;
            pcm_en      <= 1'b0;
            pcm_byte    <= 8'h0;
        end else begin
            pcm_en <= 1'b0;
            if (restart) begin
                cnt         <= 0;
                hdr_done    <= 1'b0;
                sample_rate <= 20'd32_000;
            end else if (inen) begin
                if (cnt < 6'd44) begin
                    cnt <= cnt + 1'b1;
                    case (cnt)
                        6'd24: sample_rate[ 7:0]  <= inbyte;
                        6'd25: sample_rate[15:8]  <= inbyte;
                        6'd26: sample_rate[19:16] <= inbyte[3:0];
                        default: ;
                    endcase
                    if (cnt == 6'd43)
                        hdr_done <= 1'b1;
                end else begin
                    pcm_en   <= 1'b1;
                    pcm_byte <= inbyte;
                end
            end
        end
    end
endmodule
