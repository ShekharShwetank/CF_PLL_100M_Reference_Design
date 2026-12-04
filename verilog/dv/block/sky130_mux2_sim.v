`default_nettype none
/* Behavioral stand-in for the block-level sim. OpenLane uses the PDK cell. */
module sky130_fd_sc_hd__mux2_1 (
    X,
    A0,
    A1,
    S
);
    output X;
    input A0;
    input A1;
    input S;
    assign X = S ? A1 : A0;
endmodule
`default_nettype wire
