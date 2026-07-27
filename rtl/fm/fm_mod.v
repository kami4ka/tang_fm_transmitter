// FM modulator, 27 MHz domain: turns (preset, audio sample) into the DDS
// phase increment and flags each update to the fast domain with a toggle.
//
// Phase increment formula (32-bit accumulator at DDS_CLK_HZ = 252 MHz):
//   inc = round(f_carrier * 2^32 / 252e6)     resolution 0.0587 Hz/LSB
//
// Deviation: +-75 kHz from a signed 16-bit sample needs inc units
//   75e3 / 0.0587 = 1,278,264 at s = +-32768  =>  scale factor ~39.01.
// We use x39 = (s<<5)+(s<<2)+(s<<1)+s  ->  +-74.98 kHz. Exact enough.
//
// inc_bus/inc_toggle cross into the 252 MHz domain in dds_core: the bus is
// quasi-static (updates at the audio sample rate), the toggle is 2-FF synced
// and the bus captured on its edge — stable for >=9 fast cycles either side.
module fm_mod (
    input  wire               clk,        // 27 MHz
    input  wire               rst_n,
    input  wire        [2:0]  preset_idx,
    input  wire signed [15:0] sample,     // PCM16 audio
    input  wire               sample_tick,
    input  wire               mute,       // 1: carrier only (deviation = 0)
    output reg         [31:0] inc_bus,
    output reg                inc_toggle
);
    // declaration inits match the async-reset values (loaded from the
    // bitstream on real silicon; keeps simulation x-free)
    initial begin
        inc_bus    = 32'd0;
        inc_toggle = 1'b0;
    end
    // FM broadcast presets. inc = round(f * 2^32 / 252e6).
    // (function + continuous assign rather than always@(*): evaluates at
    // time 0 in simulation even when preset_idx never changes)
    function [31:0] preset_lut(input [2:0] idx);
        case (idx)
            3'd0: preset_lut = 32'd1_499_829_849;  //  88.0 MHz
            3'd1: preset_lut = 32'd1_533_916_891;  //  90.0 MHz
            3'd2: preset_lut = 32'd1_602_090_975;  //  94.0 MHz
            3'd3: preset_lut = 32'd1_670_265_060;  //  98.0 MHz
            3'd4: preset_lut = 32'd1_704_352_102;  // 100.0 MHz
            3'd5: preset_lut = 32'd1_764_004_425;  // 103.5 MHz
            3'd6: preset_lut = 32'd1_806_613_228;  // 106.0 MHz
            3'd7: preset_lut = 32'd1_838_995_918;  // 107.9 MHz
        endcase
    endfunction
    wire [31:0] preset_inc = preset_lut(preset_idx);

    // dev = sample * 39 (max +-1,277,952, fits 22-bit signed)
    wire signed [21:0] s22 = sample;
    wire signed [21:0] dev = (s22 <<< 5) + (s22 <<< 2) + (s22 <<< 1) + s22;
    wire        [31:0] dev_sext = {{10{dev[21]}}, dev};

    reg [2:0] pidx_r;
    initial pidx_r = 3'd0;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pidx_r     <= 3'd0;
            inc_bus    <= 32'd0;
            inc_toggle <= 1'b0;
        end else begin
            pidx_r <= preset_idx;
            // update on every audio sample and on preset change (so the
            // carrier moves even when no audio is flowing, e.g. m1)
            if (sample_tick || (pidx_r != preset_idx) || inc_bus == 32'd0) begin
                inc_bus    <= mute ? preset_inc : preset_inc + dev_sext;
                inc_toggle <= ~inc_toggle;
            end
        end
    end
endmodule
