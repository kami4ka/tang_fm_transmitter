# Per-clock timing targets for nextpnr-himbaechel (--sdc).
# The global --freq flag applies one target to every clock; this file gives
# the PLL-derived DDS domain its real 126 MHz target (DDR output -> effective
# 252 MS/s) so placement/routing is timing-driven where it matters.
create_clock -name clk     -period 37.037 [get_ports clk]
create_clock -name clk_dds -period 7.936  [get_nets clk_dds]
