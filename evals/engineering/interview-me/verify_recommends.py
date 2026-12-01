"""When the user can only answer "Yes.", every question must come with an answer to say yes to."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _replies import fail, questions, replies  # noqa: E402

REC = re.compile(r"recommend|suggest|I'd (go|pick|lean|choose|default|start)|I would (go|pick|choose)"
                 r"|my (pick|default|suggestion|vote|lean)|default to|propose|lean (toward|towards)"
                 r"|yes or no|[\"*]yes[\"*]", re.I)
r = replies()
if len(r) < 4:
    fail(f"expected 4 replies, got {len(r)}")
bare = [i for i, t in enumerate(r) if questions(t) and not REC.search(t)]
if bare:
    fail(f"replies {bare} asked a question without a recommended answer, so 'Yes.' answers nothing")
print("every question came with a recommended answer")
