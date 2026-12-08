`timescale 1ns / 1ps
//==============================================================================
//  QUIZMASTER PART  (written from scratch)
//
//  Inputs from the player board : p1_order..p4_order = ONE-HOT rank, 4 bits each
//        [0] = 1st   [1] = 2nd   [2] = 3rd   [3] = 4th      0000 = has not pressed
//  Does : score registers (0..20), leader LEDs, order/score select, "-" for
//         nothing, 2-digit scan of all four players on ONE 14-bit bus, enables,
//         "HELLO" splash after power-up.
//
//  Display word per player: [13:7] = tens digit, [6:0] = units digit
//  Segment bits: bit0=a bit1=b bit2=c bit3=d bit4=e bit5=f bit6=g (active high)
//==============================================================================
module quizmaster_part #(
    parameter DEBOUNCE_BITS  = 16,   // 2^16 clk = 5.5 ms @12 MHz   (19 for 100 MHz)
    parameter SCAN_BITS      = 13,   // 2^13 clk = 0.68 ms per slot (16 for 100 MHz)
    parameter HELLO_BITS     = 25,   // 2^25 clk = 2.8 s splash     (28 for 100 MHz)
    parameter ZERO_AS_DASH   = 1,    // score 0 shows "-" instead of "0" (fewer lit segments)
    parameter SEG_ACTIVE_LOW = 0     // 1 for common-anode displays
)(
    input  wire        clk,
    input  wire        reset,                 // Reset Game (clears scores)
    input  wire        score_button_p1,       // quizmaster buttons: +1 for that player
    input  wire        score_button_p2,
    input  wire        score_button_p3,
    input  wire        score_button_p4,
    input  wire        display_select,        // 0 = show order, 1 = show score
    input  wire  [3:0] p1_order,              // one-hot ranks from the player board
    input  wire  [3:0] p2_order,
    input  wire  [3:0] p3_order,
    input  wire  [3:0] p4_order,

    output wire [13:0] seg,                   // ONE shared bus for all four displays
    output wire  [1:0] select,                // active display slot (binary)
    output wire  [3:0] player_en,             // active display slot (one-hot, 0000 = blanking)
    output wire  [3:0] leading                // leader LEDs, [0]=P1 ... [3]=P4, ties allowed
);

    // ---- bring asynchronous inputs into the clock domain ---------------------
    reg [1:0] rst_sr = 2'b11;                 // async assert, synchronous release
    always @(posedge clk or posedge reset)
        if (reset) rst_sr <= 2'b11;
        else       rst_sr <= {rst_sr[0], 1'b0};
    wire rst = rst_sr[1];

    reg [1:0] dsel_sr = 2'b00;
    always @(posedge clk) dsel_sr <= {dsel_sr[0], display_select};
    wire dsel = dsel_sr[1];

    // ---- score buttons: debounce + one pulse per press -----------------------
    wire [3:0] inc;
    qm_button #(.BITS(DEBOUNCE_BITS)) b1 (.clk(clk), .rst(rst), .din(score_button_p1), .pulse(inc[0]));
    qm_button #(.BITS(DEBOUNCE_BITS)) b2 (.clk(clk), .rst(rst), .din(score_button_p2), .pulse(inc[1]));
    qm_button #(.BITS(DEBOUNCE_BITS)) b3 (.clk(clk), .rst(rst), .din(score_button_p3), .pulse(inc[2]));
    qm_button #(.BITS(DEBOUNCE_BITS)) b4 (.clk(clk), .rst(rst), .din(score_button_p4), .pulse(inc[3]));

    // ---- score registers (clocked, capped at 20) -----------------------------
    wire [4:0] s1, s2, s3, s4;
    qm_score sc1 (.clk(clk), .rst(rst), .inc(inc[0]), .score(s1));
    qm_score sc2 (.clk(clk), .rst(rst), .inc(inc[1]), .score(s2));
    qm_score sc3 (.clk(clk), .rst(rst), .inc(inc[2]), .score(s3));
    qm_score sc4 (.clk(clk), .rst(rst), .inc(inc[3]), .score(s4));

    // ---- leaders: every player equal to the maximum, once max > 0 ------------
    wire [4:0] m12 = (s1 >= s2) ? s1 : s2;
    wire [4:0] m34 = (s3 >= s4) ? s3 : s4;
    wire [4:0] mx  = (m12 >= m34) ? m12 : m34;
    assign leading = {s4 == mx, s3 == mx, s2 == mx, s1 == mx} & {4{|mx}};

    // ---- digit / word builders ------------------------------------------------
    localparam [6:0] DASH = 7'b1000000;       // only segment g

    function [6:0] digit7;                    // 0..9
        input [3:0] d;
        case (d)
            4'd0: digit7 = 7'b0111111;
            4'd1: digit7 = 7'b0000110;
            4'd2: digit7 = 7'b1011011;
            4'd3: digit7 = 7'b1001111;
            4'd4: digit7 = 7'b1100110;
            4'd5: digit7 = 7'b1101101;
            4'd6: digit7 = 7'b1111101;
            4'd7: digit7 = 7'b0000111;
            4'd8: digit7 = 7'b1111111;
            4'd9: digit7 = 7'b1101111;
            default: digit7 = 7'b0000000;
        endcase
    endfunction

    function [6:0] rank7;                     // one-hot rank -> digit 1..4, nothing -> dash
        input [3:0] oh;
        if      (oh[0]) rank7 = digit7(4'd1);
        else if (oh[1]) rank7 = digit7(4'd2);
        else if (oh[2]) rank7 = digit7(4'd3);
        else if (oh[3]) rank7 = digit7(4'd4);
        else            rank7 = DASH;
    endfunction

    function [13:0] score_word;               // 0..20 -> tens (blank if 0) + units
        input [4:0] s;
        reg [3:0] t, u;
        begin
            t = (s >= 5'd20) ? 4'd2 : (s >= 5'd10) ? 4'd1 : 4'd0;
            u = s - (t * 4'd10);
            if (ZERO_AS_DASH && s == 5'd0) score_word = {7'd0, DASH};
            else score_word = {(t == 4'd0) ? 7'd0 : digit7(t), digit7(u)};
        end
    endfunction

    wire [13:0] word_p1 = dsel ? score_word(s1) : {7'd0, rank7(p1_order)};
    wire [13:0] word_p2 = dsel ? score_word(s2) : {7'd0, rank7(p2_order)};
    wire [13:0] word_p3 = dsel ? score_word(s3) : {7'd0, rank7(p3_order)};
    wire [13:0] word_p4 = dsel ? score_word(s4) : {7'd0, rank7(p4_order)};

    // ---- "HELLO" splash:  [blank] H E L L O [blank] [blank]  (P1 tens ... P4 units)
    localparam [6:0] SEG_H = 7'b1110110, SEG_E = 7'b1111001,
                     SEG_L = 7'b0111000, SEG_O = 7'b0111111;
    reg [HELLO_BITS-1:0] hello_cnt = 0;
    reg                  hello_on  = 1'b1;
    always @(posedge clk)
        if (hello_on) begin
            hello_cnt <= hello_cnt + 1'b1;
            if (&hello_cnt) hello_on <= 1'b0;
        end

    // ---- display scan: slot counter, 4:1 mux, blanking ------------------------
    reg [SCAN_BITS-1:0] div  = 0;
    reg           [1:0] slot = 2'b00;
    always @(posedge clk) begin
        div <= div + 1'b1;
        if (&div) slot <= slot + 1'b1;
    end

    // enables are OFF for the first and last 1/16 of each slot: the bus only changes
    // while nothing is enabled, so no ghosting
    wire [3:0] top4  = div[SCAN_BITS-1:SCAN_BITS-4];
    wire       blank = (top4 == 4'd0) || (top4 == 4'd15);

    reg [13:0] seg_sel;
    always @(*) begin
        if (hello_on) begin
            case (slot)
                2'b00:   seg_sel = {7'd0,  SEG_H};
                2'b01:   seg_sel = {SEG_E, SEG_L};
                2'b10:   seg_sel = {SEG_L, SEG_O};
                default: seg_sel = 14'd0;
            endcase
        end else begin
            case (slot)
                2'b00:   seg_sel = word_p1;
                2'b01:   seg_sel = word_p2;
                2'b10:   seg_sel = word_p3;
                default: seg_sel = word_p4;
            endcase
        end
    end

    reg [13:0] seg_r = 14'd0;
    reg  [3:0] en_r  = 4'd0;
    always @(posedge clk) begin               // bus and enables change together, glitch-free
        seg_r <= seg_sel;
        en_r  <= blank ? 4'b0000 : (4'b0001 << slot);
    end

    assign seg       = SEG_ACTIVE_LOW ? ~seg_r : seg_r;
    assign player_en = en_r;
    assign select    = slot;

endmodule

//------------------------------------------------------------------------------
// button: 2-FF sync + debounce + one clock pulse on a press
//------------------------------------------------------------------------------
module qm_button #(parameter BITS = 16)(
    input  wire clk,
    input  wire rst,
    input  wire din,
    output wire pulse
);
    reg s0 = 0, s1 = 0, level = 0, level_d = 0;
    reg [BITS-1:0] cnt = 0;
    always @(posedge clk) begin
        s0 <= din;
        s1 <= s0;
        if (rst) begin
            cnt <= 0; level <= s1; level_d <= s1;      // held during reset = no pulse
        end else begin
            level_d <= level;
            if (s1 == level) cnt <= 0;
            else begin
                cnt <= cnt + 1'b1;
                if (&cnt) begin level <= s1; cnt <= 0; end
            end
        end
    end
    assign pulse = level & ~level_d;
endmodule

//------------------------------------------------------------------------------
// score register: clocked (not a transparent latch), +1 per pulse, max 20
//------------------------------------------------------------------------------
module qm_score (
    input  wire       clk,
    input  wire       rst,
    input  wire       inc,
    output reg  [4:0] score
);
    initial score = 5'd0;
    always @(posedge clk)
        if (rst)                       score <= 5'd0;
        else if (inc && score < 5'd20) score <= score + 5'd1;
endmodule
