// m1_carrier — bring-up rung 1: PLL + DDS carrier, no modulation yet.
// Proves the two biggest risks: the 252 MHz rPLL config and fast-domain timing.
//   make bit TOP=m1_carrier && make load TOP=m1_carrier
// Expect: an FM radio "quiets" (full silence instead of hiss) on each preset;
// S2 steps through the 8 presets, preset index on LED1..LED3, LED0 heartbeat,
// "P<n>" over UART on every change. Optional: check exact frequency by RTL-SDR.
module m1_carrier (
    input  wire       clk,       // 27 MHz
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire       uart_txd,
    output wire [5:0] led,       // active low
    output wire       fm_out
);
    wire rst_n;
    por u_por (.clk(clk), .rst_n(rst_n));

    // --- 252 MHz DDS clock, reset released only after lock ---
    wire clk_dds, pll_lock;
    pll_dds u_pll (.clock_in(clk), .clock_out(clk_dds), .locked(pll_lock));

    wire      arst_n = rst_n & pll_lock;
    reg [1:0] dds_rs;
    always @(posedge clk_dds or negedge arst_n)
        if (!arst_n) dds_rs <= 2'b00;
        else         dds_rs <= {dds_rs[0], 1'b1};
    wire dds_rst_n = dds_rs[1];

    // --- preset selection on S2 ---
    wire s2_pressed;
    debounce u_db2 (.clk(clk), .rst_n(rst_n), .in(btn_s2), .level(), .pressed(s2_pressed));
    debounce u_db1 (.clk(clk), .rst_n(rst_n), .in(btn_s1), .level(), .pressed());

    reg [2:0] preset_idx;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)          preset_idx <= 3'd4;   // boot at 100.0 MHz
        else if (s2_pressed) preset_idx <= preset_idx + 3'd1;

    // --- modulator (muted: carrier only) + DDS ---
    wire [31:0] inc_bus;
    wire        inc_toggle;
    fm_mod u_mod (
        .clk         (clk),
        .rst_n       (rst_n),
        .preset_idx  (preset_idx),
        .sample      (16'sd0),
        .sample_tick (1'b0),
        .mute        (1'b1),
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

    // --- status: heartbeat + preset on LEDs, "P<n>" on UART ---
    reg [24:0] hb;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) hb <= 0;
        else        hb <= hb + 1'b1;

    assign led = ~{1'b0, pll_lock, preset_idx, hb[24]};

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
