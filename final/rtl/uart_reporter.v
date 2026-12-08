`timescale 1ns / 1ps
`default_nettype none
//==============================================================================
//  uart_reporter : FPGA -> PC status lines (ASCII, '\n' terminated)
//
//     G\n                 game was reset
//     M<auto><start>\n    switches, e.g. "M11"
//     O<r1><r2><r3><r4>\n  ranks from the ICs, e.g. "O2130" (0 = not pressed)
//     B<p>\n              player p (1..4) buzzed first, waiting for answer
//     R<p><L><ok>\n       judgement: player, letter A-D ('-' in manual), 1/0
//     S<s1><s2><s3><s4>\n  scores, 3 chars each: "+05" "-03" "+12"
//
//  Every change sets a "pending" flag; one message is sent at a time with a
//  snapshot of its data, so no FIFO is needed.  Priority G > R > B > S > O > M.
//==============================================================================
module uart_reporter #(parameter CLKS_PER_BIT = 104) (
    input  wire        clk,
    input  wire        auto_mode,
    input  wire        start_sw,
    input  wire  [1:0] state,
    input  wire [11:0] ranks,
    input  wire [31:0] scores,
    input  wire        ev_b,
    input  wire  [1:0] b_player,
    input  wire        ev_r,
    input  wire  [1:0] r_player,
    input  wire  [1:0] r_letter,
    input  wire        r_ok,
    input  wire        r_manual,
    input  wire        ev_g,
    input  wire        req_all,
    output wire        tx
);
    localparam T_G = 3'd0, T_M = 3'd1, T_O = 3'd2, T_B = 3'd3, T_R = 3'd4, T_S = 3'd5;

    //------------------------------------------------------------ change detect
    reg  [1:0] m_d = 2'b00;
    reg [11:0] ranks_d = 0;
    reg [31:0] scores_d = 0;
    reg pend_g = 0, pend_m = 0, pend_o = 0, pend_b = 0, pend_r = 0, pend_s = 0;

    //------------------------------------------------------------ snapshot
    reg  [2:0] mt = T_M;
    reg  [3:0] mi = 0;
    reg        sending = 1'b0;
    reg  [1:0] sn_m = 0;
    reg [11:0] sn_ranks = 0;
    reg [31:0] sn_scores = 0;
    reg  [1:0] sn_bp = 0, sn_rp = 0, sn_rl = 0;
    reg        sn_rok = 0, sn_rman = 0;

    // score -> "+05" / "-03" / "+12"
    wire [23:0] c1, c2, c3, c4;
    score_text st1 (.s(sn_scores[7:0]),   .txt(c1));
    score_text st2 (.s(sn_scores[15:8]),  .txt(c2));
    score_text st3 (.s(sn_scores[23:16]), .txt(c3));
    score_text st4 (.s(sn_scores[31:24]), .txt(c4));

    reg [7:0] cur;
    always @(*) begin
        cur = 8'h0A;
        case (mt)
            T_G: case (mi) 0: cur = "G"; default: cur = 8'h0A; endcase
            T_M: case (mi)
                    0: cur = "M";
                    1: cur = 8'h30 + sn_m[1];
                    2: cur = 8'h30 + sn_m[0];
                    default: cur = 8'h0A;
                 endcase
            T_O: case (mi)
                    0: cur = "O";
                    1: cur = 8'h30 + sn_ranks[2:0];
                    2: cur = 8'h30 + sn_ranks[5:3];
                    3: cur = 8'h30 + sn_ranks[8:6];
                    4: cur = 8'h30 + sn_ranks[11:9];
                    default: cur = 8'h0A;
                 endcase
            T_B: case (mi)
                    0: cur = "B";
                    1: cur = 8'h31 + sn_bp;
                    default: cur = 8'h0A;
                 endcase
            T_R: case (mi)
                    0: cur = "R";
                    1: cur = 8'h31 + sn_rp;
                    2: cur = sn_rman ? "-" : (8'h41 + sn_rl);
                    3: cur = 8'h30 + sn_rok;
                    default: cur = 8'h0A;
                 endcase
            T_S: case (mi)
                    0:  cur = "S";
                    1:  cur = c1[23:16];  2: cur = c1[15:8];  3: cur = c1[7:0];
                    4:  cur = c2[23:16];  5: cur = c2[15:8];  6: cur = c2[7:0];
                    7:  cur = c3[23:16];  8: cur = c3[15:8];  9: cur = c3[7:0];
                    10: cur = c4[23:16]; 11: cur = c4[15:8]; 12: cur = c4[7:0];
                    default: cur = 8'h0A;
                 endcase
            default: cur = 8'h0A;
        endcase
    end

    //------------------------------------------------------------ sequencer
    reg       tx_start = 1'b0;
    reg [7:0] tx_data  = 8'd0;
    wire      tx_busy;

    always @(posedge clk) begin
        m_d      <= {auto_mode, start_sw};
        ranks_d  <= ranks;
        scores_d <= scores;
        tx_start <= 1'b0;

        // pick the next message (clears happen first, sets below win)
        if (!sending) begin
            mi <= 0;
            if      (pend_g) begin mt <= T_G; pend_g <= 0; sending <= 1; end
            else if (pend_r) begin mt <= T_R; pend_r <= 0; sending <= 1;
                                   sn_rp <= r_player; sn_rl <= r_letter;
                                   sn_rok <= r_ok; sn_rman <= r_manual; end
            else if (pend_b) begin mt <= T_B; pend_b <= 0; sending <= 1; sn_bp <= b_player; end
            else if (pend_s) begin mt <= T_S; pend_s <= 0; sending <= 1; sn_scores <= scores; end
            else if (pend_o) begin mt <= T_O; pend_o <= 0; sending <= 1; sn_ranks <= ranks; end
            else if (pend_m) begin mt <= T_M; pend_m <= 0; sending <= 1; sn_m <= {auto_mode, start_sw}; end
        end else if (!tx_busy && !tx_start) begin
            tx_data  <= cur;
            tx_start <= 1'b1;
            if (cur == 8'h0A) sending <= 1'b0;
            else              mi <= mi + 1'b1;
        end

        if (ev_g)                      pend_g <= 1'b1;
        if (ev_r)                      pend_r <= 1'b1;
        if (ev_b)                      pend_b <= 1'b1;
        if (scores != scores_d)        pend_s <= 1'b1;
        if (ranks != ranks_d)          pend_o <= 1'b1;
        if ({auto_mode, start_sw} != m_d) pend_m <= 1'b1;
        if (req_all) begin
            pend_m <= 1'b1; pend_o <= 1'b1; pend_s <= 1'b1;
            if (state == 2'd2) pend_b <= 1'b1;
        end
    end

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) utx (
        .clk(clk), .start(tx_start), .data(tx_data), .tx(tx), .busy(tx_busy));
endmodule
`default_nettype wire

`default_nettype none
module score_text (input wire [7:0] s, output wire [23:0] txt);
    wire [7:0] mag = s[7] ? (~s + 8'd1) : s;
    wire [3:0] t, u;
    bcd99 conv (.bin(mag[6:0]), .tens(t), .units(u));
    assign txt = {(s[7] ? "-" : "+"), {4'h3, t}, {4'h3, u}};
endmodule
`default_nettype wire
