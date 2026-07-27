# tang_fm_transmitter — FM radio transmitter on Tang Nano 9K (open Gowin toolchain)
#
# Toolchain: yosys + nextpnr-himbaechel + apicula (gowin_pack) + openFPGALoader.
# By default all tools are taken from PATH (source oss-cad-suite's environment
# file, or set TOOLS to its bin directory). openFPGALoader must be >= 1.1.x.
#
#   make bit  TOP=m1_carrier           # synth + pnr + pack
#   make load TOP=m1_carrier           # SRAM-load over USB (lost on power cycle)
#   make flash TOP=m7_fm_radio         # persistent (writes SPI flash)
#   make sim  TB=tb_dds                # icarus verilog testbench
#   make TOOLS=$$HOME/tools/oss-cad-suite/bin OFL=/path/to/openFPGALoader ...
TOOLS ?=
T      = $(if $(TOOLS),$(TOOLS)/,)
OFL   ?= $(T)openFPGALoader

DEVICE  := GW1NR-LV9QN88PC6/I5
FAMILY  := GW1N-9C
BOARD   := tangnano9k
CST     := constraints/tang_nano9k.cst
SDC     := constraints/timing.sdc
BUILD   := build
FREQ    ?= 27

TOP ?= m7_fm_radio
TB  ?= tb_dds

RTL := $(shell find rtl -name '*.v')
SIM := $(shell find sim -name '*.v')

.PHONY: bit load flash sim doctor clean

bit: $(BUILD)/$(TOP).fs

$(BUILD)/$(TOP).json: $(RTL)
	@mkdir -p $(BUILD)
	$(T)yosys -q -l $(BUILD)/$(TOP)_yosys.log \
	  -p "read_verilog $(RTL); synth_gowin -top $(TOP) -json $@"

$(BUILD)/$(TOP)_pnr.json: $(BUILD)/$(TOP).json $(CST) $(SDC)
	$(T)nextpnr-himbaechel -l $(BUILD)/$(TOP)_nextpnr.log \
	  --json $< --write $@ \
	  --device $(DEVICE) --vopt family=$(FAMILY) --vopt cst=$(CST) \
	  --sdc $(SDC) --freq $(FREQ)

$(BUILD)/$(TOP).fs: $(BUILD)/$(TOP)_pnr.json
	$(T)gowin_pack -d $(FAMILY) -o $@ $<

load: $(BUILD)/$(TOP).fs
	$(OFL) -b $(BOARD) -m $<

flash: $(BUILD)/$(TOP).fs
	$(OFL) -b $(BOARD) -f $<

sim:
	@mkdir -p $(BUILD)
	$(T)iverilog -g2012 -DSIM -o $(BUILD)/$(TB).vvp -s $(TB) $(SIM) $(RTL)
	$(T)vvp $(BUILD)/$(TB).vvp

doctor:
	@echo "--- toolchain ---"
	@$(T)yosys --version
	@$(T)nextpnr-himbaechel --version 2>&1 | head -1
	@$(OFL) --Version | head -1
	@$(T)iverilog -V 2>/dev/null | head -1
	@echo "--- board detect ---"
	@$(OFL) -b $(BOARD) --detect 2>&1 | head -8 || true

clean:
	rm -rf $(BUILD)
