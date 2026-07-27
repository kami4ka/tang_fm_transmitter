// DDS clock PLL: 27 MHz -> 126 MHz for the FM carrier synthesizer.
//
// The DDS runs DDR: two phase samples per 126 MHz cycle, pushed out through
// the IOB ODDR primitive, for an effective 252 MS/s. (A single-edge 252 MHz
// fabric accumulator routed at only 210-255 MHz on GW1N-9 C6 — too fragile;
// see docs/bringup_log.md.)
//
// GW1N/GW1NR-9 rPLL legal ranges: PFD 3-400 MHz, VCO 400-900 MHz.
//   PFD    = 27 / (IDIV_SEL+1)   = 27 / 3  =   9 MHz
//   CLKOUT = PFD * (FBDIV_SEL+1) = 9 * 14  = 126 MHz
//   VCO    = CLKOUT * ODIV_SEL   = 126 * 4 = 504 MHz
// Effective DDS rate 252 MS/s gives carriers up to 126 MHz (Nyquist),
// covering the 87.5-108 MHz FM band.
module pll_dds (
    input  wire clock_in,   // 27 MHz
    output wire clock_out,  // 126 MHz
    output wire locked
);
    rPLL #(
        .FCLKIN    ("27"),
        .IDIV_SEL  (2),
        .FBDIV_SEL (13),
        .ODIV_SEL  (4),
        .DEVICE    ("GW1N-9C")
    ) pll (
        .CLKOUTP  (),
        .CLKOUTD  (),
        .CLKOUTD3 (),
        .RESET    (1'b0),
        .RESET_P  (1'b0),
        .CLKFB    (1'b0),
        .FBDSEL   (6'b0),
        .IDSEL    (6'b0),
        .ODSEL    (6'b0),
        .PSDA     (4'b0),
        .DUTYDA   (4'b0),
        .FDLY     (4'b0),
        .CLKIN    (clock_in),
        .CLKOUT   (clock_out),
        .LOCK     (locked)
    );
endmodule
