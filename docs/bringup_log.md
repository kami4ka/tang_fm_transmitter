# Bring-up log

Milestone ladder: each `rtl/tops/mN_*.v` is a standalone bitstream proving one
more capability (`make bit TOP=mN_...`, `make load TOP=mN_...`). Results are
recorded here as they are measured on hardware.

| Milestone | Status | Result |
|-----------|--------|--------|
| m0_hello | built | Fmax 83 MHz @ 27 target; hardware check pending |
| m1_carrier | built + sim | clk_dds 187 MHz @ 126 target; tb_dds/tb_fm_mod ALL PASS; radio check pending |
| m2_tone_fm | built + sim | clk_dds 203 MHz @ 126 target; tb_pacer ALL PASS; radio check pending |
| m3_lcd_text | — | |
| m4_sd_stream | — | |
| m5_wav_play | — | |
| m6_playlist | — | |
| m7_fm_radio | — | |

## Log

### DDS timing: why the fast domain is DDR at 126 MHz

The original design ran a single-edge phase accumulator at 252 MHz.
Measured routed Fmax on GW1N-9 C6 (nextpnr-himbaechel, SDC-constrained):

- flat 32-bit accumulator: **210 MHz** — logic fine, loses in routing
- 4 x 8-bit delayed-carry: **233-255 MHz** across builds — passes sometimes;
  critical path was a 1.85 ns route from an increment-capture FF into the
  ALU chain, i.e. pure placement luck on a ~60-FF cluster
- 8 x 4-bit delayed-carry: same story (255 in m1, 223 in m2)

Conclusion: at 4 ns/cycle the placer variance is bigger than the margin.
Switched to a **DDR DDS**: accumulator advances 2*inc per 126 MHz cycle,
even/odd MSBs go out through the IOB ODDR primitive at an effective
252 MS/s. Routed Fmax now 187-203 MHz against a 126 MHz target (~50%
margin) and the whole problem class is gone. Same carrier math, same
increment constants (still referenced to 252 MS/s).

Simulation evidence (iverilog):
- `tb_fm_mod`: all 8 preset increments match round(f*2^32/252e6) computed
  independently; deviation = +-39*sample (+-74.98 kHz); mute; CDC toggle.
- `tb_dds`: accumulator advances exactly 2*inc/cycle; ODDR output stream's
  rising-edge count over 10k samples matches the carrier frequency for
  100.0 and 88.0 MHz, including a retune through the toggle CDC.
- `tb_pacer`: exactly 32000 and 44100 ticks per simulated second.
