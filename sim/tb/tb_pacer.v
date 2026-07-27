// tb_pacer — the fractional sample pacer must emit exactly `rate` ticks per
// 27,000,000 clocks (tested at 32000 and the awkward 44100).
`timescale 1ns/1ps
module tb_pacer;
    reg         clk = 0;
    reg         rst_n = 0;
    reg  [19:0] rate = 0;
    wire        tick;

    sample_pacer dut (.clk(clk), .rst_n(rst_n), .rate(rate), .tick(tick));

    always #1 clk = ~clk;   // fast sim clock

    integer errors = 0;
    integer ticks;
    integer i;

    task run_rate(input [19:0] r);
        begin
            @(negedge clk);
            rst_n = 0;
            rate  = r;
            @(negedge clk);
            rst_n = 1;
            ticks = 0;
            for (i = 0; i < 27_000_000; i = i + 1) begin
                @(posedge clk); #0.1;
                if (tick) ticks = ticks + 1;
            end
            if (ticks !== r) begin
                errors = errors + 1;
                $display("FAIL: rate %0d -> %0d ticks in one second", r, ticks);
            end else
                $display("PASS: rate %0d -> exactly %0d ticks", r, ticks);
        end
    endtask

    initial begin
        run_rate(20'd32000);
        run_rate(20'd44100);
        if (errors == 0) $display("tb_pacer: ALL PASS");
        else             $display("tb_pacer: %0d FAILURES", errors);
        $finish;
    end
endmodule
