// tb_audio_chain — end-to-end audio path over real WAV files: SD playlist
// -> WAV header parse -> byte FIFO -> rate-paced sample feed -> FM
// modulator. Uses fat16wav.memh (TRACK01 300 samples @32000 Hz, TRACK02
// 100 samples @44100 Hz, deterministic sample formulas). Verifies:
//   1. header parse: sample_rate == 32000 for track 0
//   2. the fm_mod increment stream == preset + 39*s[k] for ALL 300 samples,
//      in order (proves FIFO ordering, LE assembly, deviation math)
//   3. auto-advance on EOF; track 1 parses 44100 Hz and all 100 samples match
//   4. playlist wraps back to track 0
`timescale 1ns/1ps
module tb_audio_chain;
    reg clk = 0, rst_n = 0;
    always #18.5 clk = ~clk;   // 27 MHz

    localparam [31:0] PRESET = 32'd1_704_352_102;   // 100.0 MHz

    // --- DUT chain (m6 datapath minus UART/LED/DDS) ---
    wire ssn, sck, mosi, miso;
    wire        scan_done, playing, eof, outen, track_start, flush;
    wire [4:0]  track_count;
    wire [7:0]  outbyte;
    wire [3:0]  track_index;
    wire        sector_allow;

    sd_wav_player #(.SPI_CLK_DIV(2), .SPI_CLK_DIV_FAST(2)) u_sd (
        .rstn(rst_n), .clk(clk),
        .spi_ssn(ssn), .spi_sck(sck), .spi_mosi(mosi), .spi_miso(miso),
        .card_type(), .card_stat(), .filesystem_type(), .filesystem_stat(),
        .scan_done(scan_done), .track_count(track_count),
        .track_index(track_index), .track_start(track_start),
        .playing(playing), .eof(eof), .sector_allow(sector_allow),
        .outen(outen), .outbyte(outbyte),
        .name_raddr(8'd0), .name_rdata());

    model_sd_spi #(.IMG("sim/tb/fat16wav.memh"), .IMG_SIZE(10240)) card
        (.cs_n(ssn), .sck(sck), .mosi(mosi), .miso(miso));

    wire        pcm_en, hdr_done;
    wire [7:0]  pcm_byte;
    wire [19:0] sample_rate;
    wav_parser u_wav (.clk(clk), .rst_n(rst_n), .restart(flush),
        .inen(outen), .inbyte(outbyte), .pcm_en(pcm_en), .pcm_byte(pcm_byte),
        .sample_rate(sample_rate), .hdr_done(hdr_done));

    wire        fifo_rd, fifo_empty;
    wire [7:0]  fifo_rdata;
    wire [11:0] fifo_count;
    audio_fifo u_fifo (.clk(clk), .rst_n(rst_n), .clear(flush),
        .wr(pcm_en), .wdata(pcm_byte), .rd(fifo_rd), .rdata(fifo_rdata),
        .count(fifo_count), .empty(fifo_empty), .sector_allow(sector_allow));

    wire tick;
    sample_pacer u_pace (.clk(clk), .rst_n(rst_n), .rate(sample_rate), .tick(tick));

    wire signed [15:0] sample;
    wire               sample_tick;
    wire               mute;
    audio_feed u_feed (.clk(clk), .rst_n(rst_n), .en(~mute), .tick(tick),
        .fifo_count(fifo_count), .fifo_rd(fifo_rd), .fifo_rdata(fifo_rdata),
        .sample(sample), .sample_tick(sample_tick), .underruns());

    player_ctrl u_ctrl (.clk(clk), .rst_n(rst_n),
        .scan_done(scan_done), .track_count(track_count),
        .playing(playing), .eof(eof),
        .track_index(track_index), .track_start(track_start),
        .hdr_done(hdr_done), .fifo_empty(fifo_empty), .flush(flush), .mute(mute),
        .next_req(1'b0));

    wire [31:0] inc_bus;
    wire        inc_toggle;
    fm_mod u_mod (.clk(clk), .rst_n(rst_n), .preset_idx(3'd4),
        .sample(sample), .sample_tick(sample_tick), .mute(mute),
        .inc_bus(inc_bus), .inc_toggle(inc_toggle));

    // --- capture every inc update ---
    integer    gidx = 0;
    reg [31:0] got [0:1023];
    reg        prev_tog = 0;
    always @(posedge clk) begin
        if (inc_toggle !== prev_tog) begin
            prev_tog = inc_toggle;
            if (gidx < 1024) begin
                got[gidx] = inc_bus;
                gidx = gidx + 1;
            end
        end
    end

    // --- expected sample formulas (match make_test_images.py) ---
    function integer s1v(input integer k); s1v = ((k * 997) % 65536) - 32768;  endfunction
    function integer s2v(input integer k); s2v = ((k * 3163) % 65536) - 32768; endfunction

    integer errors = 0;
    integer scan_ptr = 0;

    // skip preset-only entries, then compare n expected values
    task check_stream(input integer n, input integer which);
        integer k;
        reg [31:0] e;
        begin
            while (scan_ptr < gidx && got[scan_ptr] == PRESET)
                scan_ptr = scan_ptr + 1;
            for (k = 0; k < n; k = k + 1) begin
                e = (which == 1) ? (PRESET + 39 * s1v(k)) : (PRESET + 39 * s2v(k));
                if (scan_ptr >= gidx || got[scan_ptr] !== e) begin
                    errors = errors + 1;
                    if (errors < 5)
                        $display("FAIL: track%0d sample %0d: got %0d expected %0d",
                                 which, k, got[scan_ptr], e);
                end
                scan_ptr = scan_ptr + 1;
            end
        end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        rst_n = 1;

        // track 0
        wait (hdr_done);
        if (sample_rate !== 20'd32000) begin
            errors = errors + 1;
            $display("FAIL: track0 sample_rate = %0d", sample_rate);
        end else $display("PASS: track0 header parsed, 32000 Hz");

        // advance happens only after the FIFO tail has fully played out
        wait (track_index == 4'd1);
        repeat (100) @(posedge clk);
        check_stream(300, 1);
        if (errors == 0) $display("PASS: all 300 track0 samples reproduced in FM increments");

        // track 1: hdr_done is already low after the flush (level-wait, an
        // edge-wait here would miss edges that fired during check_stream)
        wait (!hdr_done);
        wait (hdr_done);
        if (sample_rate !== 20'd44100) begin
            errors = errors + 1;
            $display("FAIL: track1 sample_rate = %0d", sample_rate);
        end else $display("PASS: auto-advance; track1 header parsed, 44100 Hz");

        // wrap to track 0 (implies track 1 fully drained)
        wait (playing && track_index == 4'd0);
        repeat (100) @(posedge clk);
        check_stream(100, 2);
        if (errors == 0) $display("PASS: all 100 track1 samples reproduced");
        $display("PASS: playlist wrapped to track 0");

        if (errors == 0) $display("tb_audio_chain: ALL PASS");
        else             $display("tb_audio_chain: %0d FAILURES", errors);
        $finish;
    end

    initial begin
        #100_000_000;
        $display("tb_audio_chain: TIMEOUT (errors=%0d, gidx=%0d)", errors, gidx);
        $finish;
    end
endmodule
