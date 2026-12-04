`default_nettype none
/*
 * Reference mux. sky130_fd_sc_hd has no clkmux cell, so this is three
 * sky130_fd_sc_hd__mux2_1 cells with keep. The select is the active
 * reference code and only changes while the PLL is held, so a glitch on
 * the switch does not reach a running PLL.
 *
 * sel 0 wb_clk, 1 user_clock2, 2 ref_pad, 3 stopped (output low).
 */

module pll_refmux (
`ifdef USE_POWER_PINS
    inout vccd1,
    inout vssd1,
`endif
    input wb_clk,
    input user_clk,
    input ref_pad,
    input [1:0] sel,
    output ref_o
);
    wire stage_a;
    wire stage_b;

    (* keep *) sky130_fd_sc_hd__mux2_1 u_wb_or_user (
        .A0(wb_clk),
        .A1(user_clk),
        .S(sel[0]),
        .X(stage_a)
`ifdef USE_POWER_PINS
        ,
        .VPWR(vccd1),
        .VGND(vssd1),
        .VPB(vccd1),
        .VNB(vssd1)
`endif
    );

    (* keep *) sky130_fd_sc_hd__mux2_1 u_or_pad (
        .A0(stage_a),
        .A1(ref_pad),
        .S(sel == 2'b10),
        .X(stage_b)
`ifdef USE_POWER_PINS
        ,
        .VPWR(vccd1),
        .VGND(vssd1),
        .VPB(vccd1),
        .VNB(vssd1)
`endif
    );

    (* keep *) sky130_fd_sc_hd__mux2_1 u_or_off (
        .A0(stage_b),
        .A1(1'b0),
        .S(sel == 2'b11),
        .X(ref_o)
`ifdef USE_POWER_PINS
        ,
        .VPWR(vccd1),
        .VGND(vssd1),
        .VPB(vccd1),
        .VNB(vssd1)
`endif
    );
endmodule

`default_nettype wire
