// Behavioral Gowin ODDR for simulation: D0/D1 registered on the rising edge,
// Q0 presents D0 while CLK is high and D1 while CLK is low (UG289 behavior).
`ifdef SIM
module ODDR (
    input  wire D0,
    input  wire D1,
    input  wire TX,
    input  wire CLK,
    output wire Q0,
    output wire Q1
);
    parameter TXCLK_POL = 0;
    parameter INIT      = 0;

    // D0/D1 are sampled on the rising edge; Q0 presents the D0 sample during
    // the high half-cycle and the D1 sample during the low half-cycle.
    // Modeled with two edge-triggered processes (a CLK?d0r:d1r mux races
    // with same-edge NBA updates in zero-delay sim and produces glitches).
    reg d1r = 0, txr = 0, q0 = 0;

    always @(posedge CLK) begin
        q0  <= D0;   // pre-edge D0 value, per NBA semantics
        d1r <= D1;
        txr <= TX;
    end

    always @(negedge CLK)
        q0 <= d1r;

    assign Q0 = q0;
    assign Q1 = txr;
endmodule
`endif
