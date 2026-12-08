`timescale 1ns / 1ps
`default_nettype none
//==============================================================================
//  seg_display : 4 players x 2 digits, multiplexed one player at a time
//
//  seg[6:0]  = units digit a..g,  seg[13:7] = tens digit a..g
//  player_en = one-hot enable of the player being shown (drives a transistor)
//  select    = index of that player (for an external 2->4 decoder)
//
//  order view : units = rank 1..4, '-' (or blank) = not pressed, 'E' = bad code
//  score view : "-5", " 0", " 7", "12" ... (range -9 .. 99)
//  after power-up / new game: "HE" "LL" "O " "  " for HELLO_BITS clocks
//==============================================================================
module seg_display #(
    parameter SCAN_BITS      = 13,
    parameter ZERO_AS_DASH   = 1,
    parameter SEG_ACTIVE_LOW = 0
)(
    input  wire        clk,
    input  wire        hello,
    input  wire        show_score,
    input  wire [11:0] ranks,
    input  wire [31:0] scores,
    output reg  [13:0] seg       = 14'd0,
    output reg   [1:0] select    = 2'd0,
    output reg   [3:0] player_en = 4'd0
);
    localparam C_BL = 5'd10, C_DASH = 5'd11, C_E = 5'd12, C_H = 5'd13, C_L = 5'd14;

    function [6:0] pattern(input [4:0] c);            // bit0 = a ... bit6 = g
        case (c)
            5'd0: pattern = 7'h3F;  5'd1: pattern = 7'h06;  5'd2: pattern = 7'h5B;
            5'd3: pattern = 7'h4F;  5'd4: pattern = 7'h66;  5'd5: pattern = 7'h6D;
            5'd6: pattern = 7'h7D;  5'd7: pattern = 7'h07;  5'd8: pattern = 7'h7F;
            5'd9: pattern = 7'h6F;
            C_DASH: pattern = 7'h40;
            C_E:    pattern = 7'h79;
            C_H:    pattern = 7'h76;
            C_L:    pattern = 7'h38;
            default: pattern = 7'h00;
        endcase
    endfunction

    // {tens, units} characters for one player
    function [9:0] chars(input [1:0] p, input [2:0] rank, input neg,
                         input [3:0] bt, input [3:0] bu, input h, input sc);
        reg [4:0] t, u;
        begin
            if (h) begin
                case (p)
                    2'd0: begin t = C_H;  u = C_E;  end   // H E
                    2'd1: begin t = C_L;  u = C_L;  end           // L L
                    2'd2: begin t = 5'd0; u = C_BL; end           // O
                    default: begin t = C_BL; u = C_BL; end
                endcase
            end else if (sc) begin
                if (neg)            begin t = C_DASH;     u = {1'b0, bu}; end
                else if (bt != 0)   begin t = {1'b0, bt}; u = {1'b0, bu}; end
                else                begin t = C_BL;       u = {1'b0, bu}; end
            end else begin
                t = C_BL;
                if (rank == 3'd0)      u = ZERO_AS_DASH ? C_DASH : C_BL;
                else if (rank <= 3'd4) u = {2'b00, rank};
                else                   u = C_E;
            end
            chars = {t, u};
        end
    endfunction

    reg [SCAN_BITS-1:0] cnt = 0;
    always @(posedge clk) cnt <= cnt + 1'b1;

    wire [1:0] idx   = cnt[SCAN_BITS-1 -: 2];
    wire       guard = (cnt[SCAN_BITS-3 -: 4] == 4'd0);    // short blank between players

    wire [2:0] rk = (idx == 2'd0) ? ranks[2:0]  : (idx == 2'd1) ? ranks[5:3] :
                    (idx == 2'd2) ? ranks[8:6]  : ranks[11:9];
    wire [7:0] sv = (idx == 2'd0) ? scores[7:0]  : (idx == 2'd1) ? scores[15:8] :
                    (idx == 2'd2) ? scores[23:16] : scores[31:24];
    wire [7:0] mag = sv[7] ? (~sv + 8'd1) : sv;
    wire [3:0] bt, bu;
    bcd99 conv (.bin(mag[6:0]), .tens(bt), .units(bu));
    wire [9:0] tu = chars(idx, rk, sv[7], bt, bu, hello, show_score);
    wire [13:0] raw = {pattern(tu[9:5]), pattern(tu[4:0])};

    always @(posedge clk) begin
        select    <= idx;
        player_en <= guard ? 4'b0000 : (4'b0001 << idx);
        seg       <= SEG_ACTIVE_LOW ? ~raw : raw;
    end
endmodule
`default_nettype wire
