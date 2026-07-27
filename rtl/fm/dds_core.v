// DDS core — DDR architecture, the ONLY logic in the fast (126 MHz) domain.
//
// The phase accumulator advances by 2*inc per 126 MHz cycle and two output
// bits are computed each cycle: MSB(acc) for the even half-carrier-sample
// and MSB(acc + inc) for the odd one. The IOB's ODDR primitive shifts them
// out on both clock edges — an effective 252 MS/s DDS with fabric timing of
// a plain 32-bit add at 126 MHz (~100% margin), immune to the placement
// variance that killed a single-edge 252 MHz accumulator (223-255 MHz routed;
// see docs/bringup_log.md).
//
// Phase increments are computed for the EFFECTIVE rate: inc = f*2^32/252e6.
// 2*inc and acc wrap mod 2^32, which is exactly what a phase accumulator
// wants. fm_out is a ~50% duty square wave at the carrier frequency; an FM
// receiver takes it happily (harmonics land out of band).
module dds_core (
    input  wire        clk,        // 126 MHz from pll_dds
    input  wire        rst_n,      // released only after PLL lock (synced)
    input  wire        inc_toggle, // from fm_mod (27 MHz domain)
    input  wire [31:0] inc_bus,    // from fm_mod, quasi-static
    output wire        fm_out
);
    // CDC: sync the toggle, capture the bus on a detected edge
    // (declaration inits keep simulation x-free; hardware loads them from
    // the bitstream)
    reg [2:0]  tsync = 3'b000;
    reg [31:0] inc   = 32'h0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tsync <= 3'b000;
            inc   <= 32'h0;
        end else begin
            tsync <= {tsync[1:0], inc_toggle};
            if (tsync[2] ^ tsync[1])
                inc <= inc_bus;
        end
    end

    // Phase accumulator: +2*inc per cycle, even/odd MSBs for the ODDR
    wire [31:0] inc2    = {inc[30:0], 1'b0};  // 2*inc mod 2^32
    reg  [31:0] acc   = 32'h0;
    reg         bit_e = 1'b0, bit_o = 1'b0;
    wire [31:0] acc_odd = acc + inc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc   <= 32'h0;
            bit_e <= 1'b0;
            bit_o <= 1'b0;
        end else begin
            acc   <= acc + inc2;
            bit_e <= acc[31];      // phase 2n   (first half-cycle)
            bit_o <= acc_odd[31];  // phase 2n+1 (second half-cycle)
        end
    end

    // IOB double-data-rate output: D0 drives the first half-cycle after the
    // rising edge, D1 the second. TX=0 keeps the pad permanently driven.
    ODDR u_oddr (
        .CLK (clk),
        .D0  (bit_e),
        .D1  (bit_o),
        .TX  (1'b0),
        .Q0  (fm_out),
        .Q1  ()
    );
endmodule
