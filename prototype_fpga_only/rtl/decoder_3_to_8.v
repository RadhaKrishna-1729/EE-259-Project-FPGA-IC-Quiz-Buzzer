`timescale 1ns / 1ps

module decoder_3_to_8(
    input P1,
    input P2,
    input P3,
    output Y0,
    output Y1,
    output Y2,
    output Y3,
    output Y4,
    output Y5,
    output Y6,
    output Y7
);

    assign Y0 = ~P1 & ~P2 & ~P3;
    assign Y1 = ~P1 & ~P2 &  P3;
    assign Y2 = ~P1 &  P2 & ~P3;
    assign Y3 = ~P1 &  P2 &  P3;
    assign Y4 =  P1 & ~P2 & ~P3;
    assign Y5 =  P1 & ~P2 &  P3;
    assign Y6 =  P1 &  P2 & ~P3;
    assign Y7 =  P1 &  P2 &  P3;

endmodule