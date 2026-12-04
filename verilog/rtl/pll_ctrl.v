`default_nettype none
/*
 * pll_ctrl — Wishbone front end for CF_PLL_100M.
 *
 * Firmware writes the reference, the dividers, and the analog controls,
 * then releases power-down and reset. Hardware copies those staged values
 * onto the pins only while the PLL is held (pd, pd_vdd, or reset). The
 * lock filter, the lock timer, and the frequency meter run on wb_clk_i.
 *
 * CTRL reset is 0x00010007: pd, pd_vdd, reset, and the READY pin.
 * DIV reset is 0x00000E23: p = 35, q = 14 (100 MHz from a 40 MHz reference).
 * ANA reset is 0x00100001: icpsel = 1, trim_b = 1.
 *
 * Register word offsets from 0x3000_0000:
 *  0 ID  1 CTRL  2 DIV  3 ANA  4 ACTIVE  5 STATUS  6 IRQ_EN
 *  7 LOCK_FILTER  8 LOCK_TIMEOUT  9 LOCK_TIME
 * 10 FM_CTRL  11 FM_WIN  12 FM_MIN  13 FM_MAX
 * 14 FM_PLL  15 FM_REF  16 FM_PCTR  17 FM_QCTR  18 CLKOUT_DIV
 */

module pll_ctrl (
`ifdef USE_POWER_PINS
    inout vccd1,
    inout vssd1,
`endif
    input wb_clk_i,
    /* verilator lint_off SYNCASYNCNET */
    input wb_rst_i,
    /* verilator lint_on SYNCASYNCNET */
    input wbs_stb_i,
    input wbs_cyc_i,
    input wbs_we_i,
    input [3:0] wbs_sel_i,
    input [31:0] wbs_dat_i,
    input [31:0] wbs_adr_i,
    output reg wbs_ack_o,
    output reg [31:0] wbs_dat_o,

    input user_clock2,
    input ref_pad,
    output clk_out,
    output ready,
    output mon,
    output [2:0] user_irq,

    output [7:0] pll_p,
    output [3:0] pll_q,
    output pll_ref,
    output [2:0] pll_test,
    output pll_reset,
    output pll_pd,
    output pll_pd_vdd,
    output [2:0] pll_icpsel,
    output [1:0] pll_vco_gain,
    output [1:0] pll_delay,
    output [1:0] pll_lock_wait,
    output pll_trim_b,
    input pll_lock,
    input pll_setb,
    input pll_out,
    input pll_p_ctr,
    input pll_q_ctr
);
    localparam [5:0] W_ID      = 6'd0;
    localparam [5:0] W_CTRL    = 6'd1;
    localparam [5:0] W_DIV     = 6'd2;
    localparam [5:0] W_ANA     = 6'd3;
    localparam [5:0] W_ACTIVE  = 6'd4;
    localparam [5:0] W_STATUS  = 6'd5;
    localparam [5:0] W_IRQ     = 6'd6;
    localparam [5:0] W_FILT    = 6'd7;
    localparam [5:0] W_TMO     = 6'd8;
    localparam [5:0] W_TIME    = 6'd9;
    localparam [5:0] W_FM      = 6'd10;
    localparam [5:0] W_WIN     = 6'd11;
    localparam [5:0] W_MIN     = 6'd12;
    localparam [5:0] W_MAX     = 6'd13;
    localparam [5:0] W_CPLL    = 6'd14;
    localparam [5:0] W_CREF    = 6'd15;
    localparam [5:0] W_CP      = 6'd16;
    localparam [5:0] W_CQ      = 6'd17;
    localparam [5:0] W_CDIV    = 6'd18;

    localparam [31:0] CTRL_RST = 32'h00010007;
    localparam [7:0]  P_RST    = 8'd35;
    localparam [3:0]  Q_RST    = 4'd14;
    localparam [20:0] ANA_RST  = 21'h100001;

    wire wb_req;
    wire csr_hit;
    wire [5:0] word;
    wire held;
    wire running;
    wire valid;
    wire cfg_pending;
    wire lock_s;
    wire setb_s;
    wire lock_q;
    wire lost;
    wire timed_out;
    wire acq;
    wire [23:0] lock_time;
    wire fm_busy;
    wire fm_gate;
    wire fm_done;
    wire freq_ok;
    wire freq_err;
    wire [3:0] ch_dead;
    wire [23:0] c_pll;
    wire [23:0] c_ref;
    wire [23:0] c_p;
    wire [23:0] c_q;
    wire pll_ready;
    wire [31:0] status;
    wire mon_src;
    reg [31:0] rdata;

    reg pd;
    reg pd_vdd;
    reg core_reset;
    reg clkout_en;
    reg mon_en;
    reg [2:0] mon_sel;
    reg ready_pin_en;
    reg ready_freq_en;
    reg [1:0] ref_stg;
    reg [1:0] ref_act;
    reg [7:0] p_stg;
    reg [7:0] p_act;
    reg [3:0] q_stg;
    reg [3:0] q_act;
    reg [20:0] ana_stg;
    reg [20:0] ana_act;
    reg [15:0] filt;
    reg [15:0] tmo;
    reg cont;
    reg cmp_en;
    reg fm_start;
    reg [15:0] fm_win;
    reg [23:0] fm_min;
    reg [23:0] fm_max;
    reg [7:0] clk_div;
    reg [4:0] irq_en;

    assign wb_req = wbs_stb_i & wbs_cyc_i & ~wbs_ack_o;
    assign word = wbs_adr_i[7:2];
    assign csr_hit = (wbs_adr_i[31:8] == 24'h300000) && (word <= W_CDIV);
    assign held = pd | pd_vdd | core_reset;
    assign running = ~held;
    assign valid = (p_act != 8'd0) && (q_act != 4'd0) && (ref_act != 2'b11);
    assign cfg_pending =
        (p_stg != p_act) || (q_stg != q_act) || (ref_stg != ref_act) ||
        (ana_stg != ana_act);
    assign pll_ready = lock_q & running & ~lost & (freq_ok | ~ready_freq_en);
    assign ready = ready_pin_en & pll_ready;

    assign status = {
        11'd0,
        acq, freq_err, fm_done, timed_out, lost,
        4'd0,
        ch_dead,
        freq_ok, fm_busy, cfg_pending, held, setb_s, pll_ready, lock_q, lock_s
    };

    assign mon_src =
        (mon_sel == 3'd0) ? pll_lock :
        (mon_sel == 3'd1) ? pll_setb :
        (mon_sel == 3'd2) ? pll_p_ctr :
        (mon_sel == 3'd3) ? pll_q_ctr :
        (mon_sel == 3'd4) ? pll_ref :
        (mon_sel == 3'd5) ? pll_ready :
        (mon_sel == 3'd6) ? fm_gate :
        1'b0;
    assign mon = mon_en & mon_src;

    assign user_irq[0] = |(status[20:16] & irq_en);
    assign user_irq[2:1] = 2'b00;

    assign pll_p = p_act;
    assign pll_q = q_act;
    assign pll_reset = core_reset;
    assign pll_pd = pd;
    assign pll_pd_vdd = pd_vdd;
    assign pll_icpsel = ana_act[2:0];
    assign pll_vco_gain = ana_act[4:3];
    assign pll_delay = ana_act[6:5];
    assign pll_lock_wait = ana_act[8:7];
    assign pll_test = ana_act[18:16];
    assign pll_trim_b = ana_act[20];

    pll_refmux u_ref (
`ifdef USE_POWER_PINS
        .vccd1(vccd1),
        .vssd1(vssd1),
`endif
        .wb_clk(wb_clk_i),
        .user_clk(user_clock2),
        .ref_pad(ref_pad),
        .sel(ref_act),
        .ref_o(pll_ref)
    );

    pll_lockmon u_lock (
        .clk(wb_clk_i),
        .rst(wb_rst_i),
        .lock_raw(pll_lock),
        .setb_raw(pll_setb),
        .running(running),
        .valid(valid),
        .filt(filt),
        .tmo(tmo),
        .clr_lost(wb_req & wbs_we_i & csr_hit & (word == W_STATUS) & wbs_dat_i[16]),
        .clr_to(wb_req & wbs_we_i & csr_hit & (word == W_STATUS) & wbs_dat_i[17]),
        .clr_acq(wb_req & wbs_we_i & csr_hit & (word == W_STATUS) & wbs_dat_i[20]),
        .lock_s(lock_s),
        .setb_s(setb_s),
        .lock_q(lock_q),
        .lost(lost),
        .timed_out(timed_out),
        .acq(acq),
        .lock_time(lock_time)
    );

    pll_freqmeter u_fm (
        .clk(wb_clk_i),
        .rst(wb_rst_i),
        .start(fm_start),
        .cont(cont),
        .cmp_en(cmp_en),
        .win(fm_win),
        .fmin(fm_min),
        .fmax(fm_max),
        .clr_done(wb_req & wbs_we_i & csr_hit & (word == W_STATUS) & wbs_dat_i[18]),
        .clr_err(wb_req & wbs_we_i & csr_hit & (word == W_STATUS) & wbs_dat_i[19]),
        .clk_pll(pll_out),
        .clk_ref(pll_ref),
        .clk_p(pll_p_ctr),
        .clk_q(pll_q_ctr),
        .busy(fm_busy),
        .gate(fm_gate),
        .fm_done(fm_done),
        .freq_ok(freq_ok),
        .freq_err(freq_err),
        .ch_dead(ch_dead),
        .count_pll(c_pll),
        .count_ref(c_ref),
        .count_p(c_p),
        .count_q(c_q)
    );

    pll_clkdiv u_div (
        .clk(pll_out),
        .rst(wb_rst_i),
        .en(clkout_en),
        .div(clk_div),
        .clk_out(clk_out)
    );

    always @(*) begin
        rdata = 32'd0;
        if (csr_hit) begin
            case (word)
                W_ID:     rdata = 32'h504C4C01;
                W_CTRL:   rdata = {14'd0, ready_freq_en, ready_pin_en, 1'b0,
                                   mon_sel, 2'b00, mon_en, clkout_en, 2'b00,
                                   ref_stg, 1'b0, core_reset, pd_vdd, pd};
                W_DIV:    rdata = {20'd0, q_stg, p_stg};
                W_ANA:    rdata = {11'd0, ana_stg};
                W_ACTIVE: rdata = {15'd0, held, 2'b00, ref_act, q_act, p_act};
                W_STATUS: rdata = status;
                W_IRQ:    rdata = {11'd0, irq_en, 16'd0};
                W_FILT:   rdata = {16'd0, filt};
                W_TMO:    rdata = {16'd0, tmo};
                W_TIME:   rdata = {8'd0, lock_time};
                W_FM:     rdata = {29'd0, cmp_en, cont, 1'b0};
                W_WIN:    rdata = {16'd0, fm_win};
                W_MIN:    rdata = {8'd0, fm_min};
                W_MAX:    rdata = {8'd0, fm_max};
                W_CPLL:   rdata = {8'd0, c_pll};
                W_CREF:   rdata = {8'd0, c_ref};
                W_CP:     rdata = {8'd0, c_p};
                W_CQ:     rdata = {8'd0, c_q};
                W_CDIV:   rdata = {24'd0, clk_div};
                default:  rdata = 32'd0;
            endcase
        end
    end

    always @(posedge wb_clk_i) begin
        if (wb_rst_i) begin
            wbs_ack_o <= 1'b0;
            wbs_dat_o <= 32'd0;
            pd <= 1'b1;
            pd_vdd <= 1'b1;
            core_reset <= 1'b1;
            clkout_en <= 1'b0;
            mon_en <= 1'b0;
            mon_sel <= 3'd0;
            ready_pin_en <= 1'b1;
            ready_freq_en <= 1'b0;
            ref_stg <= 2'b00;
            ref_act <= 2'b00;
            p_stg <= P_RST;
            p_act <= P_RST;
            q_stg <= Q_RST;
            q_act <= Q_RST;
            ana_stg <= ANA_RST;
            ana_act <= ANA_RST;
            filt <= 16'd256;
            tmo <= 16'd16384;
            cont <= 1'b0;
            cmp_en <= 1'b0;
            fm_start <= 1'b0;
            fm_win <= 16'd4000;
            fm_min <= 24'd0;
            fm_max <= 24'd0;
            clk_div <= 8'd1;
            irq_en <= 5'd0;
        end else begin
            wbs_ack_o <= wb_req;
            fm_start <= 1'b0;
            if (wb_req)
                wbs_dat_o <= rdata;
            if (wb_req && wbs_we_i && csr_hit) begin
                case (word)
                    W_CTRL: begin
                        pd <= wbs_dat_i[0];
                        pd_vdd <= wbs_dat_i[1];
                        core_reset <= wbs_dat_i[2];
                        ref_stg <= wbs_dat_i[5:4];
                        clkout_en <= wbs_dat_i[8];
                        mon_en <= wbs_dat_i[9];
                        mon_sel <= wbs_dat_i[14:12];
                        ready_pin_en <= wbs_dat_i[16];
                        ready_freq_en <= wbs_dat_i[17];
                    end
                    W_DIV: begin
                        p_stg <= wbs_dat_i[7:0];
                        q_stg <= wbs_dat_i[11:8];
                    end
                    W_ANA: ana_stg <= wbs_dat_i[20:0];
                    W_IRQ: irq_en <= wbs_dat_i[20:16];
                    W_FILT: filt <= wbs_dat_i[15:0];
                    W_TMO: tmo <= wbs_dat_i[15:0];
                    W_FM: begin
                        cont <= wbs_dat_i[1];
                        cmp_en <= wbs_dat_i[2];
                        if (wbs_dat_i[0] && !fm_busy)
                            fm_start <= 1'b1;
                    end
                    W_WIN: fm_win <= wbs_dat_i[15:0];
                    W_MIN: fm_min <= wbs_dat_i[23:0];
                    W_MAX: fm_max <= wbs_dat_i[23:0];
                    W_CDIV: clk_div <= wbs_dat_i[7:0];
                    default: ;
                endcase
            end
            if (pd | pd_vdd | core_reset) begin
                p_act <= (wb_req && wbs_we_i && csr_hit && word == W_DIV) ?
                    wbs_dat_i[7:0] : p_stg;
                q_act <= (wb_req && wbs_we_i && csr_hit && word == W_DIV) ?
                    wbs_dat_i[11:8] : q_stg;
                ref_act <= (wb_req && wbs_we_i && csr_hit && word == W_CTRL) ?
                    wbs_dat_i[5:4] : ref_stg;
                ana_act <= (wb_req && wbs_we_i && csr_hit && word == W_ANA) ?
                    wbs_dat_i[20:0] : ana_stg;
            end
        end
    end

`ifndef SYNTHESIS
    always @(posedge wb_clk_i) begin
        if (!wb_rst_i && held && pll_ready !== 1'b0)
            $error("pll_ready high while the PLL is held");
        if (!wb_rst_i && (p_stg != p_act || q_stg != q_act || ref_stg != ref_act) &&
                cfg_pending !== 1'b1)
            $error("cfg_pending did not track a staged divider");
    end
`endif

    wire _unused = &{1'b0, wbs_sel_i, wbs_adr_i[1:0], CTRL_RST};
endmodule

`default_nettype wire
