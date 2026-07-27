// Screen content owner: rewrites the text renderer's character RAM whenever
// the player state changes, then kicks a frame render. Layout (15x8 chars,
// glyphs 16x16 px):
//   row 0: "TANG FM RADIO"
//   row 2: "FM 100.0 MHZ"      (preset string table)
//   row 4: "TRACK 01/02"       (track_index+1 / track_count, decimal)
//   row 6: 12-char 8.3 track name from the SD playlist
// The playlist name RAM read port is owned by this module (name_raddr).
module ui_ctrl (
    input  wire       clk,
    input  wire       rst_n,
    // player state
    input  wire [2:0] preset_idx,
    input  wire [3:0] track_index,
    input  wire [4:0] track_count,
    input  wire       scan_done,
    // playlist names
    output wire [7:0] name_raddr,
    input  wire [7:0] name_rdata,
    // renderer
    output reg        wen,
    output reg  [6:0] waddr,
    output reg  [7:0] wdata,
    output reg        render_start,
    input  wire       render_busy,
    input  wire       lcd_ready       // lcd init done
);
    // 12-char preset strings
    function [7:0] preset_str(input [2:0] p, input [3:0] c);
        reg [8*12-1:0] s;
        begin
            case (p)
                3'd0: s = "FM  88.0 MHZ";
                3'd1: s = "FM  90.0 MHZ";
                3'd2: s = "FM  94.0 MHZ";
                3'd3: s = "FM  98.0 MHZ";
                3'd4: s = "FM 100.0 MHZ";
                3'd5: s = "FM 103.5 MHZ";
                3'd6: s = "FM 106.0 MHZ";
                3'd7: s = "FM 107.9 MHZ";
            endcase
            preset_str = s[8*(11-c) +: 8];
        end
    endfunction

    localparam [8*13-1:0] TITLE = "TANG FM RADIO";

    // decimal digits for track x/y (values 1..16)
    wire [4:0] tnum = {1'b0, track_index} + 5'd1;
    wire [7:0] t_tens = (tnum >= 5'd10) ? "1" : " ";
    wire [7:0] t_ones = "0" + {3'b0, (tnum >= 5'd10) ? tnum - 5'd10 : tnum};
    wire [7:0] c_tens = (track_count >= 5'd10) ? "1" : "0";
    wire [7:0] c_ones = "0" + {3'b0, (track_count >= 5'd10) ? track_count - 5'd10 : track_count};

    // change detection
    reg [2:0] pidx_r;
    reg [3:0] tidx_r;
    reg [4:0] tcnt_r;
    reg       scan_r;
    wire dirty = (pidx_r != preset_idx) || (tidx_r != track_index) ||
                 (tcnt_r != track_count) || (scan_r != scan_done);

    // writer FSM: walk all 120 cells, then request a render
    localparam [1:0] S_IDLE  = 2'd0,
                     S_WRITE = 2'd1,
                     S_KICK  = 2'd2;
    reg [1:0] st;
    reg [6:0] pos;
    reg       pending;

    wire [3:0] col = (pos >= 7'd105) ? pos - 7'd105 :
                     (pos >= 7'd90 ) ? pos - 7'd90  :
                     (pos >= 7'd75 ) ? pos - 7'd75  :
                     (pos >= 7'd60 ) ? pos - 7'd60  :
                     (pos >= 7'd45 ) ? pos - 7'd45  :
                     (pos >= 7'd30 ) ? pos - 7'd30  :
                     (pos >= 7'd15 ) ? pos - 7'd15  : pos[3:0];
    wire [2:0] row = (pos >= 7'd105) ? 3'd7 :
                     (pos >= 7'd90 ) ? 3'd6 :
                     (pos >= 7'd75 ) ? 3'd5 :
                     (pos >= 7'd60 ) ? 3'd4 :
                     (pos >= 7'd45 ) ? 3'd3 :
                     (pos >= 7'd30 ) ? 3'd2 :
                     (pos >= 7'd15 ) ? 3'd1 : 3'd0;

    // name RAM prefetch: addr = track*12 + col (valid while row==6, col<12)
    assign name_raddr = {1'b0, track_index, 3'b0} + {2'b0, track_index, 2'b0}
                        + {4'b0, col};

    reg [7:0] ch;
    always @(*) begin
        ch = " ";
        case (row)
            3'd0: if (col < 4'd13) ch = TITLE[8*(12-col) +: 8];
            3'd2: if (col < 4'd12) ch = preset_str(preset_idx, col);
            3'd4: case (col)
                      4'd0: ch = "T";
                      4'd1: ch = "R";
                      4'd2: ch = "A";
                      4'd3: ch = "C";
                      4'd4: ch = "K";
                      4'd6: ch = t_tens;
                      4'd7: ch = t_ones;
                      4'd8: ch = "/";
                      4'd9: ch = c_tens;
                      4'd10: ch = c_ones;
                      default: ch = " ";
                  endcase
            3'd6: if (col < 4'd12)
                      ch = scan_done ? name_rdata : " ";
            default: ch = " ";
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st           <= S_IDLE;
            pos          <= 0;
            wen          <= 1'b0;
            waddr        <= 0;
            wdata        <= 8'h0;
            render_start <= 1'b0;
            pending      <= 1'b1;    // draw the initial screen
            pidx_r       <= 3'd4;
            tidx_r       <= 0;
            tcnt_r       <= 0;
            scan_r       <= 1'b0;
        end else begin
            wen          <= 1'b0;
            render_start <= 1'b0;
            if (dirty) begin
                pidx_r  <= preset_idx;
                tidx_r  <= track_index;
                tcnt_r  <= track_count;
                scan_r  <= scan_done;
                pending <= 1'b1;
            end
            case (st)
                S_IDLE: if (pending && lcd_ready && !render_busy) begin
                    pos     <= 0;
                    st      <= S_WRITE;
                    pending <= 1'b0;
                end
                S_WRITE: begin
                    wen   <= 1'b1;
                    waddr <= pos;
                    wdata <= ch;
                    if (pos == 7'd119) st <= S_KICK;
                    else               pos <= pos + 1'b1;
                end
                S_KICK: begin
                    render_start <= 1'b1;
                    st           <= S_IDLE;
                end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
