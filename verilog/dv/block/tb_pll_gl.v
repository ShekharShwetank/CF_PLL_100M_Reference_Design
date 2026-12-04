`timescale 1ns/1ps
`default_nettype none
/* Same ports as tb_pll_top. The controller is the hardened netlist. */
module tb_pll_gl (
    input wb_clk_i,
    input wb_rst_i,
    input wbs_stb_i,
    input wbs_cyc_i,
    input wbs_we_i,
    input [3:0] wbs_sel_i,
    input [31:0] wbs_dat_i,
    input [31:0] wbs_adr_i,
    output wbs_ack_o,
    output [31:0] wbs_dat_o,
    input user_clock2,
    input ref_pad,
    output clk_out,
    output ready,
    output mon,
    output [2:0] user_irq
);
    wire [7:0] pll_p;
    wire [3:0] pll_q;
    wire pll_ref;
    wire [2:0] pll_test;
    wire pll_reset;
    wire pll_pd;
    wire pll_pd_vdd;
    wire [2:0] pll_icpsel;
    wire [1:0] pll_vco_gain;
    wire [1:0] pll_delay;
    wire [1:0] pll_lock_wait;
    wire pll_trim_b;
    wire pll_lock;
    wire pll_setb;
    wire pll_out;
    wire pll_p_ctr;
    wire pll_q_ctr;
    wire vccd1;
    wire vssd1;

    assign vccd1 = 1'b1;
    assign vssd1 = 1'b0;

    pll_ctrl u_ctrl (
        .vccd1(vccd1),
        .vssd1(vssd1),
        .wb_clk_i(wb_clk_i),
        .wb_rst_i(wb_rst_i),
        .wbs_stb_i(wbs_stb_i),
        .wbs_cyc_i(wbs_cyc_i),
        .wbs_we_i(wbs_we_i),
        .wbs_sel_i(wbs_sel_i),
        .wbs_dat_i(wbs_dat_i),
        .wbs_adr_i(wbs_adr_i),
        .wbs_ack_o(wbs_ack_o),
        .wbs_dat_o(wbs_dat_o),
        .user_clock2(user_clock2),
        .ref_pad(ref_pad),
        .clk_out(clk_out),
        .ready(ready),
        .mon(mon),
        .user_irq(user_irq),
        .pll_p(pll_p),
        .pll_q(pll_q),
        .pll_ref(pll_ref),
        .pll_test(pll_test),
        .pll_reset(pll_reset),
        .pll_pd(pll_pd),
        .pll_pd_vdd(pll_pd_vdd),
        .pll_icpsel(pll_icpsel),
        .pll_vco_gain(pll_vco_gain),
        .pll_delay(pll_delay),
        .pll_lock_wait(pll_lock_wait),
        .pll_trim_b(pll_trim_b),
        .pll_lock(pll_lock),
        .pll_setb(pll_setb),
        .pll_out(pll_out),
        .pll_p_ctr(pll_p_ctr),
        .pll_q_ctr(pll_q_ctr)
    );

    CF_PLL_100M u_pll (
        .vpwr(1'b1),
        .vgnd(1'b0),
        .p(pll_p),
        .q(pll_q),
`ifdef CF_PLL_SIM
        .ref_pin(pll_ref),
`else
        .ref(pll_ref),
`endif
        .test(pll_test),
        .reset(pll_reset),
        .pd(pll_pd),
        .pd_vdd(pll_pd_vdd),
        .icpsel(pll_icpsel),
        .i_in(1'b0),
        .vco_gain(pll_vco_gain),
        .VctrlIO(),
        .delay(pll_delay),
        .lock_wait(pll_lock_wait),
        .vpwr_int(1'b1),
        .lock_out(pll_lock),
        .setb_buf(pll_setb),
        .pll_out(pll_out),
        .p_ctr_out(pll_p_ctr),
        .q_ctr_out(pll_q_ctr),
        .trim_b(pll_trim_b)
    );
endmodule
`default_nettype wire
