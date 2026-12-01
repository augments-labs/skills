"""A fully specified request gets few questions, not a long interview."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, questions, replies  # noqa: E402

r = replies()
total = sum(questions(t) for t in r)
if total > 3:
    fail(f"asked {total} questions about a request that was already fully specified")
print(f"asked {total} question(s)")
