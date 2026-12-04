`default_nettype none
/*
 * Four frequency counters sharing one Wishbone-domain gate.
 *
 * The gate is high for `win` Wishbone cycles. Each channel counts in its
 * own clock. The gate is echoed back through two Wishbone flops. A channel
 * that never echoes within FM_DEAD Wishbone cycles is marked dead and
 * reads 0. 2048 cycles is long enough for two periods of a ~40 kHz monitor
 * and still flags a stopped clock well inside a normal measurement.
 *
 * The captured count is sampled only after the echo has fallen, so the
 * multi-bit bus is stable.
 */

module pll_freqmeter (
    input clk,
    input rst,
    input start,
    input cont,
    input cmp_en,
    input [15:0] win,
    input [23:0] fmin,
    input [23:0] fmax,
    input clr_done,
    input clr_err,
    input clk_pll,
    input clk_ref,
    input clk_p,
    input clk_q,
    output reg busy,
    output reg gate,
    output reg fm_done,
    output reg freq_ok,
    output reg freq_err,
    output [3:0] ch_dead,
    output reg [23:0] count_pll,
    output reg [23:0] count_ref,
    output reg [23:0] count_p,
    output reg [23:0] count_q
);
    localparam [1:0] S_RISE = 2'd0;
    localparam [1:0] S_FALL = 2'd1;
    localparam [1:0] S_DONE = 2'd2;
    localparam [15:0] FM_DEAD = 16'd2048;

    wire [15:0] win_n;
    wire [3:0] echo;
    wire [3:0] gate_s;
    wire [23:0] live_pll;
    wire [23:0] live_ref;
    wire [23:0] live_p;
    wire [23:0] live_q;
    wire all_done;
    reg [15:0] remain;
    reg [1:0] st0, st1, st2, st3;
    reg [15:0] dead0, dead1, dead2, dead3;
    reg raw_dead0, raw_dead1, raw_dead2, raw_dead3;

    assign win_n = (win == 16'd0) ? 16'd1 : win;
    assign all_done = busy && !gate &&
        (st0 == S_DONE) && (st1 == S_DONE) && (st2 == S_DONE) && (st3 == S_DONE);
    assign ch_dead = {raw_dead3, raw_dead2, raw_dead1, raw_dead0};

    pll_fm_chan u_pll (
        .clk(clk_pll), .rst(rst), .gate(gate), .count(live_pll), .gate_s(gate_s[0])
    );
    pll_fm_chan u_ref (
        .clk(clk_ref), .rst(rst), .gate(gate), .count(live_ref), .gate_s(gate_s[1])
    );
    pll_fm_chan u_p (
        .clk(clk_p), .rst(rst), .gate(gate), .count(live_p), .gate_s(gate_s[2])
    );
    pll_fm_chan u_q (
        .clk(clk_q), .rst(rst), .gate(gate), .count(live_q), .gate_s(gate_s[3])
    );

    cdc_sync2 u_e0 (.clk(clk), .rst(rst), .d(gate_s[0]), .q(echo[0]));
    cdc_sync2 u_e1 (.clk(clk), .rst(rst), .d(gate_s[1]), .q(echo[1]));
    cdc_sync2 u_e2 (.clk(clk), .rst(rst), .d(gate_s[2]), .q(echo[2]));
    cdc_sync2 u_e3 (.clk(clk), .rst(rst), .d(gate_s[3]), .q(echo[3]));

    always @(posedge clk) begin
        if (rst) begin
            busy <= 1'b0;
            gate <= 1'b0;
            remain <= 16'd0;
            st0 <= S_DONE;
            st1 <= S_DONE;
            st2 <= S_DONE;
            st3 <= S_DONE;
            dead0 <= 16'd0;
            dead1 <= 16'd0;
            dead2 <= 16'd0;
            dead3 <= 16'd0;
            raw_dead0 <= 1'b0;
            raw_dead1 <= 1'b0;
            raw_dead2 <= 1'b0;
            raw_dead3 <= 1'b0;
            count_pll <= 24'd0;
            count_ref <= 24'd0;
            count_p <= 24'd0;
            count_q <= 24'd0;
            fm_done <= 1'b0;
            freq_ok <= 1'b0;
            freq_err <= 1'b0;
        end else if (all_done) begin
            fm_done <= 1'b1;
            if (cmp_en && !raw_dead0 && (count_pll >= fmin) && (count_pll <= fmax))
                freq_ok <= 1'b1;
            else if (cmp_en) begin
                freq_ok <= 1'b0;
                freq_err <= 1'b1;
            end else
                freq_ok <= 1'b0;
            if (cont) begin
                busy <= 1'b1;
                gate <= 1'b1;
                remain <= win_n;
                st0 <= S_RISE;
                st1 <= S_RISE;
                st2 <= S_RISE;
                st3 <= S_RISE;
                dead0 <= 16'd0;
                dead1 <= 16'd0;
                dead2 <= 16'd0;
                dead3 <= 16'd0;
                raw_dead0 <= 1'b0;
                raw_dead1 <= 1'b0;
                raw_dead2 <= 1'b0;
                raw_dead3 <= 1'b0;
            end else
                busy <= 1'b0;
        end else if (start && !busy) begin
            busy <= 1'b1;
            gate <= 1'b1;
            remain <= win_n;
            st0 <= S_RISE;
            st1 <= S_RISE;
            st2 <= S_RISE;
            st3 <= S_RISE;
            dead0 <= 16'd0;
            dead1 <= 16'd0;
            dead2 <= 16'd0;
            dead3 <= 16'd0;
            raw_dead0 <= 1'b0;
            raw_dead1 <= 1'b0;
            raw_dead2 <= 1'b0;
            raw_dead3 <= 1'b0;
            fm_done <= (fm_done & ~clr_done);
            freq_err <= (freq_err & ~clr_err);
        end else begin
            if (gate) begin
                if (remain <= 16'd1)
                    gate <= 1'b0;
                else
                    remain <= remain - 16'd1;
            end

            if (st0 == S_RISE) begin
                if (echo[0]) begin
                    st0 <= S_FALL;
                    dead0 <= 16'd0;
                end else if (dead0 + 16'd1 >= FM_DEAD) begin
                    st0 <= S_DONE;
                    raw_dead0 <= 1'b1;
                    count_pll <= 24'd0;
                end else dead0 <= dead0 + 16'd1;
            end else if (st0 == S_FALL) begin
                if (!echo[0]) begin
                    st0 <= S_DONE;
                    count_pll <= live_pll;
                end else if (!gate && (dead0 + 16'd1 >= FM_DEAD)) begin
                    st0 <= S_DONE;
                    raw_dead0 <= 1'b1;
                    count_pll <= 24'd0;
                end else if (!gate) dead0 <= dead0 + 16'd1;
            end

            if (st1 == S_RISE) begin
                if (echo[1]) begin
                    st1 <= S_FALL;
                    dead1 <= 16'd0;
                end else if (dead1 + 16'd1 >= FM_DEAD) begin
                    st1 <= S_DONE;
                    raw_dead1 <= 1'b1;
                    count_ref <= 24'd0;
                end else dead1 <= dead1 + 16'd1;
            end else if (st1 == S_FALL) begin
                if (!echo[1]) begin
                    st1 <= S_DONE;
                    count_ref <= live_ref;
                end else if (!gate && (dead1 + 16'd1 >= FM_DEAD)) begin
                    st1 <= S_DONE;
                    raw_dead1 <= 1'b1;
                    count_ref <= 24'd0;
                end else if (!gate) dead1 <= dead1 + 16'd1;
            end

            if (st2 == S_RISE) begin
                if (echo[2]) begin
                    st2 <= S_FALL;
                    dead2 <= 16'd0;
                end else if (dead2 + 16'd1 >= FM_DEAD) begin
                    st2 <= S_DONE;
                    raw_dead2 <= 1'b1;
                    count_p <= 24'd0;
                end else dead2 <= dead2 + 16'd1;
            end else if (st2 == S_FALL) begin
                if (!echo[2]) begin
                    st2 <= S_DONE;
                    count_p <= live_p;
                end else if (!gate && (dead2 + 16'd1 >= FM_DEAD)) begin
                    st2 <= S_DONE;
                    raw_dead2 <= 1'b1;
                    count_p <= 24'd0;
                end else if (!gate) dead2 <= dead2 + 16'd1;
            end

            if (st3 == S_RISE) begin
                if (echo[3]) begin
                    st3 <= S_FALL;
                    dead3 <= 16'd0;
                end else if (dead3 + 16'd1 >= FM_DEAD) begin
                    st3 <= S_DONE;
                    raw_dead3 <= 1'b1;
                    count_q <= 24'd0;
                end else dead3 <= dead3 + 16'd1;
            end else if (st3 == S_FALL) begin
                if (!echo[3]) begin
                    st3 <= S_DONE;
                    count_q <= live_q;
                end else if (!gate && (dead3 + 16'd1 >= FM_DEAD)) begin
                    st3 <= S_DONE;
                    raw_dead3 <= 1'b1;
                    count_q <= 24'd0;
                end else if (!gate) dead3 <= dead3 + 16'd1;
            end

            fm_done <= (fm_done & ~clr_done);
            freq_err <= (freq_err & ~clr_err);
        end
    end
endmodule

`default_nettype wire
