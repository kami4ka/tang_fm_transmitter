// tb_sd_player — full-stack test of sd_wav_player against the behavioral
// SPI SD-card model loaded with the generated FAT16 image:
//   1. playlist scan finds exactly the two .WAV files (skipping .TXT,
//      deleted, LFN, directory, and after-end-marker junk entries) with
//      correct 12-char names
//   2. track 0 streams all 1500 bytes, every byte matching, then eof pulses
//   3. sector_allow=0 stops the stream (throttle), =1 resumes, and track 1's
//      2028 bytes all match across its NON-contiguous cluster chain (5 -> 7)
//   4. a track switch mid-stream starts the new track cleanly from byte 0
// Run: make sim TB=tb_sd_player   (sim/tb/fat16.memh must exist — generated
// by sim/tb/make_fat16_image.py)
`timescale 1ns/1ps
module tb_sd_player;
    reg clk = 0, rst_n = 0;
    always #18.5 clk = ~clk;   // 27 MHz

    wire ssn, sck, mosi, miso;
    reg  [3:0] track_index  = 0;
    reg        track_start  = 0;
    reg        sector_allow = 1;
    wire       outen, eof, playing, scan_done;
    wire [7:0] outbyte;
    wire [4:0] track_count;
    reg  [7:0] name_raddr = 0;
    wire [7:0] name_rdata;

    sd_wav_player #(
        .SPI_CLK_DIV      (2),   // fast sim
        .SPI_CLK_DIV_FAST (2)
    ) dut (
        .rstn            (rst_n),
        .clk             (clk),
        .spi_ssn         (ssn),
        .spi_sck         (sck),
        .spi_mosi        (mosi),
        .spi_miso        (miso),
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

    model_sd_spi #(
        .IMG      ("sim/tb/fat16.memh"),
        .IMG_SIZE (10240)
    ) card (
        .cs_n (ssn),
        .sck  (sck),
        .mosi (mosi),
        .miso (miso)
    );

    integer errors = 0;

    function [7:0] exp1(input integer i); exp1 = i % 256;           endfunction
    function [7:0] exp2(input integer i); exp2 = (i*3 + 7) % 256;   endfunction

    // on-the-fly content checker
    integer cur_track = -1;   // -1: ignore stream
    integer rx_cnt = 0, mism = 0;
    always @(posedge clk) begin
        if (outen) begin
            if (cur_track == 0 && outbyte !== exp1(rx_cnt)) mism = mism + 1;
            if (cur_track == 1 && outbyte !== exp2(rx_cnt)) mism = mism + 1;
            rx_cnt = rx_cnt + 1;
        end
    end

    task check_name(input integer t, input [8*12-1:0] expname);
        integer c;
        reg [7:0] ch;
        begin
            for (c = 0; c < 12; c = c + 1) begin
                name_raddr = t*12 + c; #5;
                ch = expname[8*(11-c) +: 8];
                if (name_rdata !== ch) begin
                    errors = errors + 1;
                    $display("FAIL: name[%0d][%0d] = %02h '%c', expected '%c'",
                             t, c, name_rdata, name_rdata, ch);
                end
            end
        end
    endtask

    task start_track(input [3:0] idx);
        begin
            @(negedge clk);
            track_index = idx;
            track_start = 1;
            @(negedge clk);
            track_start = 0;
        end
    endtask

    integer snap;

    task run_suite(input [8*5-1:0] tag);
    begin
        // --- 1: playlist scan ---
        wait (scan_done);
        if (track_count !== 5'd2) begin
            errors = errors + 1;
            $display("FAIL [%0s]: track_count = %0d, expected 2", tag, track_count);
        end else
            $display("PASS [%0s]: scan found 2 tracks", tag);
        check_name(0, "TRACK01 .WAV");
        check_name(1, "TRACK02 .WAV");
        if (errors == 0) $display("PASS: track names");

        // --- 2: play track 0 fully ---
        cur_track = 0; rx_cnt = 0; mism = 0;
        start_track(0);
        @(posedge eof);
        if (rx_cnt !== 1500 || mism !== 0) begin
            errors = errors + 1;
            $display("FAIL: track0: %0d bytes (exp 1500), %0d mismatches", rx_cnt, mism);
        end else
            $display("PASS: track0 streamed 1500/1500 bytes, all correct");

        // --- 3: track 1 with throttle (non-contiguous clusters 5 -> 7) ---
        cur_track = 1; rx_cnt = 0; mism = 0;
        start_track(1);
        wait (rx_cnt >= 300);
        sector_allow = 0;
        repeat (200_000) @(posedge clk);   // let in-flight sector drain
        snap = rx_cnt;
        repeat (120_000) @(posedge clk);
        if (rx_cnt !== snap) begin
            errors = errors + 1;
            $display("FAIL: throttle: stream continued (%0d -> %0d)", snap, rx_cnt);
        end else
            $display("PASS: sector_allow=0 stops the stream (at %0d bytes)", snap);
        sector_allow = 1;
        @(posedge eof);
        if (rx_cnt !== 2028 || mism !== 0) begin
            errors = errors + 1;
            $display("FAIL: track1: %0d bytes (exp 2028), %0d mismatches", rx_cnt, mism);
        end else
            $display("PASS: track1 streamed 2028/2028 bytes across FAT chain 5->7");

        // --- 4: mid-stream track switch ---
        cur_track = 1; rx_cnt = 0; mism = 0;
        start_track(1);
        wait (rx_cnt >= 600);
        start_track(0);
        @(negedge playing);
        cur_track = -1;
        @(posedge playing);
        cur_track = 0; rx_cnt = 0; mism = 0;
        @(posedge eof);
        if (rx_cnt !== 1500 || mism !== 0) begin
            errors = errors + 1;
            $display("FAIL [%0s]: switch: %0d bytes (exp 1500), %0d mismatches", tag, rx_cnt, mism);
        end else
            $display("PASS [%0s]: mid-stream switch restarts cleanly from byte 0", tag);
    end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        rst_n = 1;
        run_suite("FAT16");

        // reload the card with the FAT32 image and rerun everything
        $readmemh("sim/tb/fat32.memh", card.mem);
        cur_track = -1;
        rst_n = 0;
        repeat (8) @(posedge clk);
        rst_n = 1;
        run_suite("FAT32");

        if (errors == 0) $display("tb_sd_player: ALL PASS");
        else             $display("tb_sd_player: %0d FAILURES", errors);
        $finish;
    end

    // safety timeout
    initial begin
        #500_000_000;   // 500 ms sim time
        $display("tb_sd_player: TIMEOUT");
        $finish;
    end
endmodule
