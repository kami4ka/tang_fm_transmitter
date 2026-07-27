// Text renderer for the ST7789 240x135 panel via lcd_controller's
// pixel_data/pixel_valid/pixel_ready handshake.
//
// Character grid: 15 cols x 8 rows of 16x16-pixel glyphs (8x8 font scaled
// 2x), covering 240x128; the bottom 7 pixel rows are background. The frame
// streams row-major (x fastest), matching the controller's RAMWR order.
// Text comes from an internal 120x8 character RAM (ASCII), written by
// ui_ctrl through the wen/waddr/wdata port.
//
// A frame is rendered once per `start` pulse: 2 clk per pixel worst case,
// far faster than the 32-clk SPI shift per pixel, so the handshake always
// stays fed.
module text_renderer #(
    parameter [15:0] FG = 16'hFFFF,   // white
    parameter [15:0] BG = 16'h0000    // black
) (
    input  wire        clk,
    input  wire        rst_n,
    // char RAM write port (120 entries: row*15 + col)
    input  wire        wen,
    input  wire [6:0]  waddr,
    input  wire [7:0]  wdata,
    // frame control
    input  wire        start,        // pulse: render one frame
    output reg         busy,
    // to lcd_controller
    output reg  [15:0] pixel_data,
    output reg         pixel_valid,
    input  wire        pixel_ready
);
    reg [7:0] textram [0:119];

    always @(posedge clk)
        if (wen)
            textram[waddr] <= wdata;

    // pixel counters
    reg [7:0] x;        // 0..239
    reg [7:0] y;        // 0..134

    // lookup pipeline (combinational: char RAM + font ROM are LUT-based)
    wire [3:0] ccol   = x[7:4];              // x/16
    wire [2:0] crow   = y[6:4];              // (y/16) for y<128
    wire       blank  = y[7];                // y >= 128
    wire [6:0] caddr  = {crow, 4'b0} - {4'b0, crow} + {3'b0, ccol};   // crow*15 + ccol
    wire [7:0] ch     = textram[caddr];
    wire [7:0] code   = ch - 8'd32;

    wire [7:0] frow;
    font_rom u_font (
        .code (code[6:0]),
        .row  (y[3:1]),      // (y%16)/2
        .bits (frow)
    );

    wire pix_on = ~blank & frow[x[3:1]];     // (x%16)/2, bit0 = leftmost

    localparam [1:0] S_IDLE = 2'd0,
                     S_CALC = 2'd1,
                     S_WAIT = 2'd2;
    reg [1:0] st;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st          <= S_IDLE;
            busy        <= 1'b0;
            x           <= 0;
            y           <= 0;
            pixel_data  <= 16'h0;
            pixel_valid <= 1'b0;
        end else begin
            case (st)
                S_IDLE: if (start) begin
                    busy <= 1'b1;
                    x    <= 0;
                    y    <= 0;
                    st   <= S_CALC;
                end
                S_CALC: begin
                    pixel_data  <= pix_on ? FG : BG;
                    pixel_valid <= 1'b1;
                    st          <= S_WAIT;
                end
                S_WAIT: if (pixel_ready && pixel_valid) begin
                    pixel_valid <= 1'b0;
                    if (x == 8'd239) begin
                        x <= 0;
                        if (y == 8'd134) begin
                            busy <= 1'b0;
                            st   <= S_IDLE;
                        end else begin
                            y  <= y + 1'b1;
                            st <= S_CALC;
                        end
                    end else begin
                        x  <= x + 1'b1;
                        st <= S_CALC;
                    end
                end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
