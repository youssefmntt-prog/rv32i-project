# ============================================================
# Makefile — RV32I Pipelined Core (Verilator 5+)
# ============================================================
VERILATOR  = verilator
PYTHON     ?= python3
TOP_MODULE ?= tb_core
BUILD_DIR  = obj_dir
SIM_BIN    = $(BUILD_DIR)/V$(TOP_MODULE)

PROGRAM    ?= tb/programs/sample_hazards.s
MAX_CYCLES ?= 20000

# List rv32i_pkg.sv first so all modules see shared types
RTL_SRCS = rtl/rv32i_pkg.sv \
           rtl/regfile.sv \
           rtl/alu.sv \
           rtl/imem.sv \
           rtl/dmem.sv \
           rtl/if_stage.sv \
           rtl/id_stage.sv \
           rtl/ex_stage.sv \
           rtl/mem_stage.sv \
           rtl/wb_stage.sv \
           rtl/hazard_unit.sv \
           rtl/branch_predictor.sv \
           rtl/cache.sv \
           rtl/tlb.sv \
           rtl/ptw.sv \
           rtl/slow_mem.sv \
           rtl/core_top.sv

TB_SRCS  = tb/tb_core.sv tb/pipeline_checker.sv

# Verilator 5 flags
VFLAGS = --binary --timing --trace --assert -Wall \
         --timescale 1ns/1ps \
         -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM -Wno-SYNCASYNCNET \
         --top-module $(TOP_MODULE) \
         --Mdir $(BUILD_DIR)

.PHONY: all build test assemble clean

all: test

build: $(SIM_BIN)

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRCS)

test: build
	$(PYTHON) sw/run_test.py $(PROGRAM) --sim $(SIM_BIN) --max-cycles $(MAX_CYCLES) $(if $(TRAP_VECTOR),--trap-vector $(TRAP_VECTOR))

assemble:
	$(PYTHON) sw/asm.py $(PROGRAM)

clean:
	rm -rf $(BUILD_DIR) *.vcd retire_log.txt golden_log.txt coverage_report.md

# ---------------- Phase 3 unit tests ----------------
UFLAGS = --binary --timing --trace --assert -Wall --timescale 1ns/1ps \
         -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM

.PHONY: test_cache test_tlb measure

test_cache:
	mkdir -p $(BUILD_DIR)
	$(VERILATOR) $(UFLAGS) --top-module tb_cache --Mdir $(BUILD_DIR)/cache \
	    rtl/dmem.sv rtl/slow_mem.sv rtl/cache.sv tb/tb_cache.sv
	./$(BUILD_DIR)/cache/Vtb_cache

test_tlb:
	mkdir -p $(BUILD_DIR)
	$(VERILATOR) $(UFLAGS) --top-module tb_tlb --Mdir $(BUILD_DIR)/tlb \
	    rtl/dmem.sv rtl/slow_mem.sv rtl/tlb.sv rtl/ptw.sv tb/tb_tlb.sv
	./$(BUILD_DIR)/tlb/Vtb_tlb

# Phase 3: run all locality programs in ideal-memory and cache+TLB modes
# and print the results table (CPI, hit rates) for the report.
measure: build
	$(PYTHON) sw/measure.py

# ---------------- Bonus: assertions + coverage ----------------
# Verilator's --binary main does not save coverage, so tb/cov_main.cpp does.
.PHONY: coverage

coverage:
	mkdir -p $(BUILD_DIR)/cov
	$(VERILATOR) --cc --exe --build --timing --trace --assert --coverage -Wall \
	    --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM -Wno-SYNCASYNCNET \
	    --top-module tb_core --Mdir $(BUILD_DIR)/cov \
	    $(RTL_SRCS) $(TB_SRCS) $(CURDIR)/tb/cov_main.cpp
	$(PYTHON) sw/coverage.py

# Plant bugs in a temporary copy and check that the assertions catch them
.PHONY: mutants
mutants: coverage
	$(PYTHON) sw/mutants.py
