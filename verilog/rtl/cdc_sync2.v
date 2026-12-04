`default_nettype none
/*
 * Two flip-flops. The destination clock resets them. The input is asynchronous.
 */

module cdc_sync2 (
    input clk,
    input rst,
    input d,
    output q
);
    reg s0;
    reg s1;

    always @(posedge clk) begin
        if (rst) begin
            s0 <= 1'b0;
            s1 <= 1'b0;
        end else begin
            s0 <= d;
            s1 <= s0;
        end
    end

    assign q = s1;
endmodule

`default_nettype wire
