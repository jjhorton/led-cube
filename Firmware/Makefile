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
#   make clean
#
# Options:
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
.PHONY: all lint test waves synth list clean help
.DEFAULT_GOAL := all

all: lint test

help:
	@sed -n '3,16p' Makefile | sed 's/^# \{0,1\}//'

list:
	@$(foreach t,$(TESTS),echo "test-$(t)  ($($(t)_TOP): $($(t)_PARAMS))";)

lint:
	$(VERILATOR) --lint-only $(VERILATOR_FLAGS) --top-module $(TOP) $(addprefix -G,$(TOP_PARAMS)) $(RTL)
	$(VERILATOR) --lint-only $(VERILATOR_FLAGS) --top-module $(TOP) $(addprefix -G,$(TOP_PARAMS)) -GNUM_CHAINS=8 $(RTL)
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

clean:
	rm -rf $(BUILD)
