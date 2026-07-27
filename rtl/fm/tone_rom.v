// 64-entry signed 16-bit sine table (amplitude 0.9 * 32767 = 29491),
// used only by the m2_tone_fm test top to produce a clean test tone.
// Values: round(29491 * sin(2*pi*i/64)).
module tone_rom (
    input  wire        [5:0]  idx,
    output reg signed [15:0]  sample
);
    always @(*) begin
        case (idx)
            6'd0 : sample = 16'sd0;
            6'd1 : sample = 16'sd2891;
            6'd2 : sample = 16'sd5753;
            6'd3 : sample = 16'sd8561;
            6'd4 : sample = 16'sd11286;
            6'd5 : sample = 16'sd13902;
            6'd6 : sample = 16'sd16384;
            6'd7 : sample = 16'sd18709;
            6'd8 : sample = 16'sd20853;
            6'd9 : sample = 16'sd22797;
            6'd10: sample = 16'sd24521;
            6'd11: sample = 16'sd26009;
            6'd12: sample = 16'sd27246;
            6'd13: sample = 16'sd28221;
            6'd14: sample = 16'sd28924;
            6'd15: sample = 16'sd29349;
            6'd16: sample = 16'sd29491;
            6'd17: sample = 16'sd29349;
            6'd18: sample = 16'sd28924;
            6'd19: sample = 16'sd28221;
            6'd20: sample = 16'sd27246;
            6'd21: sample = 16'sd26009;
            6'd22: sample = 16'sd24521;
            6'd23: sample = 16'sd22797;
            6'd24: sample = 16'sd20853;
            6'd25: sample = 16'sd18709;
            6'd26: sample = 16'sd16384;
            6'd27: sample = 16'sd13902;
            6'd28: sample = 16'sd11286;
            6'd29: sample = 16'sd8561;
            6'd30: sample = 16'sd5753;
            6'd31: sample = 16'sd2891;
            6'd32: sample = 16'sd0;
            6'd33: sample = -16'sd2891;
            6'd34: sample = -16'sd5753;
            6'd35: sample = -16'sd8561;
            6'd36: sample = -16'sd11286;
            6'd37: sample = -16'sd13902;
            6'd38: sample = -16'sd16384;
            6'd39: sample = -16'sd18709;
            6'd40: sample = -16'sd20853;
            6'd41: sample = -16'sd22797;
            6'd42: sample = -16'sd24521;
            6'd43: sample = -16'sd26009;
            6'd44: sample = -16'sd27246;
            6'd45: sample = -16'sd28221;
            6'd46: sample = -16'sd28924;
            6'd47: sample = -16'sd29349;
            6'd48: sample = -16'sd29491;
            6'd49: sample = -16'sd29349;
            6'd50: sample = -16'sd28924;
            6'd51: sample = -16'sd28221;
            6'd52: sample = -16'sd27246;
            6'd53: sample = -16'sd26009;
            6'd54: sample = -16'sd24521;
            6'd55: sample = -16'sd22797;
            6'd56: sample = -16'sd20853;
            6'd57: sample = -16'sd18709;
            6'd58: sample = -16'sd16384;
            6'd59: sample = -16'sd13902;
            6'd60: sample = -16'sd11286;
            6'd61: sample = -16'sd8561;
            6'd62: sample = -16'sd5753;
            6'd63: sample = -16'sd2891;
        endcase
    end
endmodule
