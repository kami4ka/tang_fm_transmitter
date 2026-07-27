// m0_hello — bring-up rung 0: POR + LED heartbeat + UART banner + buttons.
// Proves: clock, reset, LEDs, both buttons (debounced), UART TX to the BL702.
//   make bit TOP=m0_hello && make load TOP=m0_hello
// Expect: LED0 blinks ~1.6 Hz, LED1/LED2 light while S1/S2 held, and
// "tang_fm m0 hello" on the USB serial port at 115200 every ~2.5 s.
module m0_hello (
    input  wire       clk,       // 27 MHz
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire       uart_txd,
    output wire [5:0] led        // active low
);
    wire rst_n;
    por u_por (.clk(clk), .rst_n(rst_n));

    // Heartbeat
    reg [24:0] hb;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) hb <= 0;
        else        hb <= hb + 1'b1;

    // Buttons
    wire s1_level, s2_level;
    debounce u_db1 (.clk(clk), .rst_n(rst_n), .in(btn_s1), .level(s1_level), .pressed());
    debounce u_db2 (.clk(clk), .rst_n(rst_n), .in(btn_s2), .level(s2_level), .pressed());

    assign led = ~{3'b000, ~s2_level, ~s1_level, hb[24]};

    // Banner every ~2.5 s (2^26 cycles at 27 MHz)
    localparam integer MSG_LEN = 18;
    localparam [8*MSG_LEN-1:0] MSG = "tang_fm m0 hello\r\n";

    reg [25:0] tick_cnt;
    reg [4:0]  msg_idx;
    reg        sending;

    wire       dbg_full;
    reg        dbg_wr;
    reg  [7:0] dbg_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick_cnt <= 0;
            msg_idx  <= 0;
            sending  <= 1'b0;
            dbg_wr   <= 1'b0;
            dbg_data <= 8'h0;
        end else begin
            tick_cnt <= tick_cnt + 1'b1;
            dbg_wr   <= 1'b0;
            if (!sending) begin
                if (tick_cnt == 0) begin
                    sending <= 1'b1;
                    msg_idx <= 0;
                end
            end else if (!dbg_full && !dbg_wr) begin
                dbg_data <= MSG[8*(MSG_LEN-1-msg_idx) +: 8];
                dbg_wr   <= 1'b1;
                if (msg_idx == MSG_LEN - 1)
                    sending <= 1'b0;
                else
                    msg_idx <= msg_idx + 1'b1;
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
