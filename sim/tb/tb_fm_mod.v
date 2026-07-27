// tb_fm_mod — verifies the modulator:
//  1. every preset increment equals round(f * 2^32 / 252e6) (computed
//     independently here with 64-bit integer math)
//  2. deviation: inc = preset + 39*sample on a sample_tick (and mute forces
//     the bare preset)
//  3. inc_toggle flips on every update
`timescale 1ns/1ps
module tb_fm_mod;
    reg                clk = 0;
    reg                rst_n = 0;
    reg  [2:0]         preset_idx = 0;
    reg  signed [15:0] sample = 0;
    reg                sample_tick = 0;
    reg                mute = 0;
    wire [31:0]        inc_bus;
    wire               inc_toggle;

    fm_mod dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .preset_idx  (preset_idx),
        .sample      (sample),
        .sample_tick (sample_tick),
        .mute        (mute),
        .inc_bus     (inc_bus),
        .inc_toggle  (inc_toggle)
    );

    always #18.5 clk = ~clk;   // 27 MHz

    integer errors = 0;

    // preset frequencies in Hz
    reg [63:0] freq [0:7];
    initial begin
        freq[0] =  88_000_000;
        freq[1] =  90_000_000;
        freq[2] =  94_000_000;
        freq[3] =  98_000_000;
        freq[4] = 100_000_000;
        freq[5] = 103_500_000;
        freq[6] = 106_000_000;
        freq[7] = 107_900_000;
    end

    function [31:0] ref_inc(input [63:0] f_hz);
        reg [63:0] num;
        begin
            num = f_hz * 64'd4294967296 + 64'd126_000_000;  // + half divisor: round
            ref_inc = num / 64'd252_000_000;
        end
    endfunction

    task tick_sample(input signed [15:0] s);
        begin
            @(negedge clk);
            sample      = s;
            sample_tick = 1;
            @(negedge clk);
            sample_tick = 0;
            @(negedge clk);
        end
    endtask

    integer i;
    reg [31:0] expv;
    reg        tog_before;

    initial begin
        repeat (3) @(posedge clk);
        rst_n = 1;
        mute  = 1;

        // 1: preset table
        for (i = 0; i < 8; i = i + 1) begin
            @(negedge clk);
            preset_idx = i[2:0];
            repeat (3) @(posedge clk); #1;
            expv = ref_inc(freq[i]);
            if (inc_bus !== expv) begin
                errors = errors + 1;
                $display("FAIL: preset %0d inc=%0d expected %0d", i, inc_bus, expv);
            end else
                $display("PASS: preset %0d inc=%0d", i, inc_bus);
        end

        // 2: deviation at preset 4 (100 MHz)
        @(negedge clk);
        preset_idx = 4;
        mute = 0;
        repeat (3) @(posedge clk);

        tick_sample(16'sd32767); #1;
        expv = ref_inc(freq[4]) + 32'd32767 * 32'd39;
        if (inc_bus !== expv) begin
            errors = errors + 1;
            $display("FAIL: dev +32767: inc=%0d expected %0d", inc_bus, expv);
        end else $display("PASS: dev +full scale (+%0d Hz-ish)", 32767*39);

        tick_sample(-16'sd32768); #1;
        expv = ref_inc(freq[4]) - 32'd32768 * 32'd39;
        if (inc_bus !== expv) begin
            errors = errors + 1;
            $display("FAIL: dev -32768: inc=%0d expected %0d", inc_bus, expv);
        end else $display("PASS: dev -full scale");

        // 3: mute forces bare preset even with a nonzero sample
        @(negedge clk);
        mute = 1;
        tick_sample(16'sd12345); #1;
        expv = ref_inc(freq[4]);
        if (inc_bus !== expv) begin
            errors = errors + 1;
            $display("FAIL: mute: inc=%0d expected %0d", inc_bus, expv);
        end else $display("PASS: mute");

        // 4: toggle flips on update
        tog_before = inc_toggle;
        tick_sample(16'sd0); #1;
        if (inc_toggle === tog_before) begin
            errors = errors + 1;
            $display("FAIL: inc_toggle did not flip on sample_tick");
        end else $display("PASS: inc_toggle flips");

        if (errors == 0) $display("tb_fm_mod: ALL PASS");
        else             $display("tb_fm_mod: %0d FAILURES", errors);
        $finish;
    end
endmodule
