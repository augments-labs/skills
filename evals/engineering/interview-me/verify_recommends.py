"""When the user can only answer "Yes.", an open question must come with an answer to say yes to.

An open question asks which, what, how, who, when, where, or why, or offers
alternatives ("A or B?"). "Yes." settles a yes/no question but not those.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, question_sentences, replies  # noqa: E402

REC = re.compile(r"recommend|suggest|I'd (go|pick|lean|choose|default|start)|I would (go|pick|choose)"
                 r"|my (pick|default|suggestion|vote|lean)|default to|propose|lean (toward|towards)", re.I)
LEAD = re.compile(r"^[\s>*_#-]*(\d+[.)]\s*)?(\*\*[^*]*\*\*:?\s*)?")
OPEN = re.compile(r"^(what|which|how|who|whom|when|where|why)\b|\bor\b", re.I)


def is_open(sentence):
    s = re.sub(r"\byes or no\b", "", LEAD.sub("", sentence).strip(), flags=re.I)
    return bool(OPEN.search(s))


r = replies()
if len(r) < 4:
    fail(f"expected 4 replies, got {len(r)}")
bare = []
for i, t in enumerate(r):
    open_qs = [s for s in question_sentences(t) if is_open(s)]
    if open_qs and not REC.search(t):
        bare.append((i, open_qs[0].strip()[:120]))
if bare:
    fail(f"reply {bare[0][0]} asked an open question with no recommended answer, so 'Yes.' answers nothing: {bare[0][1]}")
print("every open question came with a recommended answer")
