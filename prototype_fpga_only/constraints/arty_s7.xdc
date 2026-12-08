## =============================================================================
##  Arty S7 (25 / 50) constraints for the grab circuit  (top = arty_s7_top)
##  Pin numbers taken from Digilent's Arty-S7-50 master XDC.
## =============================================================================

## ---- Clock: 12 MHz oscillator --------------------------------------------
set_property -dict { PACKAGE_PIN F14 IOSTANDARD LVCMOS33 } [get_ports { clk }]
create_clock -add -name sys_clk_pin -period 83.333 -waveform {0 41.667} [get_ports { clk }]

## ---- On-board push buttons: meaning depends on SW2 / SW3 (see arty_s7_top.v)
set_property -dict { PACKAGE_PIN G15 IOSTANDARD LVCMOS33 } [get_ports { btn[0] }];   # BTN0
set_property -dict { PACKAGE_PIN K16 IOSTANDARD LVCMOS33 } [get_ports { btn[1] }];   # BTN1
set_property -dict { PACKAGE_PIN J16 IOSTANDARD LVCMOS33 } [get_ports { btn[2] }];   # BTN2
set_property -dict { PACKAGE_PIN H13 IOSTANDARD LVCMOS33 } [get_ports { btn[3] }];   # BTN3

## ---- On-board slide switches (level signals, no debounce needed) ----------
set_property -dict { PACKAGE_PIN H14 IOSTANDARD LVCMOS33 } [get_ports { sw[0] }];    # SW0 start
set_property -dict { PACKAGE_PIN H18 IOSTANDARD LVCMOS33 } [get_ports { sw[1] }];    # SW1 display_select (0=order, 1=score)
set_property -dict { PACKAGE_PIN G18 IOSTANDARD LVCMOS33 } [get_ports { sw[2] }];    # SW2 buttons = players / quizmaster
set_property -dict { PACKAGE_PIN M5  IOSTANDARD SSTL135  } [get_ports { sw[3] }];    # SW3 with SW2 = quizmaster scoring
## SW3 is in the 1.35 V bank 34 (Digilent's constraint). It needs the internal VREF below.
set_property INTERNAL_VREF 0.675 [get_iobanks 34]

## ---- On-board LEDs LD2..LD5 = leading players ------------------------------
set_property -dict { PACKAGE_PIN E18 IOSTANDARD LVCMOS33 } [get_ports { leading_led[0] }];      # LD2 = P1
set_property -dict { PACKAGE_PIN F13 IOSTANDARD LVCMOS33 } [get_ports { leading_led[1] }];      # LD3 = P2
set_property -dict { PACKAGE_PIN E13 IOSTANDARD LVCMOS33 } [get_ports { leading_led[2] }];      # LD4 = P3
set_property -dict { PACKAGE_PIN H15 IOSTANDARD LVCMOS33 } [get_ports { leading_led[3] }];      # LD5 = P4
## For external per-player LEDs use the spare JD pins instead (comment out the 4 lines above):
#set_property -dict { PACKAGE_PIN T13 IOSTANDARD LVCMOS33 } [get_ports { leading_led[0] }];     # JD pin7
#set_property -dict { PACKAGE_PIN R11 IOSTANDARD LVCMOS33 } [get_ports { leading_led[1] }];     # JD pin8
#set_property -dict { PACKAGE_PIN T11 IOSTANDARD LVCMOS33 } [get_ports { leading_led[2] }];     # JD pin9
#set_property -dict { PACKAGE_PIN U11 IOSTANDARD LVCMOS33 } [get_ports { leading_led[3] }];     # JD pin10

## ---- Pmod JA : EXTERNAL buttons ------------------------------------------
## Wire each button between its pin and the Pmod 3V3 pin (pin 6). Idle = 0, pressed = 1.
## Pmod pins 1-4 -> ja[0..3], pins 7-10 -> ja[4..7].
set_property -dict { PACKAGE_PIN L17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { P1 }];              # JA1  buzzer P1
set_property -dict { PACKAGE_PIN L18 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { P2 }];              # JA2  buzzer P2
set_property -dict { PACKAGE_PIN M14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { P3 }];              # JA3  buzzer P3
set_property -dict { PACKAGE_PIN N14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { P4 }];              # JA4  buzzer P4
set_property -dict { PACKAGE_PIN M16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { score_button_p1 }]; # JA7  quizmaster +1 for P1
set_property -dict { PACKAGE_PIN M17 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { score_button_p2 }]; # JA8
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { score_button_p3 }]; # JA9
set_property -dict { PACKAGE_PIN N18 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { score_button_p4 }]; # JA10

## ---- Pmod JB : shared UNITS digit  seg[6:0] (a..g) + select[0] ------------
set_property -dict { PACKAGE_PIN P17 IOSTANDARD LVCMOS33 } [get_ports { seg[0] }];     # JB1  a
set_property -dict { PACKAGE_PIN P18 IOSTANDARD LVCMOS33 } [get_ports { seg[1] }];     # JB2  b
set_property -dict { PACKAGE_PIN R18 IOSTANDARD LVCMOS33 } [get_ports { seg[2] }];     # JB3  c
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports { seg[3] }];     # JB4  d
set_property -dict { PACKAGE_PIN P14 IOSTANDARD LVCMOS33 } [get_ports { seg[4] }];     # JB7  e
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports { seg[5] }];     # JB8  f
set_property -dict { PACKAGE_PIN N15 IOSTANDARD LVCMOS33 } [get_ports { seg[6] }];     # JB9  g
set_property -dict { PACKAGE_PIN P16 IOSTANDARD LVCMOS33 } [get_ports { select[0] }];  # JB10 (optional, for an external 2->4 decoder)

## ---- Pmod JC : shared TENS digit  seg[13:7] (a..g) + select[1] ------------
set_property -dict { PACKAGE_PIN U15 IOSTANDARD LVCMOS33 } [get_ports { seg[7] }];     # JC1  a
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports { seg[8] }];     # JC2  b
set_property -dict { PACKAGE_PIN U17 IOSTANDARD LVCMOS33 } [get_ports { seg[9] }];     # JC3  c
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports { seg[10] }];    # JC4  d
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 } [get_ports { seg[11] }];    # JC7  e
set_property -dict { PACKAGE_PIN P13 IOSTANDARD LVCMOS33 } [get_ports { seg[12] }];    # JC8  f
set_property -dict { PACKAGE_PIN R13 IOSTANDARD LVCMOS33 } [get_ports { seg[13] }];    # JC9  g
set_property -dict { PACKAGE_PIN V14 IOSTANDARD LVCMOS33 } [get_ports { select[1] }];  # JC10 (optional, for an external 2->4 decoder)

## ---- Pmod JD : player display enables (drive one transistor per player) ---
set_property -dict { PACKAGE_PIN V15 IOSTANDARD LVCMOS33 } [get_ports { player_en[0] }];  # JD1  P1 display pair
set_property -dict { PACKAGE_PIN U12 IOSTANDARD LVCMOS33 } [get_ports { player_en[1] }];  # JD2  P2
set_property -dict { PACKAGE_PIN V13 IOSTANDARD LVCMOS33 } [get_ports { player_en[2] }];  # JD3  P3
set_property -dict { PACKAGE_PIN T12 IOSTANDARD LVCMOS33 } [get_ports { player_en[3] }];  # JD4  P4

## ---- Configuration (from Digilent master XDC) ------------------------------
set_property BITSTREAM.CONFIG.CONFIGRATE 50 [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property CONFIG_MODE SPIx4 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
