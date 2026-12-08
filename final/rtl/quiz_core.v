`timescale 1ns / 1ps
`default_nettype none
//==============================================================================
//  quiz_core : round reset, first-player detection, answer judging, scores
//
//  ranks = {p4,p3,p2,p1}, 3 bits each, 0 = not pressed, 1..4 = position,
//  5..7 = invalid (never treated as "first").
//
//  AUTOMATIC mode state machine (driven by single-byte UART commands):
//     'A'..'D'  : new question, correct answer = that letter.
//                 Pulses round reset to the ICs and opens the buzzers.  -> ARMED
//     ARMED     : first player with rank 1 appears                     -> ANSWER
//     ANSWER    : BTN3/2/1/0 = A/B/C/D, judged, score +1 / -1          -> DONE
//     'X'       : cancel (time-out / skip), round reset                -> IDLE
//  'Z' = new game (any mode), '?' = resend everything.
//==============================================================================
module quiz_core #(
    parameter RST_PULSE_CYCLES = 1200,
    parameter FLASH_BITS       = 24
)(
    input  wire        clk,
    input  wire        por,
    input  wire        auto_mode,
    input  wire        start_sw,
    input  wire        sw2,
    input  wire  [3:0] btn_lvl,
    input  wire  [3:0] btn_rise,
    input  wire  [3:0] plus_rise,
    input  wire  [3:0] minus_rise,
    input  wire [11:0] ranks,
    input  wire        rx_valid,
    input  wire  [7:0] rx_byte,

    output wire        rst_busy,          // round reset to the ICs (level)
    output wire        buzz_en,
    output wire [31:0] scores,            // {p4,p3,p2,p1}, signed 8 bit each
    output wire  [3:0] leading,
    output reg   [1:0] state = 2'd0,

    output reg         ev_b = 1'b0,       // first player locked (auto)
    output reg   [1:0] b_player = 2'd0,
    output reg         ev_r = 1'b0,       // judgement made
    output reg   [1:0] r_player = 2'd0,
    output reg   [1:0] r_letter = 2'd0,
    output reg         r_ok = 1'b0,
    output reg         r_manual = 1'b0,
    output reg         ev_g = 1'b0,       // game was reset
    output reg         req_all = 1'b0,    // PC asked for a full status

    output wire        flash_on,
    output reg         flash_ok = 1'b0
);
    localparam S_IDLE = 2'd0, S_ARMED = 2'd1, S_ANSWER = 2'd2, S_DONE = 2'd3;

    //------------------------------------------------------------ round reset
    reg [15:0] rst_cnt   = RST_PULSE_CYCLES;   // also resets the ICs at power-up
    reg        btn0_hold = 1'b0;
    assign rst_busy = (rst_cnt != 0) | btn0_hold;

    //------------------------------------------------------------ first player
    wire [2:0] r1 = ranks[2:0], r2 = ranks[5:3], r3 = ranks[8:6], r4 = ranks[11:9];
    wire [3:0] is_first = {r4 == 3'd1, r3 == 3'd1, r2 == 3'd1, r1 == 3'd1} & {4{~rst_busy}};
    wire       first_valid = |is_first;
    wire [1:0] first_idx   = is_first[0] ? 2'd0 :
                             is_first[1] ? 2'd1 :
                             is_first[2] ? 2'd2 : 2'd3;

    //------------------------------------------------------------ commands
    wire is_letter  = (rx_byte >= "A" && rx_byte <= "D") || (rx_byte >= "a" && rx_byte <= "d");
    wire [1:0] cmd_letter = rx_byte[1:0] - 2'd1;          // A=0 B=1 C=2 D=3
    wire cmd_arm    = rx_valid & is_letter & auto_mode;
    wire cmd_cancel = rx_valid & (rx_byte == "X" || rx_byte == "x") & auto_mode;
    wire cmd_game   = rx_valid & (rx_byte == "Z" || rx_byte == "z");
    wire cmd_query  = rx_valid & (rx_byte == "?");

    //------------------------------------------------------------ buttons
    wire answering  = auto_mode & (state == S_ANSWER);
    wire btn0_game  = btn_rise[0] & ~answering &  sw2;
    wire btn0_round = btn_rise[0] & ~answering & ~sw2;

    wire game_rst   = por | btn0_game | cmd_game;
    wire round_evt  = game_rst | btn0_round | cmd_arm | cmd_cancel;

    // automatic: answer buttons BTN3=A BTN2=B BTN1=C BTN0=D (A wins a tie)
    wire [3:0] ans_rise   = btn_rise & {4{answering}};
    wire       any_ans    = |ans_rise;
    wire [1:0] ans_letter = ans_rise[3] ? 2'd0 :
                            ans_rise[2] ? 2'd1 :
                            ans_rise[1] ? 2'd2 : 2'd3;
    reg  [1:0] correct    = 2'd0;
    reg  [1:0] ans_player = 2'd0;

    // manual: BTN3 = correct, BTN2 = wrong, for the current 1st player
    reg  judged  = 1'b0;
    wire man_ok  = ~auto_mode & btn_rise[3] & first_valid & ~judged;
    wire man_bad = ~auto_mode & btn_rise[2] & ~btn_rise[3] & first_valid & ~judged;

    wire       judge    = any_ans | man_ok | man_bad;
    wire       judge_ok = auto_mode ? (ans_letter == correct) : man_ok;
    wire [1:0] judge_p  = auto_mode ? ans_player : first_idx;

    //------------------------------------------------------------ sequential
    reg [FLASH_BITS-1:0] flash_cnt = 0;
    assign flash_on = (flash_cnt != 0);

    always @(posedge clk) begin
        // round reset stretcher
        if (round_evt)         rst_cnt <= RST_PULSE_CYCLES;
        else if (rst_cnt != 0) rst_cnt <= rst_cnt - 1'b1;

        if (btn0_round)        btn0_hold <= 1'b1;
        else if (~btn_lvl[0])  btn0_hold <= 1'b0;

        // one manual judgement per round
        if (round_evt)         judged <= 1'b0;
        else if (man_ok | man_bad) judged <= 1'b1;

        // automatic state machine
        ev_b <= 1'b0;
        if (~auto_mode || game_rst)
            state <= S_IDLE;
        else if (cmd_arm) begin
            state   <= S_ARMED;
            correct <= cmd_letter;
        end else if (cmd_cancel)
            state <= S_IDLE;
        else case (state)
            S_ARMED:  if (first_valid) begin
                          state      <= S_ANSWER;
                          ans_player <= first_idx;
                          b_player   <= first_idx;
                          ev_b       <= 1'b1;
                      end
            S_ANSWER: if (any_ans) state <= S_DONE;
            default:  ;
        endcase

        // report strobes
        ev_r    <= judge;
        ev_g    <= game_rst;
        req_all <= cmd_query | por;           // full status at power-up too
        if (judge) begin
            r_player <= judge_p;
            r_letter <= auto_mode ? ans_letter : 2'd0;
            r_ok     <= judge_ok;
            r_manual <= ~auto_mode;
        end

        // LD1 flash
        if (judge) begin
            flash_cnt <= {FLASH_BITS{1'b1}};
            flash_ok  <= judge_ok;
        end else if (flash_cnt != 0)
            flash_cnt <= flash_cnt - 1'b1;
    end

    //------------------------------------------------------------ scores
    reg signed [7:0] sc [0:3];
    integer i;
    initial for (i = 0; i < 4; i = i + 1) sc[i] = 8'sd0;

    reg up, dn;
    always @(posedge clk) begin
        for (i = 0; i < 4; i = i + 1) begin
            up = plus_rise[i]  | (judge &  judge_ok & (judge_p == i));
            dn = minus_rise[i] | (judge & ~judge_ok & (judge_p == i));
            if (game_rst)
                sc[i] <= 8'sd0;
            else if (up & ~dn & (sc[i] < 8'sd99))
                sc[i] <= sc[i] + 8'sd1;
            else if (dn & ~up & (sc[i] > -8'sd9))
                sc[i] <= sc[i] - 8'sd1;
        end
    end
    assign scores = {sc[3], sc[2], sc[1], sc[0]};

    //------------------------------------------------------------ leaders
    wire signed [7:0] m01 = (sc[0] > sc[1]) ? sc[0] : sc[1];
    wire signed [7:0] m23 = (sc[2] > sc[3]) ? sc[2] : sc[3];
    wire signed [7:0] mx  = (m01 > m23) ? m01 : m23;
    wire all_equal = (sc[0] == sc[1]) && (sc[1] == sc[2]) && (sc[2] == sc[3]);
    assign leading = all_equal ? 4'b0000 :
                     {sc[3] == mx, sc[2] == mx, sc[1] == mx, sc[0] == mx};

    //------------------------------------------------------------ buzzers
    // manual: open whenever SW3 is on; automatic: only while a question is live
    assign buzz_en = start_sw & ~rst_busy &
                     (~auto_mode | (state == S_ARMED) | (state == S_ANSWER));
endmodule
`default_nettype wire
