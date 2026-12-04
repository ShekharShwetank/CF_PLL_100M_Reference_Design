`default_nettype none
/*
 * user_project_wrapper — CF_PLL_100M reference design.
 *
 * pll_ctrl and CF_PLL_100M are hard macros. This wrapper is synthesized:
 * tie cells and the clock tree live here. The PLL reference is selected
 * inside pll_ctrl from wb_clk_i, user_clock2, or GPIO 36.
 *
 * GPIO 31 MON, 32 READY, 37 CLK_OUT are outputs. GPIO 36 REF_IN is the
 * external reference. analog_io[26], [27], and [28] are i_in, VctrlIO,
 * and vpwr_int (GPIO 33, 34, and 35).
 */

module user_project_wrapper #(
    parameter BITS = 32
) (
`ifdef USE_POWER_PINS
    inout vdda1,
    inout vdda2,
    inout vssa1,
    inout vssa2,
    inout vccd1,
    inout vccd2,
    inout vssd1,
    inout vssd2,
`endif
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

    input  [127:0] la_data_in,
    output [127:0] la_data_out,
    input  [127:0] la_oenb,

    input  [`MPRJ_IO_PADS-1:0] io_in,
    output [`MPRJ_IO_PADS-1:0] io_out,
    output [`MPRJ_IO_PADS-1:0] io_oeb,

    inout [`MPRJ_IO_PADS-10:0] analog_io,

    input   user_clock2,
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
    wire clk_out;
    wire ready;
    wire mon;

    assign la_data_out = 128'h0;

    assign io_out[30:0] = 31'h0;
    assign io_out[31] = mon;
    assign io_out[32] = ready;
    assign io_out[36:33] = 4'h0;
    assign io_out[37] = clk_out;

    assign io_oeb[30:0] = 31'h7FFFFFFF;
    assign io_oeb[31] = 1'b0;
    assign io_oeb[32] = 1'b0;
    assign io_oeb[36:33] = 4'hF;
    assign io_oeb[37] = 1'b0;

    pll_ctrl u_pll_ctrl (
`ifdef USE_POWER_PINS
        .vccd1(vccd1),
        .vssd1(vssd1),
`endif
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
        .ref_pad(io_in[36]),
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

    CF_PLL_100M u_cf_pll_100m (
`ifdef USE_POWER_PINS
        .vpwr(vccd1),
        .vgnd(vssd1),
`else
        .vpwr(1'b1),
        .vgnd(1'b0),
`endif
        .p(pll_p),
        .q(pll_q),
`ifdef CF_PLL_SIM
        .ref_pin(pll_ref),
`else
        .\ref (pll_ref),
`endif
        .test(pll_test),
        .reset(pll_reset),
        .pd(pll_pd),
        .pd_vdd(pll_pd_vdd),
        .icpsel(pll_icpsel),
        .i_in(analog_io[26]),
        .vco_gain(pll_vco_gain),
        .VctrlIO(analog_io[27]),
        .delay(pll_delay),
        .lock_wait(pll_lock_wait),
        .vpwr_int(analog_io[28]),
        .lock_out(pll_lock),
        .setb_buf(pll_setb),
        .pll_out(pll_out),
        .p_ctr_out(pll_p_ctr),
        .q_ctr_out(pll_q_ctr),
        .trim_b(pll_trim_b)
    );

    // Inputs with no receiver. A kept diode is the device the OEB check
    // requires on io_in. Outputs 31, 32, and 37, and REF_IN on 36, are
    // not tied: 36 already drives pll_ctrl. Analog GPIOs 33-35 must not
    // have a device on io_in. The PLL leaf is a black box, so the check
    // does not see i_in, VctrlIO, or vpwr_int. The diode on analog_io is
    // the connection it counts.
    genvar gpio_tie_i;
    generate
        for (gpio_tie_i = 8; gpio_tie_i < 31; gpio_tie_i = gpio_tie_i + 1) begin : gpio_in_tie
            /* verilator lint_off PINMISSING */
            (* keep, dont_touch *) sky130_fd_sc_hd__diode_2 u_diode (
                .DIODE(io_in[gpio_tie_i])
            );
            /* verilator lint_on PINMISSING */
        end
    endgenerate

    /* verilator lint_off PINMISSING */
    (* keep, dont_touch *) sky130_fd_sc_hd__diode_2 u_ana_iin (
        .DIODE(analog_io[26])
    );
    (* keep, dont_touch *) sky130_fd_sc_hd__diode_2 u_ana_vctrl (
        .DIODE(analog_io[27])
    );
    (* keep, dont_touch *) sky130_fd_sc_hd__diode_2 u_ana_vpwr (
        .DIODE(analog_io[28])
    );
    /* verilator lint_on PINMISSING */

    wire _unused = &{1'b0, la_data_in, la_oenb, io_in[35:0], io_in[37], BITS};
endmodule

`default_nettype wire
