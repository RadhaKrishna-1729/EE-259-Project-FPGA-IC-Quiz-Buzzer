## =============================================================================
##  Arty S7-25 constraints - quiz buzzer, IC player part   (top = arty_s7_top)
##  Pin numbers from Digilent's Arty-S7-25 master XDC.
## =============================================================================

## ---- Clock: 12 MHz oscillator --------------------------------------------
set_property -dict { PACKAGE_PIN F14 IOSTANDARD LVCMOS33 } [get_ports { clk }]
create_clock -add -name sys_clk_pin -period 83.333 -waveform {0 41.667} [get_ports { clk }]

## ---- Push buttons ----------------------------------------------------------
##  BTN0 = new round (SW2 up: new game) / answer D       BTN1 = answer C
##  BTN2 = answer B / manual "wrong"                     BTN3 = answer A / manual "correct"
set_property -dict { PACKAGE_PIN G15 IOSTANDARD LVCMOS33 } [get_ports { btn[0] }]
set_property -dict { PACKAGE_PIN K16 IOSTANDARD LVCMOS33 } [get_ports { btn[1] }]
set_property -dict { PACKAGE_PIN J16 IOSTANDARD LVCMOS33 } [get_ports { btn[2] }]
set_property -dict { PACKAGE_PIN H13 IOSTANDARD LVCMOS33 } [get_ports { btn[3] }]

## ---- Slide switches --------------------------------------------------------
set_property -dict { PACKAGE_PIN H14 IOSTANDARD LVCMOS33 } [get_ports { sw[0] }];   # SW0 0 = manual, 1 = automatic
set_property -dict { PACKAGE_PIN H18 IOSTANDARD LVCMOS33 } [get_ports { sw[1] }];   # SW1 display 0 = order, 1 = score
set_property -dict { PACKAGE_PIN G18 IOSTANDARD LVCMOS33 } [get_ports { sw[2] }];   # SW2 with BTN0 = new game
set_property -dict { PACKAGE_PIN M5  IOSTANDARD SSTL135  } [get_ports { sw[3] }];   # SW3 start / off
## SW3 sits in the 1.35 V bank 34 -> internal VREF required (Digilent note)
set_property INTERNAL_VREF 0.675 [get_iobanks 34]

## ---- LEDs ------------------------------------------------------------------
set_property -dict { PACKAGE_PIN E18 IOSTANDARD LVCMOS33 } [get_ports { leading_led[0] }];  # LD2 = P1 leading
set_property -dict { PACKAGE_PIN F13 IOSTANDARD LVCMOS33 } [get_ports { leading_led[1] }];  # LD3 = P2
set_property -dict { PACKAGE_PIN E13 IOSTANDARD LVCMOS33 } [get_ports { leading_led[2] }];  # LD4 = P3
set_property -dict { PACKAGE_PIN H15 IOSTANDARD LVCMOS33 } [get_ports { leading_led[3] }];  # LD5 = P4
set_property -dict { PACKAGE_PIN J15 IOSTANDARD LVCMOS33 } [get_ports { led0_r }];          # LD0 RGB: state
set_property -dict { PACKAGE_PIN G17 IOSTANDARD LVCMOS33 } [get_ports { led0_g }]
set_property -dict { PACKAGE_PIN F15 IOSTANDARD LVCMOS33 } [get_ports { led0_b }]
set_property -dict { PACKAGE_PIN E15 IOSTANDARD LVCMOS33 } [get_ports { led1_r }];          # LD1 RGB: last answer
set_property -dict { PACKAGE_PIN F18 IOSTANDARD LVCMOS33 } [get_ports { led1_g }]
set_property -dict { PACKAGE_PIN E14 IOSTANDARD LVCMOS33 } [get_ports { led1_b }]

## ---- USB-UART (same micro-USB cable used for programming) -------------------
set_property -dict { PACKAGE_PIN V12 IOSTANDARD LVCMOS33 } [get_ports { uart_txd_in }];     # PC -> FPGA
set_property -dict { PACKAGE_PIN R12 IOSTANDARD LVCMOS33 } [get_ports { uart_rxd_out }];    # FPGA -> PC

## ---- ChipKIT outer digital header IO0..IO11 : ranks FROM the IC board -------
##  3-bit binary per player, bit 0 = LSB.  Pull-downs: an unplugged wire reads 0.
##  !! 3.3 V ONLY - see README (74HC/74HCT at 5 V need a level shifter) !!
set_property -dict { PACKAGE_PIN L13 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p1_rank[0] }];  # IO0
set_property -dict { PACKAGE_PIN N13 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p1_rank[1] }];  # IO1
set_property -dict { PACKAGE_PIN L16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p1_rank[2] }];  # IO2
set_property -dict { PACKAGE_PIN R14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p2_rank[0] }];  # IO3
set_property -dict { PACKAGE_PIN T14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p2_rank[1] }];  # IO4
set_property -dict { PACKAGE_PIN R16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p2_rank[2] }];  # IO5
set_property -dict { PACKAGE_PIN R17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p3_rank[0] }];  # IO6
set_property -dict { PACKAGE_PIN V17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p3_rank[1] }];  # IO7
set_property -dict { PACKAGE_PIN R15 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p3_rank[2] }];  # IO8
set_property -dict { PACKAGE_PIN T15 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p4_rank[0] }];  # IO9
set_property -dict { PACKAGE_PIN H16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p4_rank[1] }];  # IO10
set_property -dict { PACKAGE_PIN H17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { p4_rank[2] }];  # IO11

## ---- Outputs TO the IC board ------------------------------------------------
set_property -dict { PACKAGE_PIN K14 IOSTANDARD LVCMOS33 } [get_ports { round_rst }];       # IO12  round reset, active HIGH
set_property -dict { PACKAGE_PIN G16 IOSTANDARD LVCMOS33 } [get_ports { ic_clk }];          # IO13  1 MHz clock
set_property -dict { PACKAGE_PIN G13 IOSTANDARD LVCMOS33 } [get_ports { round_rst_n }];     # A0    round reset, active LOW (74xx CLR)
set_property -dict { PACKAGE_PIN B16 IOSTANDARD LVCMOS33 } [get_ports { buzz_en }];         # A1    1 = buzzers may register (SW3)
set_property -dict { DRIVE 8 SLEW SLOW } [get_ports { ic_clk round_rst round_rst_n buzz_en }]
## ic_clk is an ordinary output driven from a flop, not a clock net for the FPGA
set_false_path -to [get_ports { ic_clk round_rst round_rst_n buzz_en }]
set_false_path -from [get_ports { p1_rank[*] p2_rank[*] p3_rank[*] p4_rank[*] }]

## ---- Pmod JA : optional quizmaster pad (button to Pmod 3V3, pin 6/12) -------
set_property -dict { PACKAGE_PIN L17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { minus_btn[0] }];  # JA1  -1 P1
set_property -dict { PACKAGE_PIN L18 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { minus_btn[1] }];  # JA2  -1 P2
set_property -dict { PACKAGE_PIN M14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { minus_btn[2] }];  # JA3  -1 P3
set_property -dict { PACKAGE_PIN N14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { minus_btn[3] }];  # JA4  -1 P4
set_property -dict { PACKAGE_PIN M16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { plus_btn[0] }];   # JA7  +1 P1
set_property -dict { PACKAGE_PIN M17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { plus_btn[1] }];   # JA8  +1 P2
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { plus_btn[2] }];   # JA9  +1 P3
set_property -dict { PACKAGE_PIN N18 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { plus_btn[3] }];   # JA10 +1 P4

## ---- Pmod JB : shared UNITS digit seg[6:0] (a..g) + select[0] -------------
set_property -dict { PACKAGE_PIN P17 IOSTANDARD LVCMOS33 } [get_ports { seg[0] }];     # JB1  a
set_property -dict { PACKAGE_PIN P18 IOSTANDARD LVCMOS33 } [get_ports { seg[1] }];     # JB2  b
set_property -dict { PACKAGE_PIN R18 IOSTANDARD LVCMOS33 } [get_ports { seg[2] }];     # JB3  c
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports { seg[3] }];     # JB4  d
set_property -dict { PACKAGE_PIN P14 IOSTANDARD LVCMOS33 } [get_ports { seg[4] }];     # JB7  e
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports { seg[5] }];     # JB8  f
set_property -dict { PACKAGE_PIN N15 IOSTANDARD LVCMOS33 } [get_ports { seg[6] }];     # JB9  g
set_property -dict { PACKAGE_PIN P16 IOSTANDARD LVCMOS33 } [get_ports { select[0] }];  # JB10

## ---- Pmod JC : shared TENS digit seg[13:7] (a..g) + select[1] -------------
set_property -dict { PACKAGE_PIN U15 IOSTANDARD LVCMOS33 } [get_ports { seg[7] }];     # JC1  a
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports { seg[8] }];     # JC2  b
set_property -dict { PACKAGE_PIN U17 IOSTANDARD LVCMOS33 } [get_ports { seg[9] }];     # JC3  c
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports { seg[10] }];    # JC4  d
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 } [get_ports { seg[11] }];    # JC7  e
set_property -dict { PACKAGE_PIN P13 IOSTANDARD LVCMOS33 } [get_ports { seg[12] }];    # JC8  f
set_property -dict { PACKAGE_PIN R13 IOSTANDARD LVCMOS33 } [get_ports { seg[13] }];    # JC9  g
set_property -dict { PACKAGE_PIN V14 IOSTANDARD LVCMOS33 } [get_ports { select[1] }];  # JC10

## ---- Pmod JD : player display enables (one transistor per player) ----------
set_property -dict { PACKAGE_PIN V15 IOSTANDARD LVCMOS33 } [get_ports { player_en[0] }];  # JD1 P1
set_property -dict { PACKAGE_PIN U12 IOSTANDARD LVCMOS33 } [get_ports { player_en[1] }];  # JD2 P2
set_property -dict { PACKAGE_PIN V13 IOSTANDARD LVCMOS33 } [get_ports { player_en[2] }];  # JD3 P3
set_property -dict { PACKAGE_PIN T12 IOSTANDARD LVCMOS33 } [get_ports { player_en[3] }];  # JD4 P4
## JD7..JD10 (T13 R11 T11 U11) are spare.

## ---- Configuration (Digilent master XDC) -----------------------------------
set_property BITSTREAM.CONFIG.CONFIGRATE 50 [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property CONFIG_MODE SPIx4 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
