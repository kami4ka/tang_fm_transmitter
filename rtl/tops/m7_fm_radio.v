// m7_fm_radio — the full radio: SD playlist -> WAV -> FIFO -> FM transmitter
// with the ST7789 screen showing frequency, track number and track name.
//   make bit TOP=m7_fm_radio && make load TOP=m7_fm_radio   (or make flash)
// Controls: S1 = next track (auto-advance + wrap at end of track),
//           S2 = next FM frequency preset (takes effect immediately).
// Antenna: ~75 cm wire on pin 29 (header J5 pos 9) via ~100 ohm series R.
// UART @115200: "T<n>"/"P<n>" events + status line every ~2.5 s.
// LEDs: 0 heartbeat, 1 scan_done, 2 playing, 3 sticky-underrun,
//       4..5 track index low bits.
module m7_fm_radio (
    input  wire       clk,       // 27 MHz
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire       uart_txd,
    output wire [5:0] led,       // active low
    output wire       sd_sclk,
    output wire       sd_mosi,
    output wire       sd_cs_n,
    input  wire       sd_miso,
    output wire       lcd_clk,
    output wire       lcd_data,
    output wire       lcd_rs,
    output wire       lcd_cs,
    output wire       lcd_resetn,
    output wire       fm_out
);
    wire rst_n;
    por u_por (.clk(clk), .rst_n(rst_n));

    // --- fast clock domain ---
    wire clk_dds, pll_lock;
    pll_dds u_pll (.clock_in(clk), .clock_out(clk_dds), .locked(pll_lock));

    wire      arst_n = rst_n & pll_lock;
    reg [1:0] dds_rs;
    always @(posedge clk_dds or negedge arst_n)
        if (!arst_n) dds_rs <= 2'b00;
        else         dds_rs <= {dds_rs[0], 1'b1};
    wire dds_rst_n = dds_rs[1];

    // --- buttons ---
    wire s1_pressed, s2_pressed;
    debounce u_db1 (.clk(clk), .rst_n(rst_n), .in(btn_s1), .level(), .pressed(s1_pressed));
    debounce u_db2 (.clk(clk), .rst_n(rst_n), .in(btn_s2), .level(), .pressed(s2_pressed));

    reg [2:0] preset_idx;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)          preset_idx <= 3'd4;   // 100.0 MHz
        else if (s2_pressed) preset_idx <= preset_idx + 3'd1;

    // --- SD playlist player ---
    wire        scan_done, playing, eof, outen;
    wire [4:0]  track_count;
    wire [7:0]  outbyte;
    wire [3:0]  track_index;
    wire        track_start, flush;
    wire        sector_allow;
    wire [7:0]  name_raddr;
    wire [7:0]  name_rdata;

    sd_wav_player u_sd (
        .rstn            (rst_n),
        .clk             (clk),
        .spi_ssn         (sd_cs_n),
        .spi_sck         (sd_sclk),
        .spi_mosi        (sd_mosi),
        .spi_miso        (sd_miso),
        .card_type       (),
        .card_stat       (),
        .filesystem_type (),
        .filesystem_stat (),
        .scan_done       (scan_done),
        .track_count     (track_count),
        .track_index     (track_index),
        .track_start     (track_start),
        .playing         (playing),
        .eof             (eof),
        .sector_allow    (sector_allow),
        .outen           (outen),
        .outbyte         (outbyte),
        .name_raddr      (name_raddr),
        .name_rdata      (name_rdata)
    );

    // --- audio pipeline ---
    wire        pcm_en, hdr_done;
    wire [7:0]  pcm_byte;
    wire [19:0] sample_rate;

    wav_parser u_wav (
        .clk         (clk),
        .rst_n       (rst_n),
        .restart     (flush),
        .inen        (outen),
        .inbyte      (outbyte),
        .pcm_en      (pcm_en),
        .pcm_byte    (pcm_byte),
        .sample_rate (sample_rate),
        .hdr_done    (hdr_done)
    );

    wire        fifo_rd, fifo_empty;
    wire [7:0]  fifo_rdata;
    wire [11:0] fifo_count;

    audio_fifo u_fifo (
        .clk          (clk),
        .rst_n        (rst_n),
        .clear        (flush),
        .wr           (pcm_en),
        .wdata        (pcm_byte),
        .rd           (fifo_rd),
        .rdata        (fifo_rdata),
        .count        (fifo_count),
        .empty        (fifo_empty),
        .sector_allow (sector_allow)
    );

    wire tick;
    sample_pacer u_pace (.clk(clk), .rst_n(rst_n), .rate(sample_rate), .tick(tick));

    wire signed [15:0] sample;
    wire               sample_tick;
    wire [15:0]        underruns;

    audio_feed u_feed (
        .clk         (clk),
        .rst_n       (rst_n),
        .en          (~mute),
        .tick        (tick),
        .fifo_count  (fifo_count),
        .fifo_rd     (fifo_rd),
        .fifo_rdata  (fifo_rdata),
        .sample      (sample),
        .sample_tick (sample_tick),
        .underruns   (underruns)
    );

    // --- control ---
    wire mute;
    player_ctrl u_ctrl (
        .clk         (clk),
        .rst_n       (rst_n),
        .scan_done   (scan_done),
        .track_count (track_count),
        .playing     (playing),
        .eof         (eof),
        .track_index (track_index),
        .track_start (track_start),
        .hdr_done    (hdr_done),
        .fifo_empty  (fifo_empty),
        .flush       (flush),
        .mute        (mute),
        .next_req    (s1_pressed)
    );

    // --- FM ---
    wire [31:0] inc_bus;
    wire        inc_toggle;
    fm_mod u_mod (
        .clk         (clk),
        .rst_n       (rst_n),
        .preset_idx  (preset_idx),
        .sample      (sample),
        .sample_tick (sample_tick),
        .mute        (mute),
        .inc_bus     (inc_bus),
        .inc_toggle  (inc_toggle)
    );

    dds_core u_dds (
        .clk        (clk_dds),
        .rst_n      (dds_rst_n),
        .inc_toggle (inc_toggle),
        .inc_bus    (inc_bus),
        .fm_out     (fm_out)
    );

    // --- LCD UI ---
    wire        wen, render_start, render_busy;
    wire [6:0]  waddr;
    wire [7:0]  wdata;
    wire [15:0] pixel_data;
    wire        pixel_valid, pixel_ready;
    wire        init_done, frame_active;

    ui_ctrl u_ui (
        .clk          (clk),
        .rst_n        (rst_n),
        .preset_idx   (preset_idx),
        .track_index  (track_index),
        .track_count  (track_count),
        .scan_done    (scan_done),
        .name_raddr   (name_raddr),
        .name_rdata   (name_rdata),
        .wen          (wen),
        .waddr        (waddr),
        .wdata        (wdata),
        .render_start (render_start),
        .render_busy  (render_busy),
        .lcd_ready    (init_done & ~frame_active)
    );

    text_renderer u_rend (
        .clk         (clk),
        .rst_n       (rst_n),
        .wen         (wen),
        .waddr       (waddr),
        .wdata       (wdata),
        .start       (render_start),
        .busy        (render_busy),
        .pixel_data  (pixel_data),
        .pixel_valid (pixel_valid),
        .pixel_ready (pixel_ready)
    );

    lcd_controller u_lcd (
        .clk          (clk),
        .rst_n        (rst_n),
        .pixel_data   (pixel_data),
        .pixel_valid  (pixel_valid),
        .pixel_ready  (pixel_ready),
        .frame_start  (render_start),
        .frame_active (frame_active),
        .init_done    (init_done),
        .lcd_clk      (lcd_clk),
        .lcd_cs       (lcd_cs),
        .lcd_rs       (lcd_rs),
        .lcd_data     (lcd_data),
        .lcd_resetn   (lcd_resetn)
    );

    // --- status LEDs ---
    reg [24:0] hb;
    reg        underrun_sticky;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hb <= 0;
            underrun_sticky <= 1'b0;
        end else begin
            hb <= hb + 1'b1;
            if (underruns != 0 && playing) underrun_sticky <= 1'b1;
        end
    end

    assign led = ~{track_index[1:0], underrun_sticky, playing, scan_done, hb[24]};

    // --- UART: events + periodic status (playlist names live on the LCD) ---
    function [7:0] hexch(input [3:0] v);
        hexch = (v < 10) ? ("0" + {4'b0, v}) : ("a" + {4'b0, v} - 8'd10);
    endfunction

    localparam [1:0] R_IDLE   = 2'd0,
                     R_EVENT  = 2'd1,
                     R_STATUS = 2'd2;

    reg [1:0]  rstate;
    reg [24:0] tick_cnt;
    reg [4:0]  sidx;
    reg [7:0]  ev_char;
    reg [3:0]  ev_val;
    reg [3:0]  tidx_r;
    reg [2:0]  pidx_r;
    reg        dbg_wr;
    reg [7:0]  dbg_data;
    wire       dbg_full;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rstate   <= R_IDLE;
            tick_cnt <= 0;
            sidx     <= 0;
            ev_char  <= "T";
            ev_val   <= 0;
            tidx_r   <= 0;
            pidx_r   <= 3'd4;
            dbg_wr   <= 1'b0;
            dbg_data <= 8'h0;
        end else begin
            dbg_wr   <= 1'b0;
            tick_cnt <= tick_cnt + 1'b1;
            case (rstate)
                R_IDLE: begin
                    if (tidx_r != track_index) begin
                        tidx_r  <= track_index;
                        ev_char <= "T";
                        ev_val  <= track_index;
                        sidx    <= 0;
                        rstate  <= R_EVENT;
                    end else if (pidx_r != preset_idx) begin
                        pidx_r  <= preset_idx;
                        ev_char <= "P";
                        ev_val  <= {1'b0, preset_idx};
                        sidx    <= 0;
                        rstate  <= R_EVENT;
                    end else if (tick_cnt == 0) begin
                        sidx   <= 0;
                        rstate <= R_STATUS;
                    end
                end
                R_EVENT: if (!dbg_full && !dbg_wr) begin
                    case (sidx)
                        5'd0: dbg_data <= ev_char;
                        5'd1: dbg_data <= hexch(ev_val);
                        5'd2: dbg_data <= "\r";
                        5'd3: dbg_data <= "\n";
                        default: dbg_data <= "\n";
                    endcase
                    dbg_wr <= 1'b1;
                    if (sidx == 5'd3) rstate <= R_IDLE;
                    else              sidx   <= sidx + 1'b1;
                end
                R_STATUS: if (!dbg_full && !dbg_wr) begin
                    case (sidx)
                        5'd0 : dbg_data <= "T";
                        5'd1 : dbg_data <= hexch(track_index);
                        5'd2 : dbg_data <= " ";
                        5'd3 : dbg_data <= "P";
                        5'd4 : dbg_data <= hexch({1'b0, preset_idx});
                        5'd5 : dbg_data <= " ";
                        5'd6 : dbg_data <= "U";
                        5'd7 : dbg_data <= hexch(underruns[15:12]);
                        5'd8 : dbg_data <= hexch(underruns[11:8]);
                        5'd9 : dbg_data <= hexch(underruns[7:4]);
                        5'd10: dbg_data <= hexch(underruns[3:0]);
                        5'd11: dbg_data <= "\r";
                        5'd12: dbg_data <= "\n";
                        default: dbg_data <= "\n";
                    endcase
                    dbg_wr <= 1'b1;
                    if (sidx == 5'd12) rstate <= R_IDLE;
                    else               sidx   <= sidx + 1'b1;
                end
                default: rstate <= R_IDLE;
            endcase
        end
    end

    uart_dbg u_dbg (
        .clk   (clk),
        .rst_n (rst_n),
        .wr    (dbg_wr),
        .wdata (dbg_data),
        .full  (dbg_full),
        .txd   (uart_txd)
    );
endmodule
