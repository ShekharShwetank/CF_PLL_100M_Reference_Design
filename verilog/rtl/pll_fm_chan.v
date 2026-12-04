`default_nettype none
/*
 * Counts posedges of clk while `gate` is high. gate is a Wishbone-domain
 * level. The count freezes when the synced gate falls, which is before the
 * Wishbone domain observes that fall through its own synchronizer.
 */

module pll_fm_chan (
    input clk,
    input rst,
    input gate,
    output reg [23:0] count,
    output gate_s
);
    reg g0;
    reg g1;
    reg g2;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            g0 <= 1'b0;
            g1 <= 1'b0;
            g2 <= 1'b0;
            count <= 24'd0;
        end else begin
            g0 <= gate;
            g1 <= g0;
            g2 <= g1;
            if (g1 && !g2)
                count <= 24'd1;
            else if (g1 && count != 24'hFFFFFF)
                count <= count + 24'd1;
        end
    end

    assign gate_s = g1;
endmodule

`default_nettype wire
