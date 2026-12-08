`timescale 1ns / 1ps
`default_nettype none
//==============================================================================
//  Small helper modules: debounce, rank_filter, uart_rx, uart_tx
//==============================================================================

// Push-button debouncer: 2-FF sync, level changes only after 2^BITS stable
// clocks. 'rise' is a single-cycle pulse on a clean press.
module debounce #(parameter BITS = 16) (
    input  wire clk,
    input  wire din,
    output reg  level = 1'b0,
    output wire rise
);
    reg [1:0]      sync = 2'b00;
    reg [BITS-1:0] cnt  = 0;
    reg            level_d = 1'b0;
    always @(posedge clk) begin
        sync    <= {sync[0], din};
        level_d <= level;
        if (sync[1] == level)
            cnt <= 0;
        else begin
            cnt <= cnt + 1'b1;
            if (&cnt) level <= sync[1];
        end
    end
    assign rise = level & ~level_d;
endmodule


// 3-bit rank from the IC board: synchronised, and only accepted after it has
// been stable for STABLE clocks (a 0 -> 3 change can pass through 1 or 2 for a
// few ns while the IC outputs settle; this hides that).  clr forces 0.
module rank_filter #(parameter STABLE = 24) (
    input  wire       clk,
    input  wire       clr,
    input  wire [2:0] din,
    output reg  [2:0] dout = 3'd0
);
    reg [2:0] s1 = 0, s2 = 0, cand = 0;
    reg [7:0] cnt = 0;
    always @(posedge clk) begin
        s1 <= din;
        s2 <= s1;
        if (clr) begin
            cand <= 3'd0;
            cnt  <= 0;
            dout <= 3'd0;
        end else if (s2 != cand) begin
            cand <= s2;
            cnt  <= 0;
        end else if (cnt != STABLE)
            cnt <= cnt + 1'b1;
        else
            dout <= cand;
    end
endmodule


// 8N1 UART receiver, samples in the middle of each bit
module uart_rx #(parameter CLKS_PER_BIT = 104) (
    input  wire       clk,
    input  wire       rx,
    output reg        valid = 1'b0,
    output reg  [7:0] data  = 8'd0
);
    reg        s1 = 1'b1, s2 = 1'b1;
    reg [15:0] cnt  = 0;
    reg  [3:0] bitn = 0;
    reg        busy = 1'b0;
    reg  [7:0] sh   = 0;
    always @(posedge clk) begin
        s1    <= rx;
        s2    <= s1;
        valid <= 1'b0;
        if (!busy) begin
            if (!s2) begin busy <= 1'b1; cnt <= 0; bitn <= 0; end
        end else if (bitn == 0) begin
            if (cnt == CLKS_PER_BIT / 2) begin
                cnt <= 0;
                if (s2) busy <= 1'b0;          // glitch, not a start bit
                else    bitn <= 1;
            end else cnt <= cnt + 1'b1;
        end else if (cnt == CLKS_PER_BIT - 1) begin
            cnt <= 0;
            if (bitn <= 8) begin
                sh   <= {s2, sh[7:1]};
                bitn <= bitn + 1'b1;
            end else begin                     // stop bit
                busy <= 1'b0;
                if (s2) begin valid <= 1'b1; data <= sh; end
            end
        end else cnt <= cnt + 1'b1;
    end
endmodule


// 8N1 UART transmitter
module uart_tx #(parameter CLKS_PER_BIT = 104) (
    input  wire       clk,
    input  wire       start,
    input  wire [7:0] data,
    output reg        tx   = 1'b1,
    output reg        busy = 1'b0
);
    reg  [9:0] sh   = 10'h3FF;
    reg  [3:0] bitn = 0;
    reg [15:0] cnt  = 0;
    always @(posedge clk) begin
        if (!busy) begin
            tx <= 1'b1;
            if (start) begin
                sh   <= {1'b1, data, 1'b0};
                busy <= 1'b1;
                cnt  <= 0;
                bitn <= 0;
                tx   <= 1'b0;
            end
        end else if (cnt == CLKS_PER_BIT - 1) begin
            cnt <= 0;
            if (bitn == 4'd9) begin
                busy <= 1'b0;
                tx   <= 1'b1;
            end else begin
                bitn <= bitn + 1'b1;
                tx   <= sh[bitn + 1];
            end
        end else cnt <= cnt + 1'b1;
    end
endmodule
`default_nettype wire

`default_nettype none
// 0..99 binary -> two BCD digits, comparisons only (no divider hardware)
module bcd99 (
    input  wire [6:0] bin,
    output wire [3:0] tens,
    output wire [3:0] units
);
    assign tens = (bin >= 7'd90) ? 4'd9 : (bin >= 7'd80) ? 4'd8 : (bin >= 7'd70) ? 4'd7 :
                  (bin >= 7'd60) ? 4'd6 : (bin >= 7'd50) ? 4'd5 : (bin >= 7'd40) ? 4'd4 :
                  (bin >= 7'd30) ? 4'd3 : (bin >= 7'd20) ? 4'd2 : (bin >= 7'd10) ? 4'd1 : 4'd0;
    wire [6:0] tens10 = {tens, 3'b000} + {2'b00, tens, 1'b0};    // tens * 10
    wire [6:0] rem    = bin - tens10;
    assign units = rem[3:0];
endmodule
`default_nettype wire
