// Power-on reset: hold rst_n low for POR_MS after configuration.
// Relies on FF init values loaded from the bitstream (Gowin GSR), which the
// open toolchain honors. Fixes the missing-POR defect seen in FPGA_Screen_UART
// (that design needed a manual button press after programming).
module por #(
    parameter CLK_HZ = 27_000_000,
    parameter POR_MS = 3
) (
    input  wire clk,
    output wire rst_n
);
    localparam integer CNT = (CLK_HZ / 1000) * POR_MS;

    reg [$clog2(CNT + 1)-1:0] cnt = 0;
    reg                       rn  = 1'b0;

    always @(posedge clk) begin
        if (cnt < CNT)
            cnt <= cnt + 1'b1;
        else
            rn <= 1'b1;
    end

    assign rst_n = rn;
endmodule
