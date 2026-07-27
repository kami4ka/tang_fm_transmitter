// m3_lcd_text — bring-up rung 3: LCD text pipeline with dummy player state.
//   make bit TOP=m3_lcd_text && make load TOP=m3_lcd_text
// Expect on the 1.14" ST7789: title, "FM 100.0 MHZ", "TRACK 01/05" and a
// dummy track name. S2 steps the frequency line through all 8 presets,
// S1 steps the track number 1..5 (name row switches after ~1 s "scan").
// LED0 heartbeat, LED1 lcd init done, LED2 render busy (flickers on redraw).
module m3_lcd_text (
    input  wire       clk,       // 27 MHz
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire [5:0] led,       // active low
    output wire       lcd_clk,
    output wire       lcd_data,
    output wire       lcd_rs,
    output wire       lcd_cs,
    output wire       lcd_resetn
);
    wire rst_n;
    por u_por (.clk(clk), .rst_n(rst_n));

    // --- dummy player state ---
    wire s1_pressed, s2_pressed;
    debounce u_db1 (.clk(clk), .rst_n(rst_n), .in(btn_s1), .level(), .pressed(s1_pressed));
    debounce u_db2 (.clk(clk), .rst_n(rst_n), .in(btn_s2), .level(), .pressed(s2_pressed));

    reg [2:0]  preset_idx;
    reg [3:0]  track_index;
    reg [26:0] boot_cnt;
    wire       scan_done = boot_cnt[26];   // "scan" finishes after ~2.5 s

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            preset_idx  <= 3'd4;
            track_index <= 0;
            boot_cnt    <= 0;
        end else begin
            if (!scan_done) boot_cnt <= boot_cnt + 1'b1;
            if (s2_pressed) preset_idx <= preset_idx + 3'd1;
            if (s1_pressed) track_index <= (track_index == 4'd4) ? 4'd0 : track_index + 4'd1;
        end
    end

    // dummy 12-char name, per-track letter so switching is visible
    localparam [8*12-1:0] NSTR = "DEMO?TRK.WAV";
    wire [7:0] name_raddr;
    wire [7:0] noff = name_raddr - ({1'b0, track_index, 3'b0} + {2'b0, track_index, 2'b0});
    reg  [7:0] name_rdata;
    always @(*) begin
        name_rdata = NSTR[8*(11-noff[3:0]) +: 8];
        if (noff[3:0] == 4'd4) name_rdata = "1" + {4'b0, track_index};
    end

    // --- LCD pipeline ---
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
        .track_count  (5'd5),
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

    reg [24:0] hb;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) hb <= 0;
        else        hb <= hb + 1'b1;

    assign led = ~{3'b000, render_busy, init_done, hb[24]};
endmodule
