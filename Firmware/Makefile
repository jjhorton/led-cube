# Firmware/Makefile - top-level build for the LED cube FPGA firmware
#
#   make              lint + run every testbench
#   make lint         Verilator lint of the full design (1 and 8 chains)
#   make test         build and run all Verilator testbenches
#   make test-<name>  run one testbench variant (see `make list`)
#   make waves        run the serial and WS2812 testbenches with VCD dumps
#   make wave-<name>  run one testbench with a VCD dump: build/waves/<name>.vcd
#   make view-<name>  wave-<name>, then open it in GTKWave
#   make synth        Yosys synthesis check / resource report
#   make boards       build bitstreams for every board (see boards/)
#   make board-<b>    build one board: icebreaker, a7lite
#   make prog-<b>     build and program one board
#   make clean
#
# Options:
#   A7_FLOW=vivado       A7-Lite toolchain: vivado (default) or openxc7
#   SYNTH_ARCH=generic   or ice40, ecp5, gowin, xilinx ... (uses synth_<arch>)
#   CLK_HZ, BAUD, NUM_LEDS, NUM_CHAINS, ROTATE_ODD_LAYERS
#                        top-level parameters for lint/synth

VERILATOR ?= verilator
YOSYS     ?= yosys

RTL_DIR   := rtl
TB_DIR    := tb
BUILD     := build

TOP       := led_cube_top
RTL       := $(RTL_DIR)/ws2812_tx.sv \
             $(RTL_DIR)/ws2812_driver.sv \
             $(RTL_DIR)/frame_memory.sv \
             $(RTL_DIR)/uart_rx.sv \
             $(RTL_DIR)/serial_rx.sv \
             $(RTL_DIR)/$(TOP).sv

# Top-level parameters used for lint and synthesis
CLK_HZ     ?= 12000000
BAUD       ?= 1000000
NUM_LEDS   ?= 512
NUM_CHAINS ?= 1
ROTATE_ODD_LAYERS ?= 1
TOP_PARAMS := CLK_HZ=$(CLK_HZ) BAUD=$(BAUD) NUM_LEDS=$(NUM_LEDS) NUM_CHAINS=$(NUM_CHAINS) \
              ROTATE_ODD_LAYERS=$(ROTATE_ODD_LAYERS)

SYNTH_ARCH ?= generic

VERILATOR_FLAGS := -Wall --x-assign unique --x-initial unique
TB_COMMON       := $(TB_DIR)/common/tb_common.h

SIM_DIR         := $(BUILD)/sim
TRACE_DIR       := $(BUILD)/sim-trace
WAVE_DIR        := $(BUILD)/waves
GTKWAVE         ?= gtkwave

# ---------------------------------------------------------------------------
# Testbench variants: $(call testbench,<name>,<dut module>,<parameters>)
# Each runs tb/tb_<dut module>.cpp against that module. Every parameter is
# passed to the RTL as -G and to the C++ testbench as -D.
# ---------------------------------------------------------------------------
TESTS :=
define testbench
TESTS += $(strip $(1))
$(strip $(1))_TOP    := $(strip $(2))
$(strip $(1))_TB     := $(TB_DIR)/tb_$(strip $(2)).cpp
$(strip $(1))_PARAMS := $(strip $(3))
endef

$(eval $(call testbench,ws2812_tx_12mhz,  ws2812_tx,    CLK_HZ=12000000))
$(eval $(call testbench,ws2812_tx_100mhz, ws2812_tx,    CLK_HZ=100000000))
$(eval $(call testbench,serial_rx_1m,     serial_rx,    CLK_HZ=12000000 BAUD=1000000 NUM_LEDS=512 TIMEOUT_US=1000))
$(eval $(call testbench,serial_rx_115k,   serial_rx,    CLK_HZ=12000000 BAUD=115200 NUM_LEDS=512 TIMEOUT_US=1000))
$(eval $(call testbench,frame_memory_1ch, frame_memory, NUM_LEDS=512 NUM_CHAINS=1 LAYER_LEDS=64 ROTATE_ODD_LAYERS=1))
$(eval $(call testbench,frame_memory_8ch, frame_memory, NUM_LEDS=512 NUM_CHAINS=8 LAYER_LEDS=64 ROTATE_ODD_LAYERS=1))
$(eval $(call testbench,frame_memory_linear, frame_memory, NUM_LEDS=512 NUM_CHAINS=1 LAYER_LEDS=64 ROTATE_ODD_LAYERS=0))
$(eval $(call testbench,led_cube_top_1ch, led_cube_top, CLK_HZ=12000000 BAUD=1000000 NUM_LEDS=512 NUM_CHAINS=1 LAYER_LEDS=64 ROTATE_ODD_LAYERS=1))
$(eval $(call testbench,led_cube_top_8ch, led_cube_top, CLK_HZ=50000000 BAUD=3000000 NUM_LEDS=512 NUM_CHAINS=8 LAYER_LEDS=64 ROTATE_ODD_LAYERS=1))

# ---------------------------------------------------------------------------
.PHONY: all lint test waves synth list clean help boards \
        board-icebreaker prog-icebreaker board-a7lite prog-a7lite \
        board-a7lite-vivado board-a7lite-openxc7 chipdb
.DEFAULT_GOAL := all

all: lint test

help:
	@sed -n '3,20p' Makefile | sed 's/^# \{0,1\}//'

list:
	@$(foreach t,$(TESTS),echo "test-$(t)  ($($(t)_TOP): $($(t)_PARAMS))";)

lint:
	$(VERILATOR) --lint-only $(VERILATOR_FLAGS) --top-module $(TOP) $(addprefix -G,$(TOP_PARAMS)) $(RTL)
	$(VERILATOR) --lint-only $(VERILATOR_FLAGS) --top-module $(TOP) $(addprefix -G,$(TOP_PARAMS)) -GNUM_CHAINS=8 $(RTL)
	$(VERILATOR) --lint-only $(VERILATOR_FLAGS) --top-module icebreaker_top $(IB_SRCS)
	$(VERILATOR) --lint-only $(VERILATOR_FLAGS) --top-module a7lite_top $(A7_SRCS)
	@echo "lint: OK"

test: $(addprefix test-,$(TESTS))
	@echo "test: all $(words $(TESTS)) testbenches passed"

test-%: $(SIM_DIR)/%/Vdut
	@echo "=== $* ==="
	@cd $(SIM_DIR)/$* && ./Vdut

# Waveforms: the serial and WS2812 testbenches by default; wave-<name> works
# for any test. Traced simulators are built separately in build/sim-trace.
WAVE_TESTS := $(filter ws2812_tx_% serial_rx_%,$(TESTS))

waves: $(addprefix wave-,$(WAVE_TESTS))
	@echo "waves: $(words $(WAVE_TESTS)) VCDs in $(WAVE_DIR)/"

wave-%: $(TRACE_DIR)/%/Vdut
	@mkdir -p $(WAVE_DIR)
	@echo "=== $* (traced) ==="
	@cd $(TRACE_DIR)/$* && ./Vdut +vcd=$(abspath $(WAVE_DIR))/$*.vcd

view-%: wave-%
	$(GTKWAVE) $(WAVE_DIR)/$*.vcd $(wildcard $(TB_DIR)/waves/$($*_TOP).gtkw) &

# Keep built simulators between runs (they are intermediates of test-%).
.SECONDARY:

# $(call verilate,<test>,<extra verilator flags>,<extra C++ flags>)
define verilate
	@test -n "$($(1)_TOP)" || { echo "unknown test '$(1)' (see make list)"; exit 1; }
	@mkdir -p $(@D)
	@echo "VERILATE $(1) ($($(1)_TOP): $($(1)_PARAMS)) $(2)"
	@$(VERILATOR) --cc --exe --build -j 0 $(VERILATOR_FLAGS) $(2) \
		--top-module $($(1)_TOP) --prefix Vdut -Mdir $(@D) -o Vdut \
		$(addprefix -G,$($(1)_PARAMS)) \
		-CFLAGS "-O2 -I$(abspath $(TB_DIR)/common) $(addprefix -D,$($(1)_PARAMS)) $(3)" \
		$(RTL) $(abspath $($(1)_TB)) > $(@D)/build.log 2>&1 \
		|| { cat $(@D)/build.log; exit 1; }
endef

.SECONDEXPANSION:
$(SIM_DIR)/%/Vdut: $(RTL) $$($$*_TB) $(TB_COMMON) Makefile
	$(call verilate,$*,,)

$(TRACE_DIR)/%/Vdut: $(RTL) $$($$*_TB) $(TB_COMMON) Makefile
	$(call verilate,$*,--trace,-DTRACE)

# ---------------------------------------------------------------------------
# Synthesis check (board agnostic). The generic flow stops before gate
# mapping so memories are reported as RAMs rather than flip-flops.
# ---------------------------------------------------------------------------
SYNTH_OUT := $(BUILD)/synth/$(SYNTH_ARCH)
ifeq ($(SYNTH_ARCH),generic)
  SYNTH_CMD := synth -top $(TOP) -flatten -run :fine
else
  SYNTH_CMD := synth_$(SYNTH_ARCH) -top $(TOP)
endif

# Always re-run: it is quick and the result depends on the parameters.
synth:
	@mkdir -p $(SYNTH_OUT)
	@echo "SYNTH $(TOP) ($(SYNTH_ARCH): $(TOP_PARAMS))"
	@$(YOSYS) -l $(SYNTH_OUT)/yosys.log -q -p "\
		read_verilog -sv $(RTL); \
		chparam $(foreach p,$(TOP_PARAMS),-set $(subst =, ,$(p))) $(TOP); \
		$(SYNTH_CMD); \
		tee -q -o $(SYNTH_OUT)/stat.txt stat; \
		write_json $(SYNTH_OUT)/$(TOP).json"
	@cat $(SYNTH_OUT)/stat.txt

# ---------------------------------------------------------------------------
# Board builds. Each board wraps led_cube_top in boards/<board>/<board>_top.sv
# with its clock, reset, pins and status LEDs. Output: build/boards/<board>/
# ---------------------------------------------------------------------------
BOARD_DIR    := boards
BOARD_OUT    := $(BUILD)/boards
BOARD_COMMON := $(BOARD_DIR)/common/board_reset.sv $(BOARD_DIR)/common/pulse_stretch.sv

boards: board-icebreaker board-a7lite

# iCEBreaker (iCE40UP5K-SG48): Yosys + nextpnr-ice40 + icepack, iceprog
NEXTPNR_ICE40 ?= nextpnr-ice40
ICEPACK       ?= icepack
ICEPROG       ?= iceprog
IB_OUT        := $(BOARD_OUT)/icebreaker
IB_SRCS       := $(RTL) $(BOARD_COMMON) $(BOARD_DIR)/icebreaker/icebreaker_top.sv
IB_PCF        := $(BOARD_DIR)/icebreaker/icebreaker.pcf

board-icebreaker: $(IB_OUT)/icebreaker.bin
	@grep -m3 -E '^Info:[[:space:]]+(ICESTORM_LC|ICESTORM_RAM|SB_IO):' $(IB_OUT)/nextpnr.log
	@grep -E "Max frequency for clock" $(IB_OUT)/nextpnr.log | tail -1
	@echo "board-icebreaker: $<"

$(IB_OUT)/icebreaker.json: $(IB_SRCS) Makefile
	@mkdir -p $(@D)
	@echo "YOSYS icebreaker"
	@$(YOSYS) -q -l $(@D)/yosys.log -p "read_verilog -sv $(IB_SRCS); synth_ice40 -top icebreaker_top -json $@"

$(IB_OUT)/icebreaker.asc: $(IB_OUT)/icebreaker.json $(IB_PCF)
	@echo "NEXTPNR icebreaker"
	@$(NEXTPNR_ICE40) -q --up5k --package sg48 --freq 12 --json $< --pcf $(IB_PCF) \
		--asc $@ --log $(@D)/nextpnr.log

$(IB_OUT)/icebreaker.bin: $(IB_OUT)/icebreaker.asc
	@$(ICEPACK) $< $@

prog-icebreaker: board-icebreaker
	$(ICEPROG) $(IB_OUT)/icebreaker.bin

# MicroPhase A7-Lite (XC7A35T-FGG484), programmed with openFPGALoader.
# Two toolchains, chosen with A7_FLOW; each builds into its own directory:
#   vivado  : Vivado batch build        -> build/boards/a7lite-vivado/a7lite.bit
#   openxc7 : Yosys + nextpnr-xilinx    -> build/boards/a7lite-openxc7/a7lite.bit
A7_FLOW        ?= vivado
OPENFPGALOADER ?= openFPGALoader
A7_CABLE       ?= ft232
A7_PART        := xc7a35tfgg484-1
A7_SRCS        := $(RTL) $(BOARD_COMMON) $(BOARD_DIR)/a7lite/a7lite_top.sv
A7_XDC         := $(BOARD_DIR)/a7lite/a7lite.xdc

board-a7lite: board-a7lite-$(A7_FLOW)

prog-a7lite: board-a7lite
	$(OPENFPGALOADER) -c $(A7_CABLE) $(BOARD_OUT)/a7lite-$(A7_FLOW)/a7lite.bit

# --- Vivado ----------------------------------------------------------------
# Vivado is taken from PATH, else the newest /tools/Xilinx/Vivado/*/bin/vivado.
VIVADO   ?= $(or $(shell command -v vivado 2>/dev/null),$(lastword $(sort $(wildcard /tools/Xilinx/Vivado/*/bin/vivado))))
A7V_OUT  := $(BOARD_OUT)/a7lite-vivado
A7_TCL   := $(BOARD_DIR)/a7lite/build.tcl

board-a7lite-vivado: $(A7V_OUT)/a7lite.bit
	@grep -E '^\| (Slice LUTs|Slice Registers|Block RAM Tile) ' $(A7V_OUT)/utilization.rpt \
		| awk -F'|' '{k=$$2; gsub(/ /,"",k)} !seen[k]++'
	@grep -E '^Worst negative slack' $(A7V_OUT)/vivado.log | tail -1
	@echo "board-a7lite (vivado): $<"

$(A7V_OUT)/a7lite.bit: $(A7_SRCS) $(A7_XDC) $(BOARD_DIR)/a7lite/a7lite_vivado.xdc $(A7_TCL) Makefile
	@test -n "$(VIVADO)" || { echo "Vivado not found: set VIVADO=/path/to/vivado"; exit 1; }
	@mkdir -p $(@D)
	@echo "VIVADO a7lite ($(VIVADO), log: $(@D)/vivado.log)"
	@cd $(@D) && $(VIVADO) -mode batch -nojournal -log vivado.log -notrace \
		-source $(abspath $(A7_TCL)) \
		-tclargs $(abspath $(@D)) $(A7_PART) $(abspath $(A7_XDC)) $(abspath $(A7_SRCS)) \
		> /dev/null || { tail -30 vivado.log; exit 1; }

# --- openXC7 ---------------------------------------------------------------
# Yosys synth_xilinx -> nextpnr-xilinx -> fasm2frames -> xc7frames2bit.
# Defaults match the openxc7 snap (snap install openxc7 --classic). The
# chip database is generated once per part into build/chipdb/ (CHIPDB_DIR).
OPENXC7_PREFIX ?= /snap/openxc7/current
PRJXRAY_DB     ?= $(OPENXC7_PREFIX)/opt/nextpnr-xilinx/external/prjxray-db
NEXTPNR_XILINX_PYTHON ?= $(OPENXC7_PREFIX)/opt/nextpnr-xilinx/python
# Plain names if on PATH (e.g. snap aliases), else the snap's openxc7.<tool>.
openxc7_tool    = $(or $(shell command -v $(1) 2>/dev/null),openxc7.$(1))
NEXTPNR_XILINX ?= $(call openxc7_tool,nextpnr-xilinx)
BBASM          ?= $(call openxc7_tool,bbasm)
FASM2FRAMES    ?= $(call openxc7_tool,fasm2frames)
XC7FRAMES2BIT  ?= $(call openxc7_tool,xc7frames2bit)
PYTHON         ?= python3
CHIPDB_DIR     ?= $(BUILD)/chipdb
A7X_OUT        := $(BOARD_OUT)/a7lite-openxc7
A7X_CHIPDB     := $(CHIPDB_DIR)/$(A7_PART).bin

chipdb: $(A7X_CHIPDB)

board-a7lite-openxc7: $(A7X_OUT)/a7lite.bit
	@grep -m4 -E '^Info:[[:space:]]+(SLICE_LUTX|SLICE_FFX|RAMB18E1|RAMB36E1):' $(A7X_OUT)/nextpnr.log
	@grep -E 'Max frequency for clock' $(A7X_OUT)/nextpnr.log | tail -1
	@echo "board-a7lite (openxc7): $<"

# One-off: export the device from the Project X-Ray database (several
# minutes), then assemble it into nextpnr-xilinx's binary chipdb.
$(CHIPDB_DIR)/%.bin:
	@mkdir -p $(@D)
	@echo "CHIPDB $* (one-off, takes several minutes)"
	@$(PYTHON) $(NEXTPNR_XILINX_PYTHON)/bbaexport.py --device $* --bba $(@D)/$*.bba \
		> $(@D)/$*.bbaexport.log 2>&1 || { tail -20 $(@D)/$*.bbaexport.log; exit 1; }
	@$(BBASM) -l $(@D)/$*.bba $@
	@rm -f $(@D)/$*.bba

# Newer Yosys keeps $scopeinfo (hierarchy bookkeeping) cells after flattening;
# nextpnr-xilinx 0.8.2 cannot place them, so delete them before writing JSON.
$(A7X_OUT)/a7lite.json: $(A7_SRCS) Makefile
	@mkdir -p $(@D)
	@echo "YOSYS a7lite (openxc7)"
	@$(YOSYS) -q -l $(@D)/yosys.log -p "read_verilog -sv $(A7_SRCS); \
		synth_xilinx -flatten -abc9 -arch xc7 -top a7lite_top; \
		delete t:\$$scopeinfo; write_json $@"

$(A7X_OUT)/a7lite.fasm: $(A7X_OUT)/a7lite.json $(A7X_CHIPDB) $(A7_XDC)
	@echo "NEXTPNR-XILINX a7lite"
	@$(NEXTPNR_XILINX) -q --chipdb $(A7X_CHIPDB) --xdc $(A7_XDC) --json $< \
		--fasm $@ --freq 50 --log $(@D)/nextpnr.log \
		|| { tail -20 $(@D)/nextpnr.log; exit 1; }

$(A7X_OUT)/a7lite.frames: $(A7X_OUT)/a7lite.fasm
	@$(FASM2FRAMES) --part $(A7_PART) --db-root $(PRJXRAY_DB)/artix7 $< > $@ \
		2> $(@D)/fasm2frames.log || { cat $(@D)/fasm2frames.log; exit 1; }

$(A7X_OUT)/a7lite.bit: $(A7X_OUT)/a7lite.frames
	@$(XC7FRAMES2BIT) --part_file $(PRJXRAY_DB)/artix7/$(A7_PART)/part.yaml \
		--part_name $(A7_PART) --frm_file $< --output_file $@

clean:
	rm -rf $(BUILD)
