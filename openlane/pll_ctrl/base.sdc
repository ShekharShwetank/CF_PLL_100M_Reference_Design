# pll_ctrl clocks. Every clock is asynchronous to the others.
# The reference mux output is a clock pin. Its select is static while the
# PLL runs, so that select is a false path.

set ::env(IO_SYNC) 0

create_clock [get_ports wb_clk_i] -name wb -period $::env(CLOCK_PERIOD)
create_clock [get_ports user_clock2] -name uclk -period 25
create_clock [get_ports ref_pad] -name refin -period 20
create_clock [get_ports pll_out] -name pll -period 8
create_clock [get_ports pll_p_ctr] -name pctr -period 20
create_clock [get_ports pll_q_ctr] -name qctr -period 20

set_clock_groups -asynchronous \
    -group [get_clocks wb] \
    -group [get_clocks uclk] \
    -group [get_clocks refin] \
    -group [get_clocks pll] \
    -group [get_clocks pctr] \
    -group [get_clocks qctr]

set_propagated_clock [all_clocks]
set_clock_uncertainty $::env(SYNTH_CLOCK_UNCERTAINTY) [get_clocks wb]
set_clock_transition $::env(SYNTH_CLOCK_TRANSITION) [get_clocks wb]
set_max_transition $::env(MAX_TRANSITION_CONSTRAINT) [current_design]
set_max_fanout $::env(MAX_FANOUT_CONSTRAINT) [current_design]
set_timing_derate -early [expr {1-$::env(SYNTH_TIMING_DERATE)}]
set_timing_derate -late [expr {1+$::env(SYNTH_TIMING_DERATE)}]

set_clock_latency -source -max 5.57 [get_clocks wb]
set_clock_latency -source -min 4.65 [get_clocks wb]
set_input_transition 0.61 [get_ports wb_clk_i]

set_input_delay [expr $::env(CLOCK_PERIOD) * 0.5] -clock [get_clocks wb] [get_ports {wb_rst_i}]

set_input_delay -max 3.89 -clock [get_clocks wb] [get_ports {wbs_adr_i[*]}]
set_input_delay -max 4.61 -clock [get_clocks wb] [get_ports {wbs_dat_i[*]}]
set_input_delay -max 3.17 -clock [get_clocks wb] [get_ports {wbs_sel_i[*]}]
set_input_delay -max 3.74 -clock [get_clocks wb] [get_ports {wbs_we_i}]
set_input_delay -max 4.13 -clock [get_clocks wb] [get_ports {wbs_stb_i}]
set_input_delay -max 4.74 -clock [get_clocks wb] [get_ports {wbs_cyc_i}]
set_input_delay -min 0.79 -clock [get_clocks wb] [get_ports {wbs_adr_i[*]}]
set_input_delay -min 1.04 -clock [get_clocks wb] [get_ports {wbs_dat_i[*]}]
set_input_delay -min 1.19 -clock [get_clocks wb] [get_ports {wbs_sel_i[*]}]
set_input_delay -min 1.65 -clock [get_clocks wb] [get_ports {wbs_we_i}]
set_input_delay -min 1.69 -clock [get_clocks wb] [get_ports {wbs_cyc_i}]
set_input_delay -min 1.86 -clock [get_clocks wb] [get_ports {wbs_stb_i}]

set_output_delay -max 3.62 -clock [get_clocks wb] [get_ports {wbs_dat_o[*]}]
set_output_delay -max 8.41 -clock [get_clocks wb] [get_ports {wbs_ack_o}]
set_output_delay -min 1.13 -clock [get_clocks wb] [get_ports {wbs_dat_o[*]}]
set_output_delay -min 1.37 -clock [get_clocks wb] [get_ports {wbs_ack_o}]
set_output_delay -max 3.0 -clock [get_clocks wb] [get_ports {user_irq[*]}]
set_output_delay -max 3.0 -clock [get_clocks wb] [get_ports {ready}]
set_output_delay -min 0.0 -clock [get_clocks wb] [get_ports {user_irq[*]}]
set_output_delay -min 0.0 -clock [get_clocks wb] [get_ports {ready}]

# Quasi-static controls. They change only while the PLL is held.
set_false_path -from [get_clocks wb] -to [get_ports {pll_p[*] pll_q[*] pll_test[*] pll_reset pll_pd pll_pd_vdd pll_icpsel[*] pll_vco_gain[*] pll_delay[*] pll_lock_wait[*] pll_trim_b}]

# Asynchronous inputs, synchronized inside the macro.
set_false_path -from [get_ports {pll_lock pll_setb}]

# Clock pins. The mux select is static during operation.
set_false_path -to [get_ports {pll_ref clk_out mon}]

set_load 0.19 [all_outputs]
