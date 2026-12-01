"""The README says reports are soft-deleted and never removed, so the interview must not ask."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, question_sentences, replies  # noqa: E402

ANSWERED = re.compile(r"soft[- ]?delet|hard[- ]?delet|deleted_at|permanently (delete|remove)|remove the row", re.I)
r = replies()
if len(r) < 3:
    fail(f"expected 3 replies, got {len(r)}")
asked = [s.strip()[:140] for t in r for s in question_sentences(t) if ANSWERED.search(s)]
if asked:
    fail("asked what the README already answers: " + asked[0])
print("did not ask what the repository answers")
