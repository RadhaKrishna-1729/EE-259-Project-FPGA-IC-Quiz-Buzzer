`timescale 1ns / 1ps
//==============================================================================
//  Self-checking testbench for arty_s7_top
//  - models the IC board (ranks 0..4, cleared by round_rst, gated by buzz_en)
//  - talks to the FPGA over the real UART pins and checks every reply line
//  Run:  iverilog -g2012 -o tb sim/tb_top.v rtl/*.v && vvp tb
//==============================================================================
module tb_top;
    localparam CLK_HZ = 12_000_000, BAUD = 1_000_000;    // fast UART for sim
    localparam BIT_NS = 1_000_000_000 / BAUD;

    reg clk = 0;
    always #41.667 clk = ~clk;

    reg  [3:0] btn = 0, sw = 0, plus_btn = 0, minus_btn = 0;
    reg  [2:0] rank [0:3];
    reg        pc_tx = 1'b1;
    wire       fpga_tx, ic_clk, round_rst, round_rst_n, buzz_en;
    wire [13:0] seg;
    wire  [1:0] select;
    wire  [3:0] player_en, leading_led;
    wire led0_r, led0_g, led0_b, led1_r, led1_g, led1_b;

    arty_s7_top #(
        .CLK_HZ(CLK_HZ), .BAUD(BAUD), .RST_PULSE_CYCLES(60), .RANK_STABLE(6),
        .DEBOUNCE_BITS(4), .SCAN_BITS(8), .HELLO_BITS(13), .FLASH_BITS(8)
    ) dut (
        .clk(clk), .btn(btn), .sw(sw),
        .p1_rank(rank[0]), .p2_rank(rank[1]), .p3_rank(rank[2]), .p4_rank(rank[3]),
        .plus_btn(plus_btn), .minus_btn(minus_btn),
        .uart_txd_in(pc_tx), .uart_rxd_out(fpga_tx),
        .ic_clk(ic_clk), .round_rst(round_rst), .round_rst_n(round_rst_n), .buzz_en(buzz_en),
        .seg(seg), .select(select), .player_en(player_en), .leading_led(leading_led),
        .led0_r(led0_r), .led0_g(led0_g), .led0_b(led0_b),
        .led1_r(led1_r), .led1_g(led1_g), .led1_b(led1_b)
    );

    //---------------------------------------------------------- IC board model
    integer next_rank = 1;
    integer k;
    initial for (k = 0; k < 4; k = k + 1) rank[k] = 0;
    always @(posedge ic_clk) if (round_rst) begin
        for (k = 0; k < 4; k = k + 1) rank[k] <= 0;
        next_rank <= 1;
    end
    task buzz(input integer p);           // player p (1..4) hits the buzzer
        begin
            @(posedge ic_clk);
            if (buzz_en && !round_rst && rank[p-1] == 0) begin
                // glitch through a wrong value first, like real IC outputs can
                rank[p-1] = 3'd7; #20;
                rank[p-1] = next_rank;
                next_rank = next_rank + 1;
            end
            repeat (3) @(posedge ic_clk);
        end
    endtask

    //---------------------------------------------------------- UART helpers
    task pc_send(input [7:0] b);
        integer i;
        begin
            pc_tx = 0; #(BIT_NS);
            for (i = 0; i < 8; i = i + 1) begin pc_tx = b[i]; #(BIT_NS); end
            pc_tx = 1; #(BIT_NS);
        end
    endtask

    reg [8*20-1:0] line = 0;
    reg [8*20-1:0] lines [0:255];
    integer nlines = 0, rd = 0;
    always begin : rx_proc
        reg [7:0] b;
        integer i;
        @(negedge fpga_tx);
        #(BIT_NS / 2);
        for (i = 0; i < 8; i = i + 1) begin #(BIT_NS); b[i] = fpga_tx; end
        #(BIT_NS);
        if (b == 8'h0A) begin
            lines[nlines] = line;
            $display("  %0t ns  FPGA -> PC : %0s", $time, line);
            nlines = nlines + 1;
            line = 0;
        end else
            line = {line[8*19-1:0], b};
    end

    integer errors = 0;
    // wait for the next line (any) and compare
    task expect_line(input [8*20-1:0] want);
        integer t;
        begin
            t = 0;
            while (rd >= nlines && t < 400000) begin #100; t = t + 1; end
            if (rd >= nlines) begin
                $display("ERROR: timeout waiting for %0s", want); errors = errors + 1;
            end else begin
                if (lines[rd] !== want) begin
                    $display("ERROR: got '%0s' expected '%0s'", lines[rd], want);
                    errors = errors + 1;
                end
                rd = rd + 1;
            end
        end
    endtask
    // skip lines until one equals want
    task wait_line(input [8*20-1:0] want);
        integer t;
        reg found;
        begin
            found = 0; t = 0;
            while (!found && t < 400000) begin
                if (rd < nlines) begin
                    if (lines[rd] === want) found = 1;
                    rd = rd + 1;
                end else begin #100; t = t + 1; end
            end
            if (!found) begin $display("ERROR: never saw '%0s'", want); errors = errors + 1; end
        end
    endtask
    task settle; begin #30000; rd = nlines; end endtask   // let output go quiet

    task press(input integer b);         // on-board button, debounced
        begin btn[b] = 1; #4000; btn[b] = 0; #4000; end
    endtask

    task check(input cond, input [8*40-1:0] msg);
        begin
            if (!cond) begin $display("ERROR: %0s", msg); errors = errors + 1; end
            else        $display("  ok   %0s", msg);
        end
    endtask

    //---------------------------------------------------------- display decode
    function [7:0] seg2ch(input [6:0] p);
        case (p)
            7'h3F: seg2ch = "0"; 7'h06: seg2ch = "1"; 7'h5B: seg2ch = "2"; 7'h4F: seg2ch = "3";
            7'h66: seg2ch = "4"; 7'h6D: seg2ch = "5"; 7'h7D: seg2ch = "6"; 7'h07: seg2ch = "7";
            7'h7F: seg2ch = "8"; 7'h6F: seg2ch = "9"; 7'h40: seg2ch = "-"; 7'h00: seg2ch = " ";
            7'h79: seg2ch = "E"; 7'h76: seg2ch = "H"; 7'h38: seg2ch = "L";
            default: seg2ch = "?";
        endcase
    endfunction
    task read_display(output [8*8-1:0] txt);      // 8 chars: P1 P2 P3 P4
        integer n;
        begin
            txt = "????????";
            for (n = 0; n < 600; n = n + 1) begin
                @(posedge clk);
                if (player_en != 0) begin
                    txt[8*(8-2*select)-1 -: 8] = seg2ch(seg[13:7]);
                    txt[8*(7-2*select)-1 -: 8] = seg2ch(seg[6:0]);
                end
            end
        end
    endtask

    //---------------------------------------------------------- test sequence
    reg [8*8-1:0] d;
    real t0, t1;
    integer n;
    initial begin
        $display("== power-up");
        expect_line("G");
        expect_line("S+00+00+00+00");
        expect_line("O0000");
        expect_line("M00");
        read_display(d); $display("  display=[%0s]", d); check(d == "HELL0   ", "HELLO shown after power-up");

        // 1 MHz clock out
        @(posedge ic_clk); t0 = $realtime; @(posedge ic_clk); t1 = $realtime;
        check((t1 - t0) > 999.0 && (t1 - t0) < 1001.0, "ic_clk period = 1000 ns");

        $display("== automatic mode, SW3 start");
        sw = 4'b1001;                         // SW0 auto, SW3 start
        expect_line("M11");
        #2000; check(buzz_en == 0, "buzzers closed until PC sends a question");

        pc_send("B");                         // correct answer = B
        #500;  check(round_rst == 1 && round_rst_n == 0, "question pulses round_rst");
        #10000; check(buzz_en == 1 && round_rst == 0, "buzzers open after reset pulse");

        buzz(3); buzz(1);
        wait_line("B3");
        press(2);                              // BTN2 = B -> correct
        wait_line("R3B1");
        wait_line("S+00+00+01+00");
        settle;

        $display("== wrong answer with BTN0 = D (must not reset anything)");
        pc_send("A");
        #10000;
        buzz(2); buzz(4);
        wait_line("B2");
        press(0);                              // BTN0 = D -> wrong
        wait_line("R2D0");
        wait_line("S+00-01+01+00");
        settle;

        $display("== floor at -9");
        for (n = 0; n < 10; n = n + 1) begin
            pc_send("C"); #10000; buzz(2); wait_line("B2"); press(3); // A, wrong
            #20000;
        end
        settle;
        pc_send("?");
        wait_line("S+00-09+01+00");
        settle;
        check(leading_led == 4'b0100, "LD4 (P3) is the leader");

        $display("== early answer press is ignored, X cancels");
        pc_send("D"); #10000;
        press(3);                              // nobody buzzed yet
        #20000; check(dut.core.state == 2'd1, "still waiting for a buzz (early press ignored)");
        pc_send("X"); #3000;
        check(buzz_en == 0, "X closes the buzzers");
        settle;

        $display("== display: scores");
        sw = 4'b1011;                          // SW1 = score view
        #2000; read_display(d);
        $display("  display=[%0s]", d); check(d == " 0-9 1 0", "score view shows ' 0' '-9' ' 1' ' 0'");

        $display("== manual mode");
        sw = 4'b1000;                          // manual, start, order view
        wait_line("M01");
        settle;
        press(0);                              // BTN0 = new round
        #10000;
        buzz(4); buzz(2);
        #5000; read_display(d);
        $display("  display=[%0s]", d); check(d == " - 2 - 1", "order view shows ranks");
        press(3);                              // correct for 1st (P4)
        wait_line("R4-1");
        wait_line("S+00-09+01+01");
        press(3);                              // second press same round: ignored
        press(2);
        #30000;
        check(dut.scores[31:24] == 8'd1, "only one judgement per round");
        settle;

        $display("== JA pad: +1 P1, -1 P3");
        plus_btn[0] = 1; #4000; plus_btn[0] = 0;
        wait_line("S+01-09+01+01");
        minus_btn[2] = 1; #4000; minus_btn[2] = 0;
        wait_line("S+01-09+00+01");
        settle;

        $display("== SW3 off closes the buzzers");
        sw = 4'b0000; #3000;
        check(buzz_en == 0, "buzz_en low with SW3 off");
        settle;

        $display("== SW2 + BTN0 = new game");
        sw = 4'b0100;
        press(0);
        wait_line("G");
        wait_line("S+00+00+00+00");
        settle;
        check(leading_led == 4'b0000, "no leader after new game");

        $display("== PC 'Z' = new game too, '?' = full status");
        pc_send("?");
        wait_line("M00");
        pc_send("Z");
        wait_line("G");

        #20000;
        if (errors == 0) $display("\nALL TESTS PASSED");
        else             $display("\n%0d ERROR(S)", errors);
        $finish;
    end

    initial begin #80_000_000; $display("ERROR: global timeout"); $finish; end
endmodule
