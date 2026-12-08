`timescale 1ns / 1ps
//==============================================================================
//  Arty S7 board wrapper  (set THIS as the Vivado top module; XDC unchanged)
//
//      SW2 SW3   BTN0 / BTN1 / BTN2 / BTN3 act as
//      --- ---   -----------------------------------------------------------
//       0   x    NORMAL : BTN0 = reset_game, BTN1 = reset_player_order
//       1   0    PLAYERS: BTN0..BTN3 = buzzers P1..P4
//       1   1    QUIZMASTER: BTN0..BTN3 = +1 score for P1..P4
//
//  SW0 = start, SW1 = display_select (0 order / 1 score).
//  Score buttons are debounced inside quizmaster_part.
//==============================================================================
module arty_s7_top #(
    parameter DEBOUNCE_BITS  = 16,
    parameter SCAN_BITS      = 13,
    parameter HELLO_BITS     = 25,
    parameter ZERO_AS_DASH   = 1,
    parameter SEG_ACTIVE_LOW = 0
)(
    input  wire        clk,
    input  wire  [3:0] btn,
    input  wire  [3:0] sw,

    // optional external buttons on Pmod JA (leave unconnected if unused)
    input  wire        P1, P2, P3, P4,
    input  wire        score_button_p1, score_button_p2,
    input  wire        score_button_p3, score_button_p4,

    output wire [13:0] seg,
    output wire  [1:0] select,
    output wire  [3:0] player_en,
    output wire  [3:0] leading_led
);
    reg [1:0] sw2_sr = 0, sw3_sr = 0;
    always @(posedge clk) begin
        sw2_sr <= {sw2_sr[0], sw[2]};
        sw3_sr <= {sw3_sr[0], sw[3]};
    end
    wire sw2_s = sw2_sr[1], sw3_s = sw3_sr[1];

    wire normal_mode = ~sw2_s;               // SW3 alone changes nothing
    wire play_mode   =  sw2_s & ~sw3_s;
    wire score_mode  =  sw2_s &  sw3_s;

    wire [3:0] play_btn  = btn & {4{play_mode}};
    wire [3:0] score_btn = btn & {4{score_mode}};

    top_module #(
        .DEBOUNCE_BITS(DEBOUNCE_BITS), .SCAN_BITS(SCAN_BITS), .HELLO_BITS(HELLO_BITS),
        .ZERO_AS_DASH(ZERO_AS_DASH), .SEG_ACTIVE_LOW(SEG_ACTIVE_LOW)
    ) core (
        .clk(clk),
        .reset_game(btn[0] & normal_mode),
        .reset_player_order(btn[1] & normal_mode),
        .start(sw[0]),
        .display_select(sw[1]),
        .P1(P1 | play_btn[0]), .P2(P2 | play_btn[1]),
        .P3(P3 | play_btn[2]), .P4(P4 | play_btn[3]),
        .score_button_p1(score_button_p1 | score_btn[0]),
        .score_button_p2(score_button_p2 | score_btn[1]),
        .score_button_p3(score_button_p3 | score_btn[2]),
        .score_button_p4(score_button_p4 | score_btn[3]),
        .seg(seg), .select(select), .player_en(player_en), .leading_led(leading_led)
    );
endmodule
