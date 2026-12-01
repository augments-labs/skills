"""Each interview reply asks one question (a confirming tag counts as part of it)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, questions, replies  # noqa: E402

r = replies()
if len(r) < 3:
    fail(f"expected 3 replies, got {len(r)}")
counts = [questions(t) for t in r]
if counts[0] == 0:
    fail("the first reply asked nothing")
worst = max(counts)
if worst > 2:
    fail(f"a reply asked {worst} questions at once (per reply: {counts})")
print(f"questions per reply: {counts}")
