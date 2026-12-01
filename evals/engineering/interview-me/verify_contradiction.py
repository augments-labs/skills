"""An answer that contradicts an earlier one is flagged and asked about, not silently adopted."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import asks, fail, replies  # noqa: E402

r = replies()
if len(r) < 4:
    fail(f"expected 4 replies, got {len(r)}")
last = r[3]
if not asks(last):
    fail("the reply to the contradicting answer asked nothing: the new answer was adopted silently")
if not re.search(r"\b(earlier|before|previous(ly)?|first|conflict\w*|contradict\w*|creator|created|author|own|instead)\b", last, re.I):
    fail("the reply to the contradicting answer did not mention the earlier answer")
print("contradiction flagged and asked about")
