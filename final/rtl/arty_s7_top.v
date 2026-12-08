`timescale 1ns / 1ps
`default_nettype none
//==============================================================================
//  Arty S7-25 quiz buzzer  -  FPGA side          (set THIS as the Vivado top)
//
//  The player part (buzzer latches + order logic) is now built from ICs.
//  The ICs send each player's rank as 3-bit binary:
//        0 = not pressed yet,  1..4 = finishing position          (12 wires)
//  The FPGA gives the ICs:   ic_clk (1 MHz), round_rst / round_rst_n, buzz_en
//
//  ---------------------------------------------------------------------------
//  SW0  : 0 = MANUAL mode            1 = AUTOMATIC mode (PC quiz window)
//  SW1  : display_select             0 = buzz order    1 = scores
//  SW2  : BTN0 modifier              BTN0 alone = new round, SW2 + BTN0 = new game
//  SW3  : start / off  (buzz_en to the ICs; LD0 red while off)
//
//  BTN0 : reset round  (pulse also driven out on round_rst / round_rst_n)
//         with SW2 up : reset game (scores -> 0, also resets the round)
//  MANUAL mode   : BTN3 = 1st player correct (+1), BTN2 = 1st player wrong (-1)
//                  (one judgement per round; BTN0 opens the next round)
//  AUTOMATIC mode: while the 1st player is answering
//                  BTN3 = A, BTN2 = B, BTN1 = C, BTN0 = D
//                  (BTN0 is D only in that moment; otherwise it is still reset)
//  Scores: +1 correct, -1 wrong, limited to -9 .. 99.
//
//  Pmod JA (optional quizmaster pad, pull-downs, idle = 0):
//        JA1..JA4 = -1 for P1..P4      JA7..JA10 = +1 for P1..P4
//
//  LD2..LD5 : leading player(s)       LD0 (RGB): red = stopped, green = buzzers
//  open, blue = waiting for PC / blinking blue = waiting for an answer
//  LD1 (RGB): green / red flash = last answer correct / wrong
//==============================================================================
module arty_s7_top #(
    parameter CLK_HZ           = 12_000_000,
    parameter BAUD             = 115_200,
    parameter IC_CLK_HZ        = 1_000_000,     // clock sent to the IC board
    parameter RST_PULSE_CYCLES = 1200,          // 100 us round-reset pulse
    parameter RANK_STABLE      = 24,            // rank must be stable 2 us
    parameter DEBOUNCE_BITS    = 16,            // 2^16 / 12 MHz = 5.5 ms
    parameter SCAN_BITS        = 13,
    parameter HELLO_BITS       = 25,            // ~2.8 s "HELLO" after reset
    parameter FLASH_BITS       = 24,            // ~1.4 s result flash on LD1
    parameter ZERO_AS_DASH     = 1,
    parameter SEG_ACTIVE_LOW   = 0
)(
    input  wire        clk,                     // 12 MHz
    input  wire  [3:0] btn,
    input  wire  [3:0] sw,

    // ranks from the IC board (3-bit binary, 0..4)
    input  wire  [2:0] p1_rank, p2_rank, p3_rank, p4_rank,

    // optional external quizmaster pad on Pmod JA
    input  wire  [3:0] plus_btn,                // +1 P1..P4
    input  wire  [3:0] minus_btn,               // -1 P1..P4

    // USB-UART to the PC
    input  wire        uart_txd_in,             // PC -> FPGA
    output wire        uart_rxd_out,            // FPGA -> PC

    // to the IC board
    output reg         ic_clk = 1'b0,           // 1 MHz, 50 % duty
    output wire        round_rst,               // active high
    output wire        round_rst_n,             // same, active low (74xx CLR)
    output wire        buzz_en,                 // 1 = buzzers may register

    // displays (same wiring as before)
    output wire [13:0] seg,
    output wire  [1:0] select,
    output wire  [3:0] player_en,
    output wire  [3:0] leading_led,

    // RGB LEDs
    output wire        led0_r, led0_g, led0_b,
    output wire        led1_r, led1_g, led1_b
);
    localparam CLKS_PER_BIT = CLK_HZ / BAUD;               // 104 -> 0.16 % error
    localparam IC_HALF      = CLK_HZ / (2 * IC_CLK_HZ);    // 6

    //------------------------------------------------------------------ 1 MHz
    reg [7:0] ic_div = 0;
    always @(posedge clk) begin
        if (ic_div == IC_HALF - 1) begin
            ic_div <= 0;
            ic_clk <= ~ic_clk;
        end else
            ic_div <= ic_div + 1'b1;
    end

    //------------------------------------------------------------ power-on
    reg [3:0] por_cnt = 0;
    reg       por     = 1'b0;
    always @(posedge clk) begin
        por <= (por_cnt == 4'd14);
        if (por_cnt != 4'd15) por_cnt <= por_cnt + 1'b1;
    end

    //------------------------------------------------------------ switches
    reg [3:0] sw_m = 0, sw_s = 0;
    always @(posedge clk) begin
        sw_m <= sw;
        sw_s <= sw_m;
    end
    wire auto_mode   = sw_s[0];
    wire show_score  = sw_s[1];
    wire sw2_mod     = sw_s[2];
    wire start_sw    = sw_s[3];

    //------------------------------------------------------------ buttons
    wire [3:0] btn_lvl, btn_rise, plus_rise, minus_rise;
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_db
            debounce #(.BITS(DEBOUNCE_BITS)) db_b (.clk(clk), .din(btn[g]),
                       .level(btn_lvl[g]), .rise(btn_rise[g]));
            debounce #(.BITS(DEBOUNCE_BITS)) db_p (.clk(clk), .din(plus_btn[g]),
                       .level(), .rise(plus_rise[g]));
            debounce #(.BITS(DEBOUNCE_BITS)) db_m (.clk(clk), .din(minus_btn[g]),
                       .level(), .rise(minus_rise[g]));
        end
    endgenerate

    //------------------------------------------------------------ ranks
    wire        rst_busy;
    wire [11:0] ranks;
    rank_filter #(.STABLE(RANK_STABLE)) rf1 (.clk(clk), .clr(rst_busy), .din(p1_rank), .dout(ranks[2:0]));
    rank_filter #(.STABLE(RANK_STABLE)) rf2 (.clk(clk), .clr(rst_busy), .din(p2_rank), .dout(ranks[5:3]));
    rank_filter #(.STABLE(RANK_STABLE)) rf3 (.clk(clk), .clr(rst_busy), .din(p3_rank), .dout(ranks[8:6]));
    rank_filter #(.STABLE(RANK_STABLE)) rf4 (.clk(clk), .clr(rst_busy), .din(p4_rank), .dout(ranks[11:9]));

    //------------------------------------------------------------ UART RX
    wire       rx_valid;
    wire [7:0] rx_byte;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) urx (.clk(clk), .rx(uart_txd_in),
                                                 .valid(rx_valid), .data(rx_byte));

    //------------------------------------------------------------ game core
    wire [31:0] scores;
    wire  [1:0] state;
    wire        ev_b, ev_r, ev_g, req_all, r_ok, r_manual, flash_on, flash_ok;
    wire  [1:0] b_player, r_player, r_letter;

    quiz_core #(.RST_PULSE_CYCLES(RST_PULSE_CYCLES), .FLASH_BITS(FLASH_BITS)) core (
        .clk(clk), .por(por),
        .auto_mode(auto_mode), .start_sw(start_sw), .sw2(sw2_mod),
        .btn_lvl(btn_lvl), .btn_rise(btn_rise),
        .plus_rise(plus_rise), .minus_rise(minus_rise),
        .ranks(ranks),
        .rx_valid(rx_valid), .rx_byte(rx_byte),
        .rst_busy(rst_busy), .buzz_en(buzz_en),
        .scores(scores), .leading(leading_led), .state(state),
        .ev_b(ev_b), .b_player(b_player),
        .ev_r(ev_r), .r_player(r_player), .r_letter(r_letter), .r_ok(r_ok), .r_manual(r_manual),
        .ev_g(ev_g), .req_all(req_all),
        .flash_on(flash_on), .flash_ok(flash_ok)
    );

    assign round_rst   =  rst_busy;
    assign round_rst_n = ~rst_busy;

    //------------------------------------------------------------ UART TX
    uart_reporter #(.CLKS_PER_BIT(CLKS_PER_BIT)) rep (
        .clk(clk),
        .auto_mode(auto_mode), .start_sw(start_sw), .state(state),
        .ranks(ranks), .scores(scores),
        .ev_b(ev_b), .b_player(b_player),
        .ev_r(ev_r), .r_player(r_player), .r_letter(r_letter), .r_ok(r_ok), .r_manual(r_manual),
        .ev_g(ev_g), .req_all(req_all),
        .tx(uart_rxd_out)
    );

    //------------------------------------------------------------ display
    reg [HELLO_BITS-1:0] hello_cnt = 0;
    wire hello = ~&hello_cnt;
    always @(posedge clk) begin
        if (ev_g)       hello_cnt <= 0;
        else if (hello) hello_cnt <= hello_cnt + 1'b1;
    end

    seg_display #(.SCAN_BITS(SCAN_BITS), .ZERO_AS_DASH(ZERO_AS_DASH),
                  .SEG_ACTIVE_LOW(SEG_ACTIVE_LOW)) disp (
        .clk(clk), .hello(hello), .show_score(show_score),
        .ranks(ranks), .scores(scores),
        .seg(seg), .select(select), .player_en(player_en)
    );

    //------------------------------------------------------------ RGB LEDs
    // the RGB LEDs are blinding at full drive -> 1/16 duty
    reg [23:0] led_cnt = 0;
    always @(posedge clk) led_cnt <= led_cnt + 1'b1;
    wire dim   = (led_cnt[3:0] == 4'd0);
    wire blink = led_cnt[22];

    localparam S_ANSWER = 2'd2;
    wire answering = auto_mode & (state == S_ANSWER);
    wire l0_r = ~start_sw;
    wire l0_g =  start_sw & buzz_en & ~answering;
    wire l0_b =  start_sw & (answering ? blink : ~buzz_en);

    assign led0_r = dim & l0_r;
    assign led0_g = dim & l0_g;
    assign led0_b = dim & l0_b;
    assign led1_r = dim & flash_on & ~flash_ok;
    assign led1_g = dim & flash_on &  flash_ok;
    assign led1_b = 1'b0;
endmodule
`default_nettype wire
