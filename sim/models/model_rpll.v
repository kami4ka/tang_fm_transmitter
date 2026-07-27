// Behavioral rPLL for simulation: clock passthrough + delayed LOCK.
// Good enough for logic verification; real frequency synthesis is not modeled.
`ifdef SIM
module rPLL #(
    parameter FCLKIN = "27.0",
    parameter IDIV_SEL = 0,
    parameter FBDIV_SEL = 0,
    parameter ODIV_SEL = 8,
    parameter DYN_IDIV_SEL = "false",
    parameter DYN_FBDIV_SEL = "false",
    parameter DYN_ODIV_SEL = "false",
    parameter PSDA_SEL = "0000",
    parameter DYN_DA_EN = "false",
    parameter DUTYDA_SEL = "1000",
    parameter CLKOUT_FT_DIR = 1'b1,
    parameter CLKOUTP_FT_DIR = 1'b1,
    parameter CLKOUT_DLY_STEP = 0,
    parameter CLKOUTP_DLY_STEP = 0,
    parameter CLKFB_SEL = "internal",
    parameter CLKOUT_BYPASS = "false",
    parameter CLKOUTP_BYPASS = "false",
    parameter CLKOUTD_BYPASS = "false",
    parameter DYN_SDIV_SEL = 2,
    parameter CLKOUTD_SRC = "CLKOUT",
    parameter CLKOUTD3_SRC = "CLKOUT",
    parameter DEVICE = "GW1N-9C"
) (
    input  wire CLKIN,
    input  wire RESET,
    input  wire RESET_P,
    input  wire CLKFB,
    input  wire [5:0] FBDSEL,
    input  wire [5:0] IDSEL,
    input  wire [5:0] ODSEL,
    input  wire [3:0] PSDA,
    input  wire [3:0] DUTYDA,
    input  wire [3:0] FDLY,
    output wire CLKOUT,
    output wire CLKOUTP,
    output wire CLKOUTD,
    output wire CLKOUTD3,
    output reg  LOCK
);
    assign CLKOUT   = CLKIN;   // passthrough (logic-level model only)
    assign CLKOUTP  = ~CLKIN;
    assign CLKOUTD  = 1'b0;
    assign CLKOUTD3 = 1'b0;

    integer cnt = 0;
    initial LOCK = 0;
    always @(posedge CLKIN) begin
        if (cnt < 100) cnt <= cnt + 1;
        else LOCK <= 1'b1;
    end
endmodule
`endif
