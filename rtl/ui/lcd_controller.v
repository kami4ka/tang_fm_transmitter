// ST7789 LCD Controller Module
// Based on working Sipeed TangNano-9K example
// SPI driver for 240x135 RGB565 display

module lcd_controller (
    input  wire       clk,          // 27 MHz system clock
    input  wire       rst_n,

    // Pixel input interface
    input  wire [15:0] pixel_data,
    input  wire        pixel_valid,
    output reg         pixel_ready,

    // Frame control
    input  wire        frame_start,
    output reg         frame_active,
    output reg         init_done,

    // SPI interface to LCD
    output wire        lcd_clk,
    output reg         lcd_cs,
    output reg         lcd_rs,
    output wire        lcd_data,
    output reg         lcd_resetn
);

    // LCD clock is inverted system clock (directly from clock, not divided)
    assign lcd_clk = ~clk;

    // Display parameters
    localparam LCD_WIDTH  = 240;
    localparam LCD_HEIGHT = 135;
    localparam TOTAL_PIXELS = LCD_WIDTH * LCD_HEIGHT;  // 32400 pixels

    // Initialization commands (9-bit: bit[8]=RS, bit[7:0]=data)
    // RS=0 for command, RS=1 for data
    localparam MAX_CMDS = 69;

    wire [8:0] init_cmd [0:MAX_CMDS];

    // Memory access control and pixel format
    assign init_cmd[ 0] = 9'h036;  // MADCTL command
    assign init_cmd[ 1] = 9'h170;  // MADCTL data: MX=1, MV=1, ML=1
    assign init_cmd[ 2] = 9'h03A;  // COLMOD command
    assign init_cmd[ 3] = 9'h105;  // 16-bit color (RGB565)

    // Porch settings
    assign init_cmd[ 4] = 9'h0B2;  // PORCTRL
    assign init_cmd[ 5] = 9'h10C;
    assign init_cmd[ 6] = 9'h10C;
    assign init_cmd[ 7] = 9'h100;
    assign init_cmd[ 8] = 9'h133;
    assign init_cmd[ 9] = 9'h133;

    // Gate control
    assign init_cmd[10] = 9'h0B7;  // GCTRL
    assign init_cmd[11] = 9'h135;

    // VCOMS setting
    assign init_cmd[12] = 9'h0BB;  // VCOMS
    assign init_cmd[13] = 9'h119;

    // LCM control
    assign init_cmd[14] = 9'h0C0;  // LCMCTRL
    assign init_cmd[15] = 9'h12C;

    // VDV and VRH enable
    assign init_cmd[16] = 9'h0C2;  // VDVVRHEN
    assign init_cmd[17] = 9'h101;

    // VRH set
    assign init_cmd[18] = 9'h0C3;  // VRHS
    assign init_cmd[19] = 9'h112;

    // VDV set
    assign init_cmd[20] = 9'h0C4;  // VDVS
    assign init_cmd[21] = 9'h120;

    // Frame rate control
    assign init_cmd[22] = 9'h0C6;  // FRCTRL2
    assign init_cmd[23] = 9'h10F;

    // Power control
    assign init_cmd[24] = 9'h0D0;  // PWCTRL1
    assign init_cmd[25] = 9'h1A4;
    assign init_cmd[26] = 9'h1A1;

    // Positive gamma
    assign init_cmd[27] = 9'h0E0;  // PVGAMCTRL
    assign init_cmd[28] = 9'h1D0;
    assign init_cmd[29] = 9'h104;
    assign init_cmd[30] = 9'h10D;
    assign init_cmd[31] = 9'h111;
    assign init_cmd[32] = 9'h113;
    assign init_cmd[33] = 9'h12B;
    assign init_cmd[34] = 9'h13F;
    assign init_cmd[35] = 9'h154;
    assign init_cmd[36] = 9'h14C;
    assign init_cmd[37] = 9'h118;
    assign init_cmd[38] = 9'h10D;
    assign init_cmd[39] = 9'h10B;
    assign init_cmd[40] = 9'h11F;
    assign init_cmd[41] = 9'h123;

    // Negative gamma
    assign init_cmd[42] = 9'h0E1;  // NVGAMCTRL
    assign init_cmd[43] = 9'h1D0;
    assign init_cmd[44] = 9'h104;
    assign init_cmd[45] = 9'h10C;
    assign init_cmd[46] = 9'h111;
    assign init_cmd[47] = 9'h113;
    assign init_cmd[48] = 9'h12C;
    assign init_cmd[49] = 9'h13F;
    assign init_cmd[50] = 9'h144;
    assign init_cmd[51] = 9'h151;
    assign init_cmd[52] = 9'h12F;
    assign init_cmd[53] = 9'h11F;
    assign init_cmd[54] = 9'h11F;
    assign init_cmd[55] = 9'h120;
    assign init_cmd[56] = 9'h123;

    // Display on and inversion
    assign init_cmd[57] = 9'h021;  // INVON
    assign init_cmd[58] = 9'h029;  // DISPON

    // Column address set (CASET): 40 to 279
    assign init_cmd[59] = 9'h02A;  // CASET command
    assign init_cmd[60] = 9'h100;  // Start high = 0
    assign init_cmd[61] = 9'h128;  // Start low = 40
    assign init_cmd[62] = 9'h101;  // End high = 1
    assign init_cmd[63] = 9'h117;  // End low = 23 (0x117 = 279)

    // Row address set (RASET): 53 to 187
    assign init_cmd[64] = 9'h02B;  // RASET command
    assign init_cmd[65] = 9'h100;  // Start high = 0
    assign init_cmd[66] = 9'h135;  // Start low = 53
    assign init_cmd[67] = 9'h100;  // End high = 0
    assign init_cmd[68] = 9'h1BB;  // End low = 187

    // Memory write command
    assign init_cmd[69] = 9'h02C;  // RAMWR

    // State machine
    localparam INIT_RESET   = 4'd0;
    localparam INIT_PREPARE = 4'd1;
    localparam INIT_WAKEUP  = 4'd2;
    localparam INIT_SNOOZE  = 4'd3;
    localparam INIT_WORKING = 4'd4;
    localparam INIT_DONE    = 4'd5;
    localparam PIXEL_WAIT   = 4'd6;
    localparam PIXEL_HIGH   = 4'd7;
    localparam PIXEL_LOW    = 4'd8;
    localparam FRAME_SETUP  = 4'd9;

    // Delays at 27MHz
    localparam CNT_100MS = 32'd2_700_000;
    localparam CNT_120MS = 32'd3_240_000;
    localparam CNT_200MS = 32'd5_400_000;

    reg [3:0]  state;
    reg [6:0]  cmd_index;
    reg [31:0] clk_cnt;
    reg [4:0]  bit_loop;
    reg [16:0] pixel_cnt;
    reg [7:0]  spi_data;
    reg [15:0] pixel_buffer;

    // SPI data output is MSB of shift register
    assign lcd_data = spi_data[7];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= INIT_RESET;
            clk_cnt <= 32'd0;
            cmd_index <= 7'd0;
            bit_loop <= 5'd0;
            pixel_cnt <= 17'd0;

            lcd_cs <= 1'b1;
            lcd_rs <= 1'b1;
            lcd_resetn <= 1'b0;
            spi_data <= 8'hFF;

            init_done <= 1'b0;
            frame_active <= 1'b0;
            pixel_ready <= 1'b0;
            pixel_buffer <= 16'd0;
        end else begin
            case (state)

                // Hold reset low for 100ms
                INIT_RESET: begin
                    lcd_resetn <= 1'b0;
                    if (clk_cnt == CNT_100MS) begin
                        clk_cnt <= 32'd0;
                        lcd_resetn <= 1'b1;
                        state <= INIT_PREPARE;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                // Wait 200ms after reset release
                INIT_PREPARE: begin
                    if (clk_cnt == CNT_200MS) begin
                        clk_cnt <= 32'd0;
                        state <= INIT_WAKEUP;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                // Send sleep exit command (0x11)
                INIT_WAKEUP: begin
                    if (bit_loop == 5'd0) begin
                        lcd_cs <= 1'b0;
                        lcd_rs <= 1'b0;  // Command
                        spi_data <= 8'h11;  // SLPOUT
                        bit_loop <= bit_loop + 1;
                    end else if (bit_loop == 5'd8) begin
                        lcd_cs <= 1'b1;
                        lcd_rs <= 1'b1;
                        bit_loop <= 5'd0;
                        state <= INIT_SNOOZE;
                    end else begin
                        spi_data <= {spi_data[6:0], 1'b1};
                        bit_loop <= bit_loop + 1;
                    end
                end

                // Wait 120ms after sleep exit
                INIT_SNOOZE: begin
                    if (clk_cnt == CNT_120MS) begin
                        clk_cnt <= 32'd0;
                        cmd_index <= 7'd0;
                        state <= INIT_WORKING;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                // Send initialization commands
                INIT_WORKING: begin
                    if (cmd_index == MAX_CMDS + 1) begin
                        init_done <= 1'b1;
                        state <= INIT_DONE;
                    end else begin
                        if (bit_loop == 5'd0) begin
                            lcd_cs <= 1'b0;
                            lcd_rs <= init_cmd[cmd_index][8];  // RS from bit 8
                            spi_data <= init_cmd[cmd_index][7:0];
                            bit_loop <= bit_loop + 1;
                        end else if (bit_loop == 5'd8) begin
                            lcd_cs <= 1'b1;
                            lcd_rs <= 1'b1;
                            bit_loop <= 5'd0;
                            cmd_index <= cmd_index + 1;
                        end else begin
                            spi_data <= {spi_data[6:0], 1'b1};
                            bit_loop <= bit_loop + 1;
                        end
                    end
                end

                // Initialization complete, wait for frame start
                INIT_DONE: begin
                    frame_active <= 1'b0;
                    pixel_ready <= 1'b0;
                    lcd_cs <= 1'b1;

                    if (frame_start) begin
                        cmd_index <= 7'd59;  // Start from CASET command
                        state <= FRAME_SETUP;
                    end
                end

                // Send CASET, RASET, RAMWR before each frame
                FRAME_SETUP: begin
                    if (cmd_index == MAX_CMDS + 1) begin
                        // Ready to receive pixels
                        frame_active <= 1'b1;
                        pixel_ready <= 1'b1;
                        pixel_cnt <= 17'd0;
                        state <= PIXEL_WAIT;
                    end else begin
                        if (bit_loop == 5'd0) begin
                            lcd_cs <= 1'b0;
                            lcd_rs <= init_cmd[cmd_index][8];
                            spi_data <= init_cmd[cmd_index][7:0];
                            bit_loop <= bit_loop + 1;
                        end else if (bit_loop == 5'd8) begin
                            lcd_cs <= 1'b1;
                            lcd_rs <= 1'b1;
                            bit_loop <= 5'd0;
                            cmd_index <= cmd_index + 1;
                        end else begin
                            spi_data <= {spi_data[6:0], 1'b1};
                            bit_loop <= bit_loop + 1;
                        end
                    end
                end

                // Wait for pixel data
                PIXEL_WAIT: begin
                    if (pixel_valid && pixel_ready) begin
                        pixel_buffer <= pixel_data;
                        pixel_ready <= 1'b0;
                        state <= PIXEL_HIGH;
                    end
                end

                // Send high byte of pixel
                PIXEL_HIGH: begin
                    if (bit_loop == 5'd0) begin
                        lcd_cs <= 1'b0;
                        lcd_rs <= 1'b1;  // Data
                        spi_data <= pixel_buffer[15:8];
                        bit_loop <= bit_loop + 1;
                    end else if (bit_loop == 5'd8) begin
                        // Don't release CS, go directly to low byte
                        bit_loop <= 5'd0;
                        state <= PIXEL_LOW;
                    end else begin
                        spi_data <= {spi_data[6:0], 1'b1};
                        bit_loop <= bit_loop + 1;
                    end
                end

                // Send low byte of pixel
                PIXEL_LOW: begin
                    if (bit_loop == 5'd0) begin
                        spi_data <= pixel_buffer[7:0];
                        bit_loop <= bit_loop + 1;
                    end else if (bit_loop == 5'd8) begin
                        lcd_cs <= 1'b1;
                        lcd_rs <= 1'b1;
                        bit_loop <= 5'd0;
                        pixel_cnt <= pixel_cnt + 1;

                        if (pixel_cnt >= TOTAL_PIXELS - 1) begin
                            // Frame complete
                            frame_active <= 1'b0;
                            state <= INIT_DONE;
                        end else begin
                            pixel_ready <= 1'b1;
                            state <= PIXEL_WAIT;
                        end
                    end else begin
                        spi_data <= {spi_data[6:0], 1'b1};
                        bit_loop <= bit_loop + 1;
                    end
                end

                default: state <= INIT_RESET;

            endcase
        end
    end

endmodule
