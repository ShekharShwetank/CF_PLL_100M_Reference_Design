SIM ?= icarus
TOPLEVEL_LANG ?= verilog
TOPLEVEL = tb_pll_top
MODULE = test_pll_block
RTL_DIR = ../../rtl
ROOT = ../../..

VERILOG_SOURCES = \
	$(RTL_DIR)/cdc_sync2.v \
	$(RTL_DIR)/pll_refmux.v \
	$(RTL_DIR)/pll_lockmon.v \
	$(RTL_DIR)/pll_fm_chan.v \
	$(RTL_DIR)/pll_freqmeter.v \
	$(RTL_DIR)/pll_clkdiv.v \
	$(RTL_DIR)/pll_ctrl.v \
	$(RTL_DIR)/CF_PLL_100M_sim.v \
	sky130_mux2_sim.v \
	tb_pll_top.v

COCOTB_CONFIG ?= cocotb-config
PDK_ROOT ?= $(ROOT)/dependencies/pdks
PDK_VERILOG ?= $(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/verilog
GL_SOURCES = \
	$(PDK_VERILOG)/primitives.v \
	$(PDK_VERILOG)/sky130_fd_sc_hd.v \
	$(ROOT)/verilog/gl/pll_ctrl.v \
	$(RTL_DIR)/CF_PLL_100M_sim.v \
	tb_pll_gl.v

# CF_PLL_SIM selects the ref_pin port on the simulation model. The catalog
# port is named ref, which SystemVerilog rejects. COMPILE_ARGS stays on
# iverilog; EXTRA_ARGS is also passed to vvp.
COMPILE_ARGS += -DCF_PLL_SIM

include $(shell $(COCOTB_CONFIG) --makefiles)/Makefile.sim

.PHONY: gl
gl:
	$(MAKE) clean
	env -u COCOTB_TESTCASE $(MAKE) TOPLEVEL=tb_pll_gl VERILOG_SOURCES="$(GL_SOURCES)" COMPILE_ARGS="-DCF_PLL_SIM -DUSE_POWER_PINS -DFUNCTIONAL -DUNIT_DELAY=\#1"
