#!/usr/bin/env python3
"""
Quiz window for the Arty S7 buzzer (automatic mode).

    python quiz_gui.py                      # auto-detects the Arty USB-UART port
    python quiz_gui.py --port COM5          # or pick the port yourself
    python quiz_gui.py --sim                # no board: on-screen simulator

Flip SW0 up (automatic) and the window pops up. With SW3 up (start) the first
question appears and the buzzers open. The player ranked 1st walks to the board
and answers on the push buttons:  BTN3 = A, BTN2 = B, BTN1 = C, BTN0 = D.
Correct +1, wrong -1 (never below -9). Scores live in the FPGA; this window
mirrors them.

Needs:  pip install pyserial      (tkinter ships with Python)

Serial protocol, 115200 8N1
  PC -> FPGA (single bytes)
     A B C D   new question, correct answer = that letter (resets the round)
     X         cancel question (time-out / skip)
     Z         new game (all scores 0)
     ?         send full status
  FPGA -> PC (lines)
     G                 game reset
     M<auto><start>    switch state, e.g. M11
     O<r1><r2><r3><r4> buzz ranks, 0 = not pressed
     B<p>              player p buzzed first, now answering
     R<p><L><ok>       answer: player, letter ('-' = manual judgement), 1/0
     S<+nn>x4          scores, e.g. S+03-01+00+12
"""
import argparse
import json
import os
import queue
import random
import sys
import threading
import time
import tkinter as tk
from tkinter import ttk, messagebox

try:
    import serial
    import serial.tools.list_ports
except ImportError:                       # --sim still works without pyserial
    serial = None

LETTERS = "ABCD"
BUTTON_OF = {"A": "BTN3", "B": "BTN2", "C": "BTN1", "D": "BTN0"}
PLAYER_COLORS = ["#e74c3c", "#3498db", "#2ecc71", "#f1c40f"]
MIN_SCORE, MAX_SCORE = -9, 99


# ============================================================== protocol
def parse_line(line):
    """Return (kind, data) for one FPGA line, or None if it is malformed."""
    line = line.strip()
    if not line:
        return None
    k, body = line[0], line[1:]
    try:
        if k == "G" and body == "":
            return ("G", None)
        if k == "M" and len(body) == 2:
            return ("M", (body[0] == "1", body[1] == "1"))
        if k == "O" and len(body) == 4:
            return ("O", [int(c) for c in body])
        if k == "B" and len(body) == 1:
            return ("B", int(body))
        if k == "R" and len(body) == 3:
            return ("R", (int(body[0]), body[1], body[2] == "1"))
        if k == "S" and len(body) == 12:
            return ("S", [int(body[i:i + 3]) for i in range(0, 12, 3)])
    except ValueError:
        pass
    return None


# ============================================================== links
class SerialLink:
    """Reads FPGA lines on a background thread into self.lines."""

    def __init__(self, port, baud=115200):
        if serial is None:
            raise RuntimeError("pyserial is not installed:  pip install pyserial")
        self.ser = serial.Serial(port, baud, timeout=0.1)
        self.name = port
        self.lines = queue.Queue()
        self._stop = False
        threading.Thread(target=self._reader, daemon=True).start()

    def _reader(self):
        buf = b""
        while not self._stop:
            try:
                buf += self.ser.read(64)
            except Exception as e:                # cable pulled
                self.lines.put("!" + str(e))
                return
            while b"\n" in buf:
                raw, buf = buf.split(b"\n", 1)
                self.lines.put(raw.decode("ascii", "replace").strip())

    def send(self, data):
        self.ser.write(data.encode("ascii"))

    def close(self):
        self._stop = True
        try:
            self.ser.close()
        except Exception:
            pass


class SimBoard:
    """Software copy of the FPGA + IC board, same protocol (for testing)."""

    def __init__(self):
        self.name = "simulator"
        self.lines = queue.Queue()
        self.sw = [0, 0, 0, 0]
        self.scores = [0] * 4
        self.ranks = [0] * 4
        self.next_rank = 1
        self.state = "IDLE"
        self.correct = 0
        self.ans_player = 0
        self.judged = False
        self._emit("G")
        self._status()

    # ---- helpers
    def _emit(self, s):
        self.lines.put(s)

    @property
    def auto(self):
        return self.sw[0] == 1

    @property
    def buzz_en(self):
        return self.sw[3] == 1 and (not self.auto or self.state in ("ARMED", "ANSWER"))

    def _emit_scores(self):
        self._emit("S" + "".join("%+03d" % s for s in self.scores))

    def _emit_ranks(self):
        self._emit("O" + "".join(str(r) for r in self.ranks))

    def _status(self):
        self._emit_scores()
        self._emit_ranks()
        self._emit("M%d%d" % (self.sw[0], self.sw[3]))

    def _round_reset(self):
        self.ranks = [0] * 4
        self.next_rank = 1
        self.judged = False
        self._emit_ranks()

    def _game_reset(self):
        self.scores = [0] * 4
        self.state = "IDLE"
        self._round_reset()
        self._emit("G")
        self._emit_scores()

    def _judge(self, p, ok, letter):
        s = self.scores[p] + (1 if ok else -1)
        self.scores[p] = max(MIN_SCORE, min(MAX_SCORE, s))
        self._emit("R%d%s%d" % (p + 1, letter, 1 if ok else 0))
        self._emit_scores()

    # ---- PC -> board
    def send(self, data):
        for ch in data.upper():
            if ch in LETTERS and self.auto:
                self._round_reset()
                self.state = "ARMED"
                self.correct = LETTERS.index(ch)
            elif ch == "X" and self.auto:
                self._round_reset()
                self.state = "IDLE"
            elif ch == "Z":
                self._game_reset()
            elif ch == "?":
                self._status()
                if self.state == "ANSWER":
                    self._emit("B%d" % (self.ans_player + 1))

    # ---- physical actions
    def buzz(self, p):
        if self.buzz_en and self.ranks[p] == 0:
            self.ranks[p] = self.next_rank
            self.next_rank += 1
            self._emit_ranks()
            if self.auto and self.state == "ARMED" and self.ranks[p] == 1:
                self.state = "ANSWER"
                self.ans_player = p
                self._emit("B%d" % (p + 1))

    def button(self, i):
        answering = self.auto and self.state == "ANSWER"
        if answering:
            letter = 3 - i                      # BTN3 = A ... BTN0 = D
            self.state = "DONE"
            self._judge(self.ans_player, letter == self.correct, LETTERS[letter])
        elif i == 0:
            if self.sw[2]:
                self._game_reset()
            else:
                self._round_reset()
        elif not self.auto and i in (2, 3) and not self.judged and 1 in self.ranks:
            self.judged = True
            self._judge(self.ranks.index(1), i == 3, "-")

    def set_switch(self, i, v):
        self.sw[i] = 1 if v else 0
        if not self.auto:
            self.state = "IDLE"
        if i in (0, 3):
            self._emit("M%d%d" % (self.sw[0], self.sw[3]))

    def close(self):
        pass


def find_arty_port():
    """The Arty's FT2232 shows up as FTDI (VID 0x0403); the UART is the 2nd channel."""
    if serial is None:
        return None
    ports = list(serial.tools.list_ports.comports())
    ftdi = [p for p in ports if p.vid == 0x0403]
    if ftdi:
        for p in ftdi:
            if (p.location or "").endswith(".1") or p.device.endswith("USB1"):
                return p.device
        return sorted(ftdi, key=lambda p: p.device)[-1].device
    return ports[0].device if ports else None


# ============================================================== questions
def load_questions(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    out = []
    for n, q in enumerate(data, 1):
        opts = q.get("options", [])
        ans = str(q.get("answer", "")).strip().upper()
        if len(opts) != 4 or ans not in LETTERS or not q.get("question"):
            raise ValueError("question %d: need 'question', 4 'options' and answer A-D" % n)
        out.append({"question": q["question"], "options": [str(o) for o in opts], "answer": ans})
    if not out:
        raise ValueError("no questions in " + path)
    return out


# ============================================================== GUI
class QuizApp:
    BG = "#14171f"
    CARD = "#222733"
    FG = "#f2f2f2"
    DIM = "#8a93a6"
    GOOD = "#27ae60"
    BAD = "#c0392b"
    HILITE = "#e67e22"

    def __init__(self, root, args, link=None):
        self.root = root
        self.args = args
        self.link = link
        self.questions = load_questions(args.questions)
        if args.shuffle:
            random.shuffle(self.questions)
        self.qi = 0
        self.phase = "waiting"       # waiting | armed | answering | reveal | paused | over
        self.auto = False
        self.start = False
        self.scores = [0] * 4
        self.ranks = [0] * 4
        self.answerer = None
        self.deadline = None
        self.next_job = None

        root.title("Quiz - Arty S7")
        root.configure(bg=self.BG)
        root.geometry(args.geometry)
        if args.fullscreen:
            root.attributes("-fullscreen", True)
        self._build()
        self._show_waiting()
        if self.link is None:
            self._connect(args.port or find_arty_port())
        else:
            self._set_conn(self.link.name)
            self.link.send("?")
        root.after(20, self._poll)
        root.after(100, self._tick)
        root.protocol("WM_DELETE_WINDOW", self._quit)

    # ---------------------------------------------------------- layout
    def _build(self):
        f_small = ("Segoe UI", 11)
        top = tk.Frame(self.root, bg=self.BG)
        top.pack(fill="x", padx=16, pady=(10, 0))
        self.conn_lbl = tk.Label(top, text="", bg=self.BG, fg=self.DIM, font=f_small)
        self.conn_lbl.pack(side="left")
        self.mode_lbl = tk.Label(top, text="", bg=self.BG, fg=self.DIM, font=f_small)
        self.mode_lbl.pack(side="right")

        bar = tk.Frame(self.root, bg=self.BG)
        bar.pack(fill="x", padx=16, pady=4)
        self.port_var = tk.StringVar()
        if not isinstance(self.link, SimBoard) and serial is not None:
            ports = [p.device for p in serial.tools.list_ports.comports()]
            self.port_box = ttk.Combobox(bar, textvariable=self.port_var, values=ports, width=16)
            self.port_box.pack(side="left")
            ttk.Button(bar, text="Connect", command=lambda: self._connect(self.port_var.get())
                       ).pack(side="left", padx=4)
        ttk.Button(bar, text="New game", command=self._new_game).pack(side="right")
        ttk.Button(bar, text="Skip question", command=self._skip).pack(side="right", padx=4)

        self.qnum_lbl = tk.Label(self.root, text="", bg=self.BG, fg=self.DIM,
                                 font=("Segoe UI", 14))
        self.qnum_lbl.pack(pady=(8, 0))
        self.q_lbl = tk.Label(self.root, text="", bg=self.BG, fg=self.FG, wraplength=1000,
                              font=("Segoe UI", 26, "bold"), justify="center")
        self.q_lbl.pack(pady=(4, 12), padx=20)

        grid = tk.Frame(self.root, bg=self.BG)
        grid.pack(fill="x", padx=30)
        self.opt_frames, self.opt_lbls = [], []
        for i, L in enumerate(LETTERS):
            fr = tk.Frame(grid, bg=self.CARD, highlightthickness=4,
                          highlightbackground=self.CARD)
            fr.grid(row=i // 2, column=i % 2, sticky="nsew", padx=8, pady=8)
            grid.columnconfigure(i % 2, weight=1)
            tk.Label(fr, text=L, bg=self.CARD, fg=self.HILITE,
                     font=("Segoe UI", 28, "bold"), width=2).pack(side="left", padx=(12, 4))
            body = tk.Frame(fr, bg=self.CARD)
            body.pack(side="left", fill="both", expand=True, pady=8)
            lbl = tk.Label(body, text="", bg=self.CARD, fg=self.FG, anchor="w",
                           justify="left", font=("Segoe UI", 18), wraplength=420)
            lbl.pack(fill="x")
            tk.Label(body, text=BUTTON_OF[L], bg=self.CARD, fg=self.DIM, anchor="w",
                     font=("Segoe UI", 10)).pack(fill="x")
            self.opt_frames.append(fr)
            self.opt_lbls.append(lbl)

        self.status_lbl = tk.Label(self.root, text="", bg=self.BG, fg=self.FG,
                                   font=("Segoe UI", 22, "bold"))
        self.status_lbl.pack(pady=(14, 0))
        self.timer_lbl = tk.Label(self.root, text="", bg=self.BG, fg=self.DIM,
                                  font=("Segoe UI", 16))
        self.timer_lbl.pack()

        sb = tk.Frame(self.root, bg=self.BG)
        sb.pack(fill="x", padx=30, pady=14)
        self.p_frames, self.p_score, self.p_rank = [], [], []
        for p in range(4):
            fr = tk.Frame(sb, bg=self.CARD, highlightthickness=4, highlightbackground=self.CARD)
            fr.grid(row=0, column=p, sticky="nsew", padx=8)
            sb.columnconfigure(p, weight=1)
            tk.Label(fr, text="Player %d" % (p + 1), bg=self.CARD, fg=PLAYER_COLORS[p],
                     font=("Segoe UI", 14, "bold")).pack(pady=(6, 0))
            sc = tk.Label(fr, text="0", bg=self.CARD, fg=self.FG, font=("Segoe UI", 34, "bold"))
            sc.pack()
            rk = tk.Label(fr, text="", bg=self.CARD, fg=self.DIM, font=("Segoe UI", 12))
            rk.pack(pady=(0, 6))
            self.p_frames.append(fr)
            self.p_score.append(sc)
            self.p_rank.append(rk)

        if isinstance(self.link, SimBoard):
            self._build_sim_panel()

    def _build_sim_panel(self):
        b = self.link
        pan = tk.LabelFrame(self.root, text=" simulator  (keys: 1-4 buzz, a/b/c/d answer) ",
                            bg=self.BG, fg=self.DIM)
        pan.pack(fill="x", padx=30, pady=(0, 10))
        self.sim_sw = []
        for i, name in enumerate(["SW0 auto", "SW1 (display)", "SW2 (game rst)", "SW3 start"]):
            v = tk.IntVar(value=b.sw[i])
            tk.Checkbutton(pan, text=name, variable=v, bg=self.BG, fg=self.FG,
                           selectcolor=self.CARD,
                           command=lambda i=i, v=v: b.set_switch(i, v.get())).pack(side="left")
            self.sim_sw.append(v)
        for p in range(4):
            ttk.Button(pan, text="buzz P%d" % (p + 1), width=7,
                       command=lambda p=p: b.buzz(p)).pack(side="left", padx=2)
        for i in (3, 2, 1, 0):
            ttk.Button(pan, text="BTN%d" % i, width=6,
                       command=lambda i=i: b.button(i)).pack(side="left", padx=2)
        for p in range(4):
            self.root.bind(str(p + 1), lambda e, p=p: b.buzz(p))
        for L in LETTERS:
            i = 3 - LETTERS.index(L)
            self.root.bind(L.lower(), lambda e, i=i: b.button(i))

    # ---------------------------------------------------------- link
    def _set_conn(self, text, ok=True):
        self.conn_lbl.config(text=("● " if ok else "○ ") + text,
                             fg=self.GOOD if ok else self.BAD)

    def _connect(self, port):
        if self.link is not None:
            self.link.close()
            self.link = None
        if not port:
            self._set_conn("no serial port found - pick one and press Connect", ok=False)
            return
        try:
            self.link = SerialLink(port, self.args.baud)
        except Exception as e:
            self._set_conn("%s: %s" % (port, e), ok=False)
            return
        self.port_var.set(port)
        self._set_conn("connected to %s" % port)
        self.link.send("?")

    def _send(self, s):
        if self.link is not None:
            try:
                self.link.send(s)
            except Exception as e:
                self._set_conn("send failed: %s" % e, ok=False)

    def _poll(self):
        if self.link is not None:
            try:
                while True:
                    line = self.link.lines.get_nowait()
                    if line.startswith("!"):
                        self._set_conn("connection lost: " + line[1:], ok=False)
                        self.link = None
                        break
                    msg = parse_line(line)
                    if msg:
                        self._on_msg(*msg)
            except queue.Empty:
                pass
        self.root.after(20, self._poll)

    # ---------------------------------------------------------- FPGA messages
    def _on_msg(self, kind, data):
        if kind == "M":
            self._on_mode(*data)
        elif kind == "S":
            self.scores = data
            self._draw_scores()
        elif kind == "O":
            self.ranks = data
            self._draw_scores()
        elif kind == "B":
            if self.phase == "armed":
                self.answerer = data - 1
                self.phase = "answering"
                self.deadline = (time.time() + self.args.answer_time
                                 if self.args.answer_time > 0 else None)
                self.status_lbl.config(
                    text="Player %d - answer on the board!" % data,
                    fg=PLAYER_COLORS[data - 1])
                self._draw_scores()
        elif kind == "R":
            p, L, ok = data
            if L == "-":                               # manual-mode judgement
                return
            if self.phase in ("answering", "armed"):
                self._reveal(chosen=L, ok=ok, player=p - 1)
        elif kind == "G":
            self._cancel_next()
            self.qi = 0
            self.answerer = None
            self.phase = "waiting"
            if self.auto and self.start:
                self._ask()
            else:
                self._show_waiting()

    def _on_mode(self, auto, start):
        was_auto = self.auto
        self.auto, self.start = auto, start
        self.mode_lbl.config(text="SW0 %s   SW3 %s" % ("AUTO" if auto else "manual",
                                                       "start" if start else "off"))
        if auto and not was_auto:
            self._pop_up()                             # SW0 flipped up: window pops up
        elif not auto and was_auto and not self.args.no_hide:
            self.root.iconify()                        # back to manual: get out of the way

        if not auto:
            self._cancel_next()
            self.phase = "waiting"
            self._show_waiting()
        elif not start:
            if self.phase in ("armed", "answering"):
                self._send("X")
            if self.phase != "over":
                self.phase = "paused"
                self._show_waiting()
        elif self.phase in ("waiting", "paused"):
            self._ask()

    def _pop_up(self):
        r = self.root
        r.deiconify()
        r.lift()
        r.attributes("-topmost", True)
        r.after(1000, lambda: r.attributes("-topmost", False))
        r.focus_force()

    # ---------------------------------------------------------- quiz flow
    def _ask(self):
        self._cancel_next()
        if self.qi >= len(self.questions):
            self._game_over()
            return
        q = self.questions[self.qi]
        self.qnum_lbl.config(text="Question %d / %d" % (self.qi + 1, len(self.questions)))
        self.q_lbl.config(text=q["question"])
        for i, fr in enumerate(self.opt_frames):
            self._color_opt(i, self.CARD)
            self.opt_lbls[i].config(text=q["options"][i])
        self.answerer = None
        self.phase = "armed"
        self.deadline = (time.time() + self.args.buzz_time) if self.args.buzz_time > 0 else None
        self.status_lbl.config(text="Buzzers open!", fg=self.HILITE)
        self._send(q["answer"])                        # arms the FPGA + resets the ICs
        self._draw_scores()

    def _reveal(self, chosen=None, ok=False, player=None, note=None):
        q = self.questions[self.qi]
        correct = LETTERS.index(q["answer"])
        self._color_opt(correct, self.GOOD)
        if chosen and chosen in LETTERS and not ok:
            self._color_opt(LETTERS.index(chosen), self.BAD)
        if note:
            self.status_lbl.config(text=note, fg=self.DIM)
        elif ok:
            self.status_lbl.config(text="Player %d: %s - correct!  +1" % (player + 1, chosen),
                                   fg=self.GOOD)
        else:
            self.status_lbl.config(text="Player %d: %s - wrong.  -1" % (player + 1, chosen),
                                   fg=self.BAD)
        self.phase = "reveal"
        self.deadline = None
        self.timer_lbl.config(text="")
        self.next_job = self.root.after(int(self.args.reveal_time * 1000), self._next)

    def _next(self):
        self.next_job = None
        self.qi += 1
        if self.auto and self.start:
            self._ask()
        elif self.qi >= len(self.questions):
            self._game_over()
        else:
            self.phase = "paused"
            self._show_waiting()

    def _skip(self):
        if self.phase in ("armed", "answering"):
            self._send("X")
            self._reveal(note="Skipped.")
        elif self.phase == "reveal":
            self._cancel_next()
            self._next()

    def _new_game(self):
        if messagebox.askyesno("New game", "Reset all scores to 0 and restart the questions?"):
            self._send("Z")                            # FPGA answers with G + S

    def _cancel_next(self):
        if self.next_job is not None:
            self.root.after_cancel(self.next_job)
            self.next_job = None

    def _game_over(self):
        self.phase = "over"
        self.deadline = None
        best = max(self.scores)
        winners = [str(p + 1) for p in range(4) if self.scores[p] == best]
        self.qnum_lbl.config(text="")
        self.q_lbl.config(text="Game over!")
        for i in range(4):
            self.opt_lbls[i].config(text="")
            self._color_opt(i, self.CARD)
        self.status_lbl.config(
            text=("Winner: Player " if len(winners) == 1 else "Tie: Players ")
            + ", ".join(winners) + "  (%d)" % best, fg=self.GOOD)
        self.timer_lbl.config(text="SW2 + BTN0 or 'New game' to play again")

    def _tick(self):
        if self.deadline is not None:
            left = self.deadline - time.time()
            if left <= 0:
                self.deadline = None
                self._send("X")
                self._reveal(note="No buzz - time's up." if self.phase == "armed"
                             else "Time's up - no answer.")
            else:
                self.timer_lbl.config(text="%d s" % (int(left) + 1))
        elif self.phase not in ("reveal", "over"):
            self.timer_lbl.config(text="")
        self.root.after(100, self._tick)

    # ---------------------------------------------------------- drawing
    def _show_waiting(self):
        self.qnum_lbl.config(text="")
        for i in range(4):
            self.opt_lbls[i].config(text="")
            self._color_opt(i, self.CARD)
        if not self.auto:
            self.q_lbl.config(text="Manual mode")
            self.status_lbl.config(text="Flip SW0 up for automatic mode", fg=self.DIM)
        else:
            self.q_lbl.config(text="Paused")
            self.status_lbl.config(text="Flip SW3 up to start", fg=self.DIM)
        self.timer_lbl.config(text="")
        self._draw_scores()

    def _color_opt(self, i, color):
        self.opt_frames[i].config(highlightbackground=color)

    def _draw_scores(self):
        for p in range(4):
            self.p_score[p].config(text="%d" % self.scores[p])
            r = self.ranks[p]
            self.p_rank[p].config(text={0: "", 1: "1st", 2: "2nd", 3: "3rd", 4: "4th"}
                                  .get(r, "rank?"))
            hl = PLAYER_COLORS[p] if (self.answerer == p and self.phase == "answering") \
                else self.CARD
            self.p_frames[p].config(highlightbackground=hl)

    def _quit(self):
        if self.link is not None:
            self.link.close()
        self.root.destroy()


def main(argv=None):
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(description="Arty S7 quiz window")
    ap.add_argument("--port", help="serial port (default: auto-detect the Arty)")
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--sim", action="store_true", help="run without a board")
    ap.add_argument("--questions", default=os.path.join(here, "questions.json"))
    ap.add_argument("--shuffle", action="store_true", help="shuffle question order")
    ap.add_argument("--buzz-time", type=float, default=30, help="s to buzz (0 = no limit)")
    ap.add_argument("--answer-time", type=float, default=15, help="s to answer (0 = no limit)")
    ap.add_argument("--reveal-time", type=float, default=4, help="s showing the answer")
    ap.add_argument("--fullscreen", action="store_true")
    ap.add_argument("--no-hide", action="store_true",
                    help="do not minimise the window in manual mode")
    ap.add_argument("--geometry", default="1100x760")
    args = ap.parse_args(argv)

    root = tk.Tk()
    try:
        app = QuizApp(root, args, link=SimBoard() if args.sim else None)
    except (OSError, ValueError) as e:
        messagebox.showerror("Quiz", str(e))
        return 1
    root.mainloop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
