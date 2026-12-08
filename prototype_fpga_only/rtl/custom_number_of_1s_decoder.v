`timescale 1ns / 1ps
module custom_number_of_1s_decoder(input P1,
                                   input P2,
                                   input P3,
                                   input P4,
                                   output zero,
                                   output one,
                                   output two,
                                   output three,
                                   output four);
    wire A,B,C;
    assign A = (P1 ^ P2 ^ P3 ^ P4);
    assign B = (P1&P2)^(P1&P3)^(P1&P4)^(P2&P3)^(P2&P4)^(P3&P4);
    assign C = P1&P2&P3&P4;
    
    decoder_3_to_8 decoder(.P1(C),.P2(B),.P3(A),.Y0(zero),.Y1(one),.Y2(two),.Y3(three),.Y4(four));
    
endmodule
