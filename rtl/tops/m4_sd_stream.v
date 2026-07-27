// m4_sd_stream — bring-up rung 4: SD card init + sector read, no FAT yet.
// Drives the dual-rate-modified vendor sector reader directly: initializes
// the card at 264.7 kHz SPI, then reads sector 0 (MBR/boot sector) at
// 3.375 MHz. Proves the whole SD-init risk before any FAT work.
// (The vendor sd_spi_file_reader is NOT used: its sector_content[0:511]
// async-read array needs ~9.7k LUT4s — more than the GW1N-9 has. The m6
// playlist module replaces that array with fixed-offset capture registers.)
//   make bit TOP=m4_sd_stream && make load TOP=m4_sd_stream
// With any SD card inserted, expect on UART: a status line every ~1.2 s
// ("c<card_stat> t<type> d<done_cnt> n<bytes hex>") and, once, a 64-byte hex
// dump of sector 0. A valid card ends the status line progression at c8/c9
// and the dump's bytes 0x1FE/0x1FF (visible via n counter = 200) are 55 aa
// — check the first 64 bytes show a plausible MBR/DBR (e.g. EB or 33/FA...).
// S1 re-reads sector 0. LEDs: LED0 heartbeat, LED1..4 = card_stat, LED5 = done.
module m4_sd_stream (
    input  wire       clk,       // 27 MHz
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire       uart_txd,
    output wire [5:0] led,       // active low
    output wire       sd_sclk,
    output wire       sd_mosi,
    output wire       sd_cs_n,
    input  wire       sd_miso
);
    wire rst_n;
    por u_por (.clk(clk), .rst_n(rst_n));

    // --- sector reader: fetch sector 0 once card is up (and on S1) ---
    wire [1:0] card_type;
    wire [3:0] card_stat;
    wire       rd_done;
    wire       rvalid;
    wire [8:0] raddr;
    wire [7:0] rdata;

    localparam [3:0] CS_IDLE = 4'd8;   // sector reader's IDLE cardstate

    reg  start;
    reg  fetched;
    wire s1_pressed;
    debounce u_db1 (.clk(clk), .rst_n(rst_n), .in(btn_s1), .level(), .pressed(s1_pressed));
    debounce u_db2 (.clk(clk), .rst_n(rst_n), .in(btn_s2), .level(), .pressed());

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start   <= 1'b0;
            fetched <= 1'b0;
        end else begin
            if (s1_pressed) fetched <= 1'b0;
            if (rd_done)    begin start <= 1'b0; fetched <= 1'b1; end
            else if (!fetched && card_stat == CS_IDLE) start <= 1'b1;
        end
    end

    sd_spi_sector_reader #(
        .SPI_CLK_DIV      (50),
        .SPI_CLK_DIV_FAST (3)
    ) u_sd (
        .rstn      (rst_n),
        .clk       (clk),
        .spi_ssn   (sd_cs_n),
        .spi_sck   (sd_sclk),
        .spi_mosi  (sd_mosi),
        .spi_miso  (sd_miso),
        .card_type (card_type),
        .card_stat (card_stat),
        .start     (start),
        .sector_no (32'd0),
        .done      (rd_done),
        .rvalid    (rvalid),
        .raddr     (raddr),
        .rdata     (rdata)
    );

    // --- capture first 64 bytes, count all, remember 55AA check ---
    reg [7:0]  dump [0:63];
    reg        have64;
    reg [31:0] byte_cnt;
    reg [7:0]  done_cnt;

    // memory write kept in a sync-only block (RAM inference)
    always @(posedge clk)
        if (rvalid && raddr < 9'd64)
            dump[raddr[5:0]] <= rdata;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            have64   <= 1'b0;
            byte_cnt <= 0;
            done_cnt <= 0;
        end else begin
            if (rvalid) begin
                byte_cnt <= byte_cnt + 1'b1;
                if (raddr == 9'd63) have64 <= 1'b1;
            end
            if (rd_done) done_cnt <= done_cnt + 1'b1;
            if (s1_pressed) have64 <= 1'b0;
        end
    end

    // --- heartbeat + LEDs ---
    reg [24:0] hb;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) hb <= 0;
        else        hb <= hb + 1'b1;

    assign led = ~{fetched, card_stat, hb[24]};

    // --- UART reporter ---
    function [7:0] hexch(input [3:0] v);
        hexch = (v < 10) ? ("0" + {4'b0, v}) : ("a" + {4'b0, v} - 8'd10);
    endfunction

    localparam [1:0] R_IDLE   = 2'd0,
                     R_STATUS = 2'd1,
                     R_DUMP   = 2'd2;

    reg [1:0]  rstate;
    reg [24:0] tick_cnt;
    reg [4:0]  sidx;
    reg [5:0]  didx;
    reg [1:0]  dsub;
    reg        dumped;
    reg        dbg_wr;
    reg [7:0]  dbg_data;
    wire       dbg_full;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rstate   <= R_IDLE;
            tick_cnt <= 0;
            sidx     <= 0;
            didx     <= 0;
            dsub     <= 0;
            dumped   <= 1'b0;
            dbg_wr   <= 1'b0;
            dbg_data <= 8'h0;
        end else begin
            tick_cnt <= tick_cnt + 1'b1;
            dbg_wr   <= 1'b0;
            if (s1_pressed) dumped <= 1'b0;
            case (rstate)
                R_IDLE: begin
                    if (have64 && !dumped) begin
                        rstate <= R_DUMP;
                        didx   <= 0;
                        dsub   <= 0;
                    end else if (tick_cnt == 0) begin
                        rstate <= R_STATUS;
                        sidx   <= 0;
                    end
                end
                R_STATUS: if (!dbg_full && !dbg_wr) begin
                    case (sidx)
                        5'd0 : dbg_data <= "c";
                        5'd1 : dbg_data <= hexch(card_stat);
                        5'd2 : dbg_data <= " ";
                        5'd3 : dbg_data <= "t";
                        5'd4 : dbg_data <= hexch({2'b0, card_type});
                        5'd5 : dbg_data <= " ";
                        5'd6 : dbg_data <= "d";
                        5'd7 : dbg_data <= hexch(done_cnt[7:4]);
                        5'd8 : dbg_data <= hexch(done_cnt[3:0]);
                        5'd9 : dbg_data <= " ";
                        5'd10: dbg_data <= "n";
                        5'd11: dbg_data <= hexch(byte_cnt[15:12]);
                        5'd12: dbg_data <= hexch(byte_cnt[11:8]);
                        5'd13: dbg_data <= hexch(byte_cnt[7:4]);
                        5'd14: dbg_data <= hexch(byte_cnt[3:0]);
                        5'd15: dbg_data <= "\r";
                        5'd16: dbg_data <= "\n";
                        default: dbg_data <= "\n";
                    endcase
                    dbg_wr <= 1'b1;
                    if (sidx == 5'd16) rstate <= R_IDLE;
                    else               sidx   <= sidx + 1'b1;
                end
                R_DUMP: if (!dbg_full && !dbg_wr) begin
                    case (dsub)
                        2'd0: dbg_data <= hexch(dump[didx][7:4]);
                        2'd1: dbg_data <= hexch(dump[didx][3:0]);
                        default: dbg_data <= (didx[3:0] == 4'hF) ? "\r" : " ";
                    endcase
                    if (dsub == 2'd3) dbg_data <= "\n";
                    dbg_wr <= 1'b1;
                    if ((dsub == 2'd2 && didx[3:0] != 4'hF) || dsub == 2'd3) begin
                        dsub <= 0;
                        if (didx == 6'd63) begin
                            dumped <= 1'b1;
                            rstate <= R_IDLE;
                        end else
                            didx <= didx + 1'b1;
                    end else
                        dsub <= dsub + 1'b1;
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
