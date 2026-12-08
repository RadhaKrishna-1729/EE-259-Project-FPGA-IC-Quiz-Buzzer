`timescale 1ns / 1ps
module one_hot_to_7_segment(input [3:0]one_hot_encoded_p1,output [6:0]p1);

    assign p1[0]=~(one_hot_encoded_p1[0]|one_hot_encoded_p1[3]);
    assign p1[1]=1'b1;
    assign p1[2]=~one_hot_encoded_p1[1];
    assign p1[3]=~(one_hot_encoded_p1[0]|one_hot_encoded_p1[3]);
    assign p1[4]=~(one_hot_encoded_p1[0]|one_hot_encoded_p1[3]|one_hot_encoded_p1[2]);
    assign p1[5]=~(one_hot_encoded_p1[0]|one_hot_encoded_p1[3]|one_hot_encoded_p1[1]);
    assign p1[6]=(one_hot_encoded_p1[1]|one_hot_encoded_p1[2]|one_hot_encoded_p1[3]);
    
endmodule
