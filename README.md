<div align="center">

# 🔔 Grab Circuit: FPGA + Discrete-IC Quiz Buzzer System

**A 4-player quiz buzzer that detects who pressed first, ranks every response and keeps score.**
**The player logic is hand-built from ~32 basic logic ICs; the quizmaster runs on an Arty S7 FPGA, with an optional PC quiz window.**

![Course](https://img.shields.io/badge/course-EE%20259%20Digital%20Lab-blue)
![FPGA](https://img.shields.io/badge/FPGA-Arty%20S7--25%20(Spartan--7)-red)
![ICs](https://img.shields.io/badge/player%20part-~32%20logic%20ICs-black)
![HDL](https://img.shields.io/badge/HDL-Verilog-informational)
![GUI](https://img.shields.io/badge/GUI-Python%20%2B%20UART-yellow)

<img src="docs/images/setup_bench.jpg" width="85%" alt="Complete setup on the lab bench"/>

</div>

---

## Contents

1. [The problem](#the-problem)
2. [Our solution at a glance](#our-solution-at-a-glance)
3. [System architecture](#system-architecture)
4. [Player part: built from ICs](#player-part-built-from-ics)
5. [Quizmaster part: on the FPGA](#quizmaster-part-on-the-fpga)
6. [Driving 8 seven-segment displays with 18 wires](#driving-8-seven-segment-displays-with-18-wires)
7. [Automatic mode: PC quiz with ± marking](#automatic-mode-pc-quiz-with--marking)
8. [Photos](#photos)
9. [Repository layout](#repository-layout)
10. [How to build and run](#how-to-build-and-run)
11. [Team](#team)

---

## The problem

> **PS3: Implementation of a Grab Circuit**
>
> Four contenders want to replace your class representative, and a questionnaire decides who wins. Each contender has a push button to show they are ready to answer. The circuit must detect **who pressed first** and also **the order in which all of them responded**. After the answers, an LED must show the player with the **maximum points**; **if there is a tie, both LEDs glow**. Each player has a 7-segment display and an LED: the display shows (i) their current **score** and (ii) their **response order**, and the LED shows who is currently **leading**.

## Our solution at a glance

All of the logic below (latching, rank detection, scoring, display multiplexing, the quiz protocol) is **our own design**. The player part uses **only basic logic ICs** on breadboards: no microcontroller, no ready-made encoder modules, no IP cores.

| | |
|---|---|
| 🧱 **~32 discrete logic ICs** (approximate count from the board photos) across 7 breadboards build the complete player part: input latches, a "how many have pressed" counter, and per-player rank registers |
| 🧮 **Rank = number of players who have pressed so far.** A 4-input ones-counter made from XOR/AND gates gives this count directly, so no priority encoder or sequential arbiter is needed |
| 🖥️ **Arty S7 FPGA quizmaster**: scores, leader LEDs (ties light several), order/score display switch, "HELLO" splash at start-up |
| 🔢 **8 seven-segment displays (56 segments) driven by just 18 wires** using time-multiplexing (each player refreshed about 1,460 times a second) |
| 🎮 **Two modes**: *manual* (the host judges answers with buttons) and *automatic* (a PC window asks multiple-choice questions with **+1 / −1 marking**) |
| 🔌 **FPGA ↔ PC over UART** at 115200 baud with our own single-byte command / status-line protocol. Scores live in the FPGA and the PC only mirrors them |

---

## System architecture

```mermaid
flowchart LR
    subgraph PLAYERS["Player part · breadboards · ~32 logic ICs"]
        BTN["4 buzzer buttons<br/>P1–P4"] --> LATCH["Input latches<br/>(who has pressed)"]
        LATCH --> CNT["Ones-counter<br/>A = ⊕Pi · B = ⊕(Pi·Pj) · C = ∏Pi"]
        CNT --> DEC["3→8 decoder<br/>one / two / three / four"]
        DEC --> RANK["Per-player rank registers<br/>(capture once, then hold)"]
        LATCH --> RANK
    end

    subgraph FPGA["Quizmaster part · Arty S7-25 FPGA"]
        FILT["Rank filter<br/>sync + 2 µs stable"] --> CORE["quiz_core<br/>first player · judging · scores −9…99"]
        CORE --> LEAD["Leader LEDs<br/>(ties allowed)"]
        CORE --> DISP["seg_display<br/>order / score · HELLO"]
        CORE <--> UART["UART RX/TX<br/>115200 8N1"]
    end

    RANK -- "3-bit rank × 4 players<br/>(12 wires)" --> FILT
    CORE -- "ic_clk 1 MHz · round_rst · buzz_en" --> PLAYERS
    DISP -- "14-bit segment bus<br/>+ 4 player enables" --> SEG["8 × 7-segment displays"]
    UART <-- "USB" --> PC["PC quiz window<br/>quiz_gui.py"]
```

---

## Player part: built from ICs

<p align="center">
  <img src="docs/images/player_part_sketch.jpg" height="420" alt="Hand-drawn block diagram of the player part"/>
  &nbsp;
  <img src="docs/images/top_view_all_boards.jpg" height="420" alt="Top view of all breadboards and the Arty S7"/>
</p>
<p align="center"><i>Left: our block diagram (buttons → debounce → flip-flops → custom ones-decoder → AND gates → rank flip-flops → FPGA). Right: the finished boards.</i></p>

### The key idea: your rank is how many people have pressed, including you

When a player presses, their input latch sets. At that moment, the number of latched players is that player's finishing position:

| Event | Players latched | That player's rank |
|---|---|---|
| First press | 1 | **1st** |
| Second press | 2 | **2nd** |
| Third press | 3 | **3rd** |
| Fourth press | 4 | **4th** |

So the whole ordering problem reduces to **counting the 1s** among the four latch outputs, then letting each player **capture the count once** and hold it.

### 1. Input latches

Each buzzer sets a flip-flop (`S` = button, `R` = round reset) that stays set until the quizmaster starts a new round. Presses are only accepted while the round is open (`start` / `buzz_en`).

### 2. Ones-counter: four inputs → binary count

We derived the population count of four bits directly as gate equations:

```
A = P1 ⊕ P2 ⊕ P3 ⊕ P4                                       (count bit 0: odd number pressed)
B = P1P2 ⊕ P1P3 ⊕ P1P4 ⊕ P2P3 ⊕ P2P4 ⊕ P3P4                 (count bit 1)
C = P1 · P2 · P3 · P4                                         (count bit 2: all four pressed)
```

`CBA` is the count 0–4 in binary. It feeds a 3-to-8 decoder whose outputs `one`, `two`, `three` and `four` are one-hot.

> Why does **B** work? Bit 1 of the count is 1 exactly when 2 or 3 players have pressed. The number of pressed pairs is C(n, 2) = 0, 0, 1, 3, 6 for n = 0…4, which is odd only for n = 2 and n = 3. XOR-ing all six pair-ANDs therefore gives bit 1 with no adder.

<p align="center"><img src="docs/images/schematic_ones_counter.jpg" width="90%" alt="Ones-counter + 3-to-8 decoder"/></p>

### 3. Per-player rank registers

Each player has four rank flip-flops. Flip-flop *k* sets when **(player latched) AND (count == k)**. A NOR of the player's own rank bits forms the enable, so after the first capture the register **locks** and later presses by others can't overwrite it.

<p align="center"><img src="docs/images/schematic_order_decider.jpg" width="80%" alt="Order decider for one player"/></p>

### 4. Interface to the FPGA

Each player's rank goes to the FPGA as **3 bits (0 = not pressed, 1–4 = position)**, so 12 wires for all four players. The FPGA sends back a **1 MHz clock**, an active-high and an active-low **round reset** (for 74xx `CLR` pins) and **`buzz_en`**, which keeps the buzzers closed until a question is on screen. On the FPGA side each rank is synchronized and must stay stable for 2 µs before it's accepted, which filters glitches while the IC outputs settle.

> Pin-by-pin wiring and 5 V ↔ 3.3 V level-shifting notes: [`final/README.md`](final/README.md#wiring-to-the-ic-board)

<details>
<summary><b>📐 Same logic in Verilog</b> (the FPGA-only prototype used to verify it before wiring the ICs)</summary>

Before building on breadboards, we modelled the player part structurally in Verilog ([`prototype_fpga_only/rtl/`](prototype_fpga_only/rtl/)) with one module per hardware block. That made it easy to check the logic in simulation and on the FPGA first.

| Module | Hardware block |
|---|---|
| [`player_part.v`](prototype_fpga_only/rtl/player_part.v) | Whole player board |
| [`sr_latch.v`](prototype_fpga_only/rtl/sr_latch.v) | Clocked SR flip-flop with enable (input and rank latches) |
| [`custom_number_of_1s_decoder.v`](prototype_fpga_only/rtl/custom_number_of_1s_decoder.v) | Ones-counter (A, B, C equations) |
| [`decoder_3_to_8.v`](prototype_fpga_only/rtl/decoder_3_to_8.v) | 3-to-8 decoder |
| [`player_order_decider.v`](prototype_fpga_only/rtl/player_order_decider.v) | Per-player rank capture-and-hold |

<img src="docs/images/schematic_player_part.jpg" width="100%" alt="Player part schematic"/>
<img src="docs/images/schematic_core.jpg" width="100%" alt="Player part + quizmaster part"/>
</details>

---

## Quizmaster part: on the FPGA

> Final design: [`final/rtl/`](final/rtl/), top module [`arty_s7_top.v`](final/rtl/arty_s7_top.v)

| Feature | How it works |
|---|---|
| **First player** | The player whose rank is 1 is locked in as the one answering |
| **Scoring** | Correct = **+1**, wrong = **−1**, kept between **−9 and 99**. Negative scores show as `-5` |
| **Leader LEDs** | Every player whose score equals the maximum lights up, so **ties light several LEDs**. All off while everyone is equal |
| **Display mode** | SW1 picks **buzz order** (1–4, `-` = not pressed) or **score** |
| **Start-up** | `HE LL O` across the displays for about 3 s after power-up or a new game |
| **Clean inputs** | Every button is synchronized and debounced (about 5.5 ms) and produces one pulse per press |
| **Round control** | New round = 100 µs reset pulse to the ICs (100 edges of the 1 MHz clock, so synchronous-clear ICs reset too); SW2 + BTN0 = new game |
| **Status LEDs** | RGB LD0: red = stopped, green = buzzers open, blue = waiting for the PC. LD1 flashes green or red for a correct or wrong answer |

### Manual mode (SW0 = 0)
The host asks a question out loud. After the first player answers, **BTN3 = correct (+1)** and **BTN2 = wrong (−1)**. One judgement per round; BTN0 opens the next round. An optional external pad on Pmod JA gives the host direct ±1 buttons for each player.

---

## Driving 8 seven-segment displays with 18 wires

Each player has 2 digits, so there are **8 displays × 7 segments = 56 segment lines**. Wiring each one to the FPGA directly would use more I/O than we had available.

**Our solution:** all four players share **one 14-wire segment bus** (7 for the tens digit and 7 for the units digit), plus **4 enable wires** that pick which player's pair of digits is lit. The FPGA scans the players one after another, refreshing each about **1,460 times a second** in the final design (about 370 in the prototype). That's far too fast for the eye to see, so all eight digits look steadily lit. A short blank at the start of each player's slot lets the bus change while every display is dark, which prevents ghosting.

**56 → 18 wires.** If you film the displays with a phone camera you can see the scanning.

---

## Automatic mode: PC quiz with ± marking

<p align="center"><img src="docs/images/setup_quiz_window.jpg" width="80%" alt="PC quiz window during a game"/></p>

Flip **SW0** up and the quiz window ([`final/python/quiz_gui.py`](final/python/quiz_gui.py)) comes to the front:

1. The PC shows a multiple-choice question (50 digital-logic questions in [`questions.json`](final/python/questions.json)) and sends the **correct letter** to the FPGA.
2. The FPGA resets the ICs and **opens the buzzers** (`buzz_en`), so nobody can buzz before the question appears.
3. The first player to buzz answers on the board: **BTN3 / BTN2 / BTN1 / BTN0 = A / B / C / D**.
4. The **FPGA judges** the answer and updates the score. The window shows the result and moves to the next question. Time limits: 30 s to buzz, 15 s to answer.

**Serial protocol (115200 8N1), designed by us:**

| Direction | Message | Meaning |
|---|---|---|
| PC → FPGA | `A` `B` `C` `D` | New question; this letter is correct |
| PC → FPGA | `X` / `Z` / `?` | Cancel question / new game / send full status |
| FPGA → PC | `B<p>` | Player *p* buzzed first |
| FPGA → PC | `R<p><L><ok>` | Player *p* answered *L*, correct or wrong |
| FPGA → PC | `S+03-01+00+12` | All four scores |
| FPGA → PC | `O<r1r2r3r4>` · `M..` · `G` | Ranks · switch state · game reset |

The **scores live only in the FPGA**; the PC mirrors them, so the 7-segment displays and the window can never disagree. No board? `python final/python/quiz_gui.py --sim` runs an on-screen simulator.

---

## Photos

| | |
|---|---|
| <img src="docs/images/setup_full_view.jpg"/> | <img src="docs/images/setup_bench.jpg"/> |
| Complete system: IC boards, displays, Arty S7 and quiz window | Lab bench with the power supply, function generator and oscilloscope used for debugging |

<p align="center">
  <img src="docs/images/closeup_buzzer_board.jpg" width="32%" alt="Buzzer board with push buttons"/>
  <img src="docs/images/closeup_logic_board_1.jpg" width="32%" alt="Logic board"/>
  <img src="docs/images/closeup_logic_board_2.jpg" width="32%" alt="Logic board"/>
</p>
<p align="center"><i>Close-ups: buzzer board with the four push buttons, and two of the logic boards.</i></p>

---

## Repository layout

```
EE-259-Project-FPGA-IC-Quiz-Buzzer/
├── final/                          ← final system: IC player part + FPGA quizmaster + PC window
│   ├── rtl/
│   │   ├── arty_s7_top.v           top level: clocks to ICs, debouncing, rank filters, LEDs
│   │   ├── quiz_core.v             round reset, first player, answer judging, scores (−9…99)
│   │   ├── seg_display.v           4 players × 2 digits on one multiplexed bus, HELLO splash
│   │   ├── uart_reporter.v         FPGA → PC status lines
│   │   └── support.v               debounce, rank_filter, uart_rx, uart_tx, bcd99
│   ├── xdc/arty_s7_25.xdc          pin constraints (Arty S7-25)
│   ├── python/
│   │   ├── quiz_gui.py             quiz window + built-in board simulator
│   │   └── questions.json          question bank (editable)
│   ├── sim/
│   │   ├── tb_top.v                self-checking testbench, drives the real UART pins
│   │   └── test_gui.py             headless GUI test
│   └── README.md                   detailed controls, wiring, voltage levels, protocol
├── prototype_fpga_only/            ← first version: the whole system on the FPGA
│   ├── rtl/                        player part modelled gate-by-gate + quizmaster (score 0–20)
│   └── constraints/arty_s7.xdc
└── docs/
    ├── EE259_Grab_Circuit_presentation.pdf
    └── images/                     photos and schematics
```

### Prototype vs. final

| | Prototype (`prototype_fpga_only/`) | Final (`final/`) |
|---|---|---|
| Player part | Verilog on the FPGA (structural model of the IC logic) | **~32 discrete logic ICs** on breadboards |
| Buzzers | Arty buttons or Pmod pins | Real push buttons on the IC board |
| Rank format | One-hot, 4 bits per player | 3-bit binary, 0–4 |
| Scoring | +1 per button, 0–20 | +1 / −1, −9 to 99 |
| Modes | Manual | Manual + automatic (PC quiz over UART) |

---

## How to build and run

**FPGA (Vivado):**
1. New RTL project for part **`xc7s25csga324-1`** (Arty S7-25).
2. Add `final/rtl/*.v` as design sources and `final/xdc/arty_s7_25.xdc` as constraints. The top module is **`arty_s7_top`**.
3. Generate the bitstream and program the board. For common-anode displays, set `SEG_ACTIVE_LOW = 1`.

**IC board:** connect the 12 rank wires, `ic_clk`, `round_rst` / `round_rst_n`, `buzz_en` and **a common ground**. The Arty's I/O is 3.3 V, so use level shifters if the ICs run at 5 V. Details are in [`final/README.md`](final/README.md).

**PC quiz window:**
```bash
pip install pyserial
python final/python/quiz_gui.py              # auto-detects the Arty's USB-UART
python final/python/quiz_gui.py --sim        # no hardware needed
```

**Simulation:**
```bash
iverilog -g2012 -o tb final/sim/tb_top.v final/rtl/*.v && vvp tb
python final/sim/test_gui.py
```

---

## Team

**EE 259 Digital Lab, Lab Project (Groups G7 & G16, Batch B1)**

- Aditya Patidar
- Sharan Naik
- K Radha Krishna
- Sameer Md

Full presentation: [`docs/EE259_Grab_Circuit_presentation.pdf`](docs/EE259_Grab_Circuit_presentation.pdf)
