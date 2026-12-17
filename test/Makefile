SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SRC_DIR = $(PWD)/../src
PROJECT_SOURCES = tt_um_vishnuu_rvgpu.v cpu_rv32e_small.v gpu_stream4.v uart.v firmware_rom.v soc_rom.v

ifneq ($(GATES),yes)
VERILOG_SOURCES += $(addprefix $(SRC_DIR)/,$(PROJECT_SOURCES))
else
VERILOG_SOURCES += $(PWD)/gate_level_netlist.v $(PWD)/gl_stubs.v
endif
VERILOG_SOURCES += $(PWD)/tb.v

TOPLEVEL = tb
COCOTB_TEST_MODULES = test

include $(shell cocotb-config --makefiles)/Makefile.sim
