`timescale 1ns / 1ps
`default_nettype none
//==============================================================================
//  top_module : player_part (exports one-hot ranks) -> quizmaster_part
//
//  FIX: the four 4-bit wires p1_order..p4_order were not declared. Verilog then
//  makes them 1-bit implicit nets, so only bit 0 (rank "1") reached the
//  quizmaster and ranks 2, 3 and 4 were silently dropped.
//  `default_nettype none` below turns that kind of typo into a compile error.
//==============================================================================
module top_module #(
    parameter DEBOUNCE_BITS  = 16,
    parameter SCAN_BITS      = 13,
    parameter HELLO_BITS     = 25,
    parameter ZERO_AS_DASH   = 1,
    parameter SEG_ACTIVE_LOW = 0
)(
    input  wire        reset_player_order,
    input  wire        reset_game,
    input  wire        P1, P2, P3, P4,
    input  wire        start,
    input  wire        display_select,          // 0 = Show Order, 1 = Show Score
    input  wire        clk,
    input  wire        score_button_p1,
    input  wire        score_button_p2,
    input  wire        score_button_p3,
    input  wire        score_button_p4,

    output wire [13:0] seg,
    output wire  [1:0] select,
    output wire  [3:0] player_en,
    output wire  [3:0] leading_led
);
    wire [3:0] p1_order, p2_order, p3_order, p4_order;   // FIX: one-hot ranks, 4 bits each

    player_part PP (
        .P1(P1), .P2(P2), .P3(P3), .P4(P4),.clk(clk),
        .start(start),
        .reset(reset_player_order),
        .display_select(1'b0),                  // selection is done in the quizmaster part
        .one_hot_encoded_p1(p1_order), .one_hot_encoded_p2(p2_order),
        .one_hot_encoded_p3(p3_order), .one_hot_encoded_p4(p4_order)
    );

    quizmaster_part #(
        .DEBOUNCE_BITS(DEBOUNCE_BITS), .SCAN_BITS(SCAN_BITS), .HELLO_BITS(HELLO_BITS),
        .ZERO_AS_DASH(ZERO_AS_DASH), .SEG_ACTIVE_LOW(SEG_ACTIVE_LOW)
    ) QP (
        .clk(clk), .reset(reset_game),
        .score_button_p1(score_button_p1), .score_button_p2(score_button_p2),
        .score_button_p3(score_button_p3), .score_button_p4(score_button_p4),
        .display_select(display_select),
        .p1_order(p1_order), .p2_order(p2_order),
        .p3_order(p3_order), .p4_order(p4_order),
        .seg(seg), .select(select), .player_en(player_en), .leading(leading_led)
    );
endmodule
`default_nettype wire