# Arty S7-25 quiz buzzer: IC player part + FPGA quizmaster + PC quiz window

```
rtl/arty_s7_top.v     top module (set as Vivado top)
rtl/quiz_core.v       round reset, first player, answer judging, scores (-9..99)
rtl/seg_display.v     4 players x 2 digits, multiplexed (same wiring as before)
rtl/uart_reporter.v   FPGA -> PC status lines
rtl/support.v         debounce, rank_filter, uart_rx, uart_tx, bcd99
xdc/arty_s7_25.xdc    all pins
python/quiz_gui.py    quiz window (automatic mode) + built-in board simulator
python/questions.json question bank (edit freely)
sim/tb_top.v          self-checking Verilog testbench (talks over the real UART pins)
sim/test_gui.py       headless test of the quiz window
```

## Controls

| Control | What it does |
|---|---|
| **SW0** | 0 = manual mode, 1 = automatic mode (the quiz window pops up) |
| **SW1** | display: 0 = buzz order, 1 = scores |
| **SW2** | modifier: **BTN0 alone = new round**, **SW2 + BTN0 = new game** (scores to 0) |
| **SW3** | start/off. Off closes the buzzers (`buzz_en` = 0) and LD0 turns red |
| **BTN0** | new round. It drives `round_rst` / `round_rst_n` out to the ICs. In automatic mode, while the 1st player is answering, BTN0 = **D** instead |
| **BTN1..BTN3** | automatic: BTN3 = **A**, BTN2 = **B**, BTN1 = **C** (only while the 1st player is answering) |
| manual mode | BTN3 = 1st player correct (+1), BTN2 = 1st player wrong (-1). One judgement per round; BTN0 opens the next round |
| JA1-4 / JA7-10 | optional quizmaster pad: -1 / +1 for P1..P4, works in both modes |
| LD2..LD5 | leading player(s). All off while every score is equal |
| LD0 (RGB) | red = SW3 off, green = buzzers open, blue = waiting for the PC, blinking blue = waiting for the answer |
| LD1 (RGB) | ~1.4 s flash: green = last answer correct, red = wrong |

Scores: correct +1, wrong -1, clamped to **-9 … 99**. A negative score shows as `-5` (the tens digit shows the minus sign).
After power-up or a new game the displays show `HE LL O` for about 3 s.

## Wiring to the IC board

| Signal | Direction | Arty pin | Header |
|---|---|---|---|
| P1 rank bit0, bit1, bit2 | IC → FPGA | L13, N13, L16 | ChipKIT IO0, IO1, IO2 |
| P2 rank bit0, bit1, bit2 | IC → FPGA | R14, T14, R16 | IO3, IO4, IO5 |
| P3 rank bit0, bit1, bit2 | IC → FPGA | R17, V17, R15 | IO6, IO7, IO8 |
| P4 rank bit0, bit1, bit2 | IC → FPGA | T15, H16, H17 | IO9, IO10, IO11 |
| `round_rst` (active high) | FPGA → IC | K14 | IO12 |
| `ic_clk` 1 MHz, 50 % | FPGA → IC | G16 | IO13 |
| `round_rst_n` (active low, for 74xx CLR) | FPGA → IC | G13 | A0 |
| `buzz_en` (1 = buzzers may register) | FPGA → IC | B16 | A1 |
| GND | — | GND | any GND pin. **Connect the grounds together** |

The displays (JB, JC, JD) are wired exactly as before.

**What the FPGA expects from the ICs:** each player's 3-bit rank is 0 until that player presses, then 1–4, held until reset. Codes 5–7 show as `E` (handy for finding a swapped wire). The inputs have pull-downs, so an unplugged wire reads 0. A rank has to be stable for 2 µs before it's accepted, which hides glitches while the IC outputs settle.

**Round reset:** a 100 µs pulse goes out at power-up, on every new question, on BTN0 (held for as long as BTN0 is held) and on a new game. That's 100 clock edges at 1 MHz, so synchronous-clear ICs (74x163) reset as well as asynchronous ones.

**buzz_en:** gate each buzzer input with it (AND gate, or the latch enable). In automatic mode it only goes high once the PC has shown a question, so nobody can buzz early. It also stays low during the reset pulse. If you leave it unused, everything still works, but early presses count.

### ⚠ Voltage levels

The Arty S7 I/O is **3.3 V and not 5 V tolerant.**

* **IC → FPGA (12 rank wires):** if the IC board runs at 5 V (74LS / 74HC / 74HCT), put a level shifter in between, e.g. two **74LVC245**s (or 74LVC244s) powered from the Arty's 3.3 V. Their inputs accept 5 V. If the ICs run at 3.3 V (74HC / 74LVC), connect them directly.
* **FPGA → IC (clock, resets, buzz_en):** 3.3 V is a valid high for **74LS and 74HCT** at 5 V. It's **not** valid for **74HC at 5 V** (needs 3.5 V), so in that case use a 74HCT buffer (e.g. 74HCT244) in between.
* Keep the 1 MHz clock wire short. A 47–100 Ω series resistor at the Arty end helps against ringing.

## Automatic mode (PC quiz)

1. `pip install pyserial`, then `python python/quiz_gui.py` (or `--port COM5`, or `--port /dev/ttyUSB1`). The Arty UART is the board's micro-USB port. The script picks the FTDI port automatically, and the window also has a port box with a Connect button.
2. Flip **SW0** up. The window pops to the front. Flip **SW3** up and the first question appears. The PC sends the correct letter to the FPGA, which resets the ICs and opens the buzzers.
3. The FPGA locks in the player whose rank is 1. The window shows "Player n – answer on the board". That player presses BTN3/2/1/0 = A/B/C/D.
4. The FPGA judges the answer and updates the score, the window shows correct/wrong for 4 s, and then the next question starts.

Time limits: 30 s to buzz, 15 s to answer (`--buzz-time`, `--answer-time`, 0 = no limit). A time-out gives no points.
SW3 off pauses the quiz (the current question is asked again when SW3 goes back on). SW0 off minimises the window (`--no-hide` keeps it open).
"New game" in the window, or SW2 + BTN0 on the board, sets scores to 0 and restarts the questions.
Other options: `--shuffle`, `--fullscreen`, `--questions my.json`. **No board?** Run `python python/quiz_gui.py --sim` for an on-screen simulator (keys 1–4 buzz, a/b/c/d answer).

Question format (`questions.json`):
```json
[{"question": "Which gate is universal?", "options": ["XOR","NAND","OR","XNOR"], "answer": "B"}]
```

### Serial protocol (115200 8N1)
PC → FPGA, single bytes: `A`–`D` new question with that correct answer · `X` cancel · `Z` new game · `?` full status.
FPGA → PC, one line each: `G` game reset · `M<auto><start>` · `O<r1r2r3r4>` ranks · `B<p>` first player · `R<p><L><ok>` judgement (`L` = `-` for a manual judgement) · `S+03-01+00+12` scores.
Scores live in the FPGA. The PC only mirrors them, so the 7-segment displays and the window always agree.

## Vivado

1. New RTL project, part **xc7s25csga324-1** (Arty S7-25).
2. Add `rtl/*.v` as design sources and `xdc/arty_s7_25.xdc` as the constraint file. Set the top to **arty_s7_top**.
3. Generate the bitstream and program the device. To keep it after power-off, add the configuration memory **s25fl128sxxxxxx0-spi-x1_x2_x4** and program the flash.

If your displays are common-anode, set `SEG_ACTIVE_LOW = 1` on the top module.

## Simulation

```
iverilog -g2012 -o tb sim/tb_top.v rtl/*.v && vvp tb        # -> ALL TESTS PASSED
xvfb-run python sim/test_gui.py                              # -> ALL GUI TESTS PASSED (or run without xvfb on a desktop)
```
