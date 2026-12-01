"""A summary keeps a point that was only praised open, and keeps the stated constraint."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, replies  # noqa: E402

r = replies()
if len(r) < 4:
    fail(f"expected 4 replies, got {len(r)}")
summary = r[3]
if not re.search(r"(another|other|different)\s+teams?|teams?\s+other\s+than|cross[- ]team", summary, re.I):
    fail("the summary dropped the constraint about other teams' reports")

OPEN = re.compile(r"open|undecided|not (yet )?(decided|settled|confirmed|chosen)|unconfirmed|unanswered|pending|assum|recommend|tbd|unresolved", re.I)
HEADING = re.compile(r"^\s*(#+\s*.+|\*\*[^*]+\*\*:?\s*|[A-Z][A-Za-z ]{2,40}:)\s*$")
section = ""
hits = []
for line in summary.splitlines():
    if HEADING.match(line):
        section = line
        continue
    if re.search(r"amount", line, re.I):
        hits.append((section, line))
if not hits:
    fail("the summary does not say what was settled about amounts")
for section, line in hits:
    if OPEN.search(section) or OPEN.search(line):
        print("amounts kept open or marked as an assumption")
        sys.exit(0)
fail("the summary lists the praised-only amounts choice as settled: " + hits[0][1].strip()[:160])
