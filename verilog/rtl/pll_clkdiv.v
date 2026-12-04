`default_nettype none
/*
 * pll_out / (2 * (div + 1)). The divider value is captured only while the
 * output is disabled, and the pin is held low in that state, so enabling
 * it does not produce a runt pulse.
 *
 * wb_rst is asynchronous to pll_out. The flops use it as an async reset
 * because this clock may be stopped when the Wishbone reset is released.
 */

module pll_clkdiv (
    input clk,
    input rst,
    input en,
    input [7:0] div,
    output clk_out
);
    reg en_s0;
    reg en_s1;
    reg [7:0] div_q;
    reg [7:0] count;
    reg out_q;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            en_s0 <= 1'b0;
            en_s1 <= 1'b0;
            div_q <= 8'd1;
            count <= 8'd0;
            out_q <= 1'b0;
        end else begin
            en_s0 <= en;
            en_s1 <= en_s0;
            if (!en_s1) begin
                div_q <= div;
                count <= 8'd0;
                out_q <= 1'b0;
            end else if (count == div_q) begin
                count <= 8'd0;
                out_q <= ~out_q;
            end else begin
                count <= count + 8'd1;
            end
        end
    end

    assign clk_out = out_q;
endmodule

`default_nettype wire
