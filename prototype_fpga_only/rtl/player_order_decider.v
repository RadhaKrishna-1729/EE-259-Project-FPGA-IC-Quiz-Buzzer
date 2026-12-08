`timescale 1ns / 1ps
module player_order_decider(input latch_p1,
                            input one,
                            input two,
                            input three,
                            input four,
                            input reset,
                            input clk,
                            output [3:0]one_hot_encoded);
    

    wire anded_one, anded_two, anded_three, anded_four;
    wire enable;
    
    assign anded_one = one & latch_p1;
    assign anded_two = two & latch_p1;
    assign anded_three = three & latch_p1;
    assign anded_four = four & latch_p1;

// FIX: each rank flip-flop gets ITS OWN set line. All four had .S(anded_four), so no rank was
// ever set until all four players had pressed, and then all four bits were set -> 1111.
sr_flip_flop_enabled sr_4(.clk(clk),.S(anded_four), .R(reset),.Enable(enable | reset),.Q(one_hot_encoded[3]));
sr_flip_flop_enabled sr_3(.clk(clk),.S(anded_three),.R(reset),.Enable(enable | reset),.Q(one_hot_encoded[2]));
sr_flip_flop_enabled sr_2(.clk(clk),.S(anded_two),  .R(reset),.Enable(enable | reset),.Q(one_hot_encoded[1]));
sr_flip_flop_enabled sr_1(.clk(clk),.S(anded_one),  .R(reset),.Enable(enable | reset),.Q(one_hot_encoded[0]));
    
    
    assign enable=~(|one_hot_encoded[3:0]);

endmodule