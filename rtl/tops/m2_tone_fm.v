// m2_tone_fm — bring-up rung 2: full FM modulation path with a 1 kHz sine.
// Proves: sample pacing, deviation scaling (+-75 kHz), increment CDC.
//   make bit TOP=m2_tone_fm && make load TOP=m2_tone_fm
// Expect: a clean 1 kHz tone on an FM radio at the selected preset.
// S2 cycles presets (LED1..3 = index), S1 toggles mute, LED0 heartbeat.
module m2_tone_fm (
    input  wire       clk,       // 27 MHz
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire       uart_txd,
    output wire [5:0] led,       // active low
    output wire       fm_out
);
    localparam [19:0] SAMPLE_RATE = 20'd32_000;

    wire rst_n;
    por u_por (.clk(clk), .rst_n(rst_n));

    wire clk_dds, pll_lock;
    pll_dds u_pll (.clock_in(clk), .clock_out(clk_dds), .locked(pll_lock));

    wire      arst_n = rst_n & pll_lock;
    reg [1:0] dds_rs;
    always @(posedge clk_dds or negedge arst_n)
        if (!arst_n) dds_rs <= 2'b00;
        else         dds_rs <= {dds_rs[0], 1'b1};
    wire dds_rst_n = dds_rs[1];

    // --- buttons: S2 = preset, S1 = mute toggle ---
    wire s1_pressed, s2_pressed;
    debounce u_db1 (.clk(clk), .rst_n(rst_n), .in(btn_s1), .level(), .pressed(s1_pressed));
    debounce u_db2 (.clk(clk), .rst_n(rst_n), .in(btn_s2), .level(), .pressed(s2_pressed));

    reg [2:0] preset_idx;
    reg       mute;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            preset_idx <= 3'd4;   // 100.0 MHz
            mute       <= 1'b0;
        end else begin
            if (s2_pressed) preset_idx <= preset_idx + 3'd1;
            if (s1_pressed) mute       <= ~mute;
        end
    end

    // --- 1 kHz tone at 32 kS/s: 32 samples/period, table stride 2 ---
    wire tick;
    sample_pacer u_pace (.clk(clk), .rst_n(rst_n), .rate(SAMPLE_RATE), .tick(tick));

    reg [5:0] tone_idx;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)     tone_idx <= 6'd0;
        else if (tick)  tone_idx <= tone_idx + 6'd2;

    wire signed [15:0] sample;
    tone_rom u_rom (.idx(tone_idx), .sample(sample));

    // --- FM path ---
    wire [31:0] inc_bus;
    wire        inc_toggle;
    fm_mod u_mod (
        .clk         (clk),
        .rst_n       (rst_n),
        .preset_idx  (preset_idx),
        .sample      (sample),
        .sample_tick (tick),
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

    // --- status ---
    reg [24:0] hb;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) hb <= 0;
        else        hb <= hb + 1'b1;

    assign led = ~{mute, pll_lock, preset_idx, hb[24]};

    // UART: "P<n>" on preset change (same shape as m1)
    reg  [2:0] pidx_r;
    reg  [1:0] msg_idx;
    reg        sending;
    reg        dbg_wr;
    reg  [7:0] dbg_data;
    wire       dbg_full;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pidx_r   <= 3'd4;
            msg_idx  <= 0;
            sending  <= 1'b0;
            dbg_wr   <= 1'b0;
            dbg_data <= 8'h0;
        end else begin
            pidx_r <= preset_idx;
            dbg_wr <= 1'b0;
            if (!sending) begin
                if (pidx_r != preset_idx) begin
                    sending <= 1'b1;
                    msg_idx <= 0;
                end
            end else if (!dbg_full && !dbg_wr) begin
                case (msg_idx)
                    2'd0: dbg_data <= "P";
                    2'd1: dbg_data <= "0" + preset_idx;
                    2'd2: dbg_data <= "\r";
                    2'd3: dbg_data <= "\n";
                endcase
                dbg_wr <= 1'b1;
                if (msg_idx == 2'd3) sending <= 1'b0;
                else                 msg_idx <= msg_idx + 1'b1;
            end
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
