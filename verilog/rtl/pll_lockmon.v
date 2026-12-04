`default_nettype none
/*
 * Lock filter, lock timer, and the one-shot timeout. lock_raw and setb_raw
 * are asynchronous. A qualified lock is lock_raw high, the dividers nonzero,
 * the reference not stopped, and the PLL not held, for `filt` Wishbone cycles.
 *
 * LOCK_TIME counts Wishbone cycles from the release until the first
 * qualified lock of that run. It clears on the next hold.
 */

module pll_lockmon (
    input clk,
    input rst,
    input lock_raw,
    input setb_raw,
    input running,
    input valid,
    input [15:0] filt,
    input [15:0] tmo,
    input clr_lost,
    input clr_to,
    input clr_acq,
    output lock_s,
    output setb_s,
    output reg lock_q,
    output reg lost,
    output reg timed_out,
    output reg acq,
    output reg [23:0] lock_time
);
    wire lock_ok;
    wire [15:0] need;
    wire [15:0] limit;
    wire reached;
    wire set_lost;
    wire set_acq;
    reg [15:0] streak;
    reg [15:0] waited;
    reg timing;
    reg set_to;

    cdc_sync2 u_lock (
        .clk(clk),
        .rst(rst),
        .d(lock_raw),
        .q(lock_s)
    );

    cdc_sync2 u_setb (
        .clk(clk),
        .rst(rst),
        .d(setb_raw),
        .q(setb_s)
    );

    assign need = (filt == 16'd0) ? 16'd1 : filt;
    assign limit = (tmo == 16'd0) ? 16'd1 : tmo;
    assign lock_ok = lock_s & valid & running;
    assign reached = lock_ok && (streak >= (need - 16'd1));
    assign set_lost = lock_q & !reached;
    assign set_acq = running & reached & !lock_q;

    always @(posedge clk) begin
        if (rst) begin
            streak <= 16'd0;
            waited <= 16'd0;
            timing <= 1'b0;
            lock_q <= 1'b0;
            lost <= 1'b0;
            timed_out <= 1'b0;
            acq <= 1'b0;
            lock_time <= 24'd0;
            set_to <= 1'b0;
        end else begin
            if (!running) begin
                streak <= 16'd0;
                waited <= 16'd0;
                timing <= 1'b0;
                lock_q <= 1'b0;
                lock_time <= 24'd0;
                set_to <= 1'b0;
            end else if (reached) begin
                streak <= need;
                lock_q <= 1'b1;
                timing <= 1'b0;
                set_to <= 1'b0;
            end else begin
                lock_q <= 1'b0;
                streak <= lock_ok ? (streak + 16'd1) : 16'd0;
                if (!timing && !lock_q && !timed_out && !set_to) begin
                    timing <= 1'b1;
                    waited <= 16'd0;
                    set_to <= 1'b0;
                end else if (timing) begin
                    if (lock_time != 24'hFFFFFF)
                        lock_time <= lock_time + 24'd1;
                    if (waited + 16'd1 >= limit) begin
                        set_to <= 1'b1;
                        timing <= 1'b0;
                    end else begin
                        waited <= waited + 16'd1;
                        set_to <= 1'b0;
                    end
                end else begin
                    set_to <= 1'b0;
                end
            end

            lost <= ((lost | set_lost) & ~clr_lost) | set_lost;
            timed_out <= ((timed_out | set_to) & ~clr_to) | set_to;
            acq <= ((acq | set_acq) & ~clr_acq) | set_acq;
        end
    end
endmodule

`default_nettype wire
