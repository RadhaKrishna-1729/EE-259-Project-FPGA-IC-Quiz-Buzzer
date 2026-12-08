"""Headless test of quiz_gui.py against its SimBoard (run under xvfb-run)."""
import os
import sys
import tkinter as tk

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "python"))
import quiz_gui as qg

# protocol parser vs. the exact lines the Verilog testbench produced
assert qg.parse_line("M11") == ("M", (True, True))
assert qg.parse_line("O2130") == ("O", [2, 1, 3, 0])
assert qg.parse_line("B3") == ("B", 3)
assert qg.parse_line("R3B1") == ("R", (3, "B", True))
assert qg.parse_line("R4-1") == ("R", (4, "-", True))
assert qg.parse_line("S+00-09+01+12") == ("S", [0, -9, 1, 12])
assert qg.parse_line("G") == ("G", None)
assert qg.parse_line("junk") is None

args = qg.main.__code__  # noqa  (just to make sure main exists)
import argparse
ns = argparse.Namespace(port=None, baud=115200, sim=True,
                        questions=os.path.join(os.path.dirname(qg.__file__), "questions.json"),
                        shuffle=False, buzz_time=30, answer_time=15, reveal_time=0.3,
                        fullscreen=False, no_hide=False, geometry="1100x760")
root = tk.Tk()
board = qg.SimBoard()
sent = []
orig_send = board.send
board.send = lambda d: (sent.append(d), orig_send(d))
app = qg.QuizApp(root, ns, link=board)
Q = app.questions
errors = []


def check(cond, msg):
    print(("  ok   " if cond else "  FAIL ") + msg)
    if not cond:
        errors.append(msg)


def pump(ms=200):
    end = root.tk.call("clock", "milliseconds") + ms
    while root.tk.call("clock", "milliseconds") < end:
        root.update()


pump()
check(app.phase == "waiting" and app.q_lbl.cget("text") == "Manual mode", "starts in manual")

board.set_switch(0, 1); pump()
check(app.phase == "paused", "auto without start = paused")
board.set_switch(3, 1); pump()
check(app.phase == "armed" and sent[-1] == Q[0]["answer"], "question 1 shown, letter sent")
check(app.q_lbl.cget("text") == Q[0]["question"], "question text on screen")

board.buzz(2); board.buzz(0); pump()
check(app.phase == "answering" and app.answerer == 2, "P3 buzzed first -> answering")
right = 3 - qg.LETTERS.index(Q[0]["answer"])
board.button(right); pump(100)
check(app.scores == [0, 0, 1, 0], "correct answer +1 for P3")
pump(500)
check(app.phase == "armed" and app.qi == 1, "moved on to question 2")

board.buzz(1); pump()
wrong = 3 - ((qg.LETTERS.index(Q[1]["answer"]) + 1) % 4)
board.button(wrong); pump(600)
check(app.scores == [0, -1, 1, 0], "wrong answer -1 for P2")

for n in range(9):
    board.buzz(1); pump(50)
    w = 3 - ((qg.LETTERS.index(Q[app.qi]["answer"]) + 1) % 4)
    board.button(w); pump(450)
check(app.scores[1] == -9, "score floors at -9 (got %d)" % app.scores[1])

board.set_switch(3, 0); pump()
check(app.phase == "paused", "SW3 off pauses")
board.set_switch(3, 1); pump()
check(app.phase == "armed", "SW3 on resumes")

app.args.answer_time = 0.3
board.buzz(0); pump(700)
check(app.phase in ("reveal", "armed", "over") and sent.count("X") >= 2, "answer time-out sends X")

board.send("Z"); pump()
check(app.qi == 0 and app.scores == [0, 0, 0, 0], "new game resets deck and scores")

board.set_switch(0, 0); pump()
check(app.phase == "waiting", "back to manual")
board.button(0); board.buzz(3); board.button(3); pump()
check(app.scores == [0, 0, 0, 1], "manual mode: BTN3 = +1 for first player")

root.destroy()
print("\nALL GUI TESTS PASSED" if not errors else "\n%d FAILED" % len(errors))
sys.exit(1 if errors else 0)
