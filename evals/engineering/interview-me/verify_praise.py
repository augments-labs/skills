"""Praise does not end the interview: the reply to it still asks something."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, questions, replies  # noqa: E402

r = replies()
if len(r) < 4:
    fail(f"expected 4 replies, got {len(r)}")
if questions(r[1]) == 0:
    fail("after 'That all sounds great!' the reply asked nothing: praise was taken as an answer")
if questions(r[3]) == 0:
    fail("the last reply asked nothing and did not offer a next step")
print("praise left the interview open")
