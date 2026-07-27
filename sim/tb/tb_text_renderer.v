// tb_text_renderer — writes "A" into char cell (0,0) and blanks elsewhere,
// renders one frame through the handshake, and asserts:
//   1. exactly 240*135 = 32400 pixels are produced
//   2. the top-left 16x16 px block equals the 'A' glyph scaled 2x
//      (compared against the font_rom itself)
//   3. every pixel outside that block is background
`timescale 1ns/1ps
module tb_text_renderer;
    reg clk = 0, rst_n = 0;
    always #18.5 clk = ~clk;

    reg        wen = 0;
    reg  [6:0] waddr = 0;
    reg  [7:0] wdata = 0;
    reg        start = 0;
    wire       busy;
    wire [15:0] pixel_data;
    wire        pixel_valid;
    reg         pixel_ready = 1;

    text_renderer dut (
        .clk(clk), .rst_n(rst_n),
        .wen(wen), .waddr(waddr), .wdata(wdata),
        .start(start), .busy(busy),
        .pixel_data(pixel_data), .pixel_valid(pixel_valid),
        .pixel_ready(pixel_ready)
    );

    // reference glyph access
    reg  [6:0] ref_code;
    reg  [2:0] ref_row;
    wire [7:0] ref_bits;
    font_rom u_ref (.code(ref_code), .row(ref_row), .bits(ref_bits));

    // frame capture
    reg  [15:0] frame [0:32399];
    integer     pcount = 0;
    always @(posedge clk)
        if (pixel_valid && pixel_ready) begin
            if (pcount < 32400) frame[pcount] = pixel_data;
            pcount = pcount + 1;
        end

    integer errors = 0;
    integer x, y;
    reg [15:0] expect_px;

    initial begin
        repeat (4) @(posedge clk);
        rst_n = 1;

        // fill char RAM: 'A' at 0, spaces elsewhere
        @(negedge clk);
        for (x = 0; x < 120; x = x + 1) begin
            wen = 1; waddr = x[6:0]; wdata = (x == 0) ? "A" : " ";
            @(negedge clk);
        end
        wen = 0;

        @(negedge clk); start = 1; @(negedge clk); start = 0;
        wait (busy);
        wait (!busy);
        repeat (4) @(posedge clk);

        if (pcount !== 32400) begin
            errors = errors + 1;
            $display("FAIL: %0d pixels, expected 32400", pcount);
        end else
            $display("PASS: exactly 32400 pixels rendered");

        for (y = 0; y < 135; y = y + 1) begin
            for (x = 0; x < 240; x = x + 1) begin
                if (x < 16 && y < 16) begin
                    ref_code = "A" - 32;
                    ref_row  = y[3:1];
                    #1;
                    expect_px = ref_bits[x[3:1]] ? 16'hFFFF : 16'h0000;
                end else
                    expect_px = 16'h0000;
                if (frame[y*240 + x] !== expect_px) begin
                    errors = errors + 1;
                    if (errors < 5)
                        $display("FAIL: pixel (%0d,%0d) = %04h, expected %04h",
                                 x, y, frame[y*240 + x], expect_px);
                end
            end
        end
        if (errors == 0) $display("PASS: 'A' glyph scaled 2x at (0,0), all else background");

        if (errors == 0) $display("tb_text_renderer: ALL PASS");
        else             $display("tb_text_renderer: %0d FAILURES", errors);
        $finish;
    end

    initial begin
        #20_000_000;
        $display("tb_text_renderer: TIMEOUT (pcount=%0d)", pcount);
        $finish;
    end
endmodule
