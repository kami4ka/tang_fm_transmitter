// tb_dds — verifies the DDR DDS core:
//  1. accumulator advances exactly 2*inc per clock (delta check over a window)
//  2. the ODDR-serialized output toggles at the expected carrier rate
//     (rising-edge count over a window matches inc*T/2^32 within +-2)
//  3. an increment change through the toggle CDC takes effect
`timescale 1ns/1ps
module tb_dds;
    reg         clk = 0;
    reg         rst_n = 0;
    reg         inc_toggle = 0;
    reg  [31:0] inc_bus = 0;
    wire        fm_out;

    dds_core dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .inc_toggle (inc_toggle),
        .inc_bus    (inc_bus),
        .fm_out     (fm_out)
    );

    always #3.968 clk = ~clk;   // ~126 MHz

    integer errors = 0;

    // INC for 100.0 MHz at 252 MS/s effective
    localparam [31:0] INC_100M = 32'd1_704_352_102;
    localparam [31:0] INC_88M  = 32'd1_499_829_849;

    task set_inc(input [31:0] v);
        begin
            @(negedge clk);
            inc_bus    = v;
            inc_toggle = ~inc_toggle;
            repeat (6) @(posedge clk);   // CDC + capture settle
        end
    endtask

    // --- accumulator delta check ---
    reg [31:0] acc_start;
    integer    n_cycles;
    task check_acc_rate(input [31:0] inc, input integer cycles);
        reg [31:0] expect_delta;
        begin
            @(posedge clk); #1;
            acc_start = dut.acc;
            repeat (cycles) @(posedge clk);
            #1;
            expect_delta = (2 * inc) * cycles;   // wraps mod 2^32 like the DUT
            if (dut.acc - acc_start !== expect_delta) begin
                errors = errors + 1;
                $display("FAIL: acc delta %h != expected %h (inc=%d)",
                         dut.acc - acc_start, expect_delta, inc);
            end else
                $display("PASS: acc advances 2*inc/cycle over %0d cycles (inc=%0d)",
                         cycles, inc);
        end
    endtask

    // --- output edge-rate check: free-running event counter, windowed ---
    integer rises = 0;
    always @(posedge fm_out) rises = rises + 1;

    integer r0;
    real    expected_edges;
    task check_out_rate(input [31:0] inc, input integer cycles);
        begin
            @(posedge clk);
            r0 = rises;
            repeat (cycles) @(posedge clk);
            // two DDS samples per clock; carrier cycles = inc*2*cycles/2^32
            expected_edges = (1.0 * inc / 4294967296.0) * 2.0 * cycles;
            if ((rises - r0) < expected_edges - 2 || (rises - r0) > expected_edges + 2) begin
                errors = errors + 1;
                $display("FAIL: %0d rising edges, expected ~%f", rises - r0, expected_edges);
            end else
                $display("PASS: output rate %0d edges over %0d clocks (expected ~%f)",
                         rises - r0, cycles, expected_edges);
        end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        rst_n = 1;

        set_inc(INC_100M);
        check_acc_rate(INC_100M, 1000);
        check_out_rate(INC_100M, 5000);

        // retune through the CDC
        set_inc(INC_88M);
        check_acc_rate(INC_88M, 1000);
        check_out_rate(INC_88M, 5000);

        if (errors == 0) $display("tb_dds: ALL PASS");
        else             $display("tb_dds: %0d FAILURES", errors);
        $finish;
    end
endmodule
