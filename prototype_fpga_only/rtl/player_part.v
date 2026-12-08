`timescale 1ns / 1ps
module player_part(input P4,P3,P2,P1,
                   input clk,
                   input start,
                   input reset,
                   input display_select,
                   output [3:0]one_hot_encoded_p4,
                   output [3:0]one_hot_encoded_p3,
                   output [3:0]one_hot_encoded_p2,
                   output [3:0]one_hot_encoded_p1);
    // FIX: Enable(start | reset): reset must also clear these flip-flops while 'start' is low
    // (with Enable(start) a reset pressed between questions left the old presses latched)
    wire latch_p1, latch_p2, latch_p3, latch_p4;         
    sr_flip_flop_enabled input_latch_4(.clk(clk),.S(P4),.R(reset),.Enable(start | reset),.Q(latch_p4),.Q_bar());
    sr_flip_flop_enabled input_latch_3(.clk(clk),.S(P3),.R(reset),.Enable(start | reset),.Q(latch_p3),.Q_bar());
    sr_flip_flop_enabled input_latch_2(.clk(clk),.S(P2),.R(reset),.Enable(start | reset),.Q(latch_p2),.Q_bar());
    sr_flip_flop_enabled input_latch_1(.clk(clk),.S(P1),.R(reset),.Enable(start | reset),.Q(latch_p1),.Q_bar());
    
    wire one, two, three, four;
    custom_number_of_1s_decoder custom_decoder(.P1(latch_p1),
                                               .P2(latch_p2),
                                               .P3(latch_p3),
                                               .P4(latch_p4),
                                               .one(one),
                                               .two(two),
                                               .three(three),
                                               .four(four));
    player_order_decider p1_order_decider(latch_p1,
                            one,
                            two,
                            three,
                            four,
                            reset, clk,
                            one_hot_encoded_p1);
                            
    player_order_decider p2_order_decider(latch_p2,
                            one,
                            two,
                            three,
                            four,
                            reset, clk,
                            one_hot_encoded_p2);
    player_order_decider p3_order_decider(latch_p3,
                            one,
                            two,
                            three,
                            four,
                            reset, clk,
                            one_hot_encoded_p3);
                            
    player_order_decider p4_order_decider(latch_p4,
                            one,
                            two,
                            three,
                            four,
                            reset, clk,
                            one_hot_encoded_p4);                           

endmodule