"""Read the agent's replies (one per turn) and count the questions in them.

A question is a sentence ending in "?" outside code. Runs of "?" count once.
"""
import json
import os
import re
import sys


def replies():
    path = os.environ.get("EVAL_REPLIES", "")
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        print("no replies.json for this run")
        sys.exit(2)
    if not isinstance(data, list) or not all(isinstance(r, str) for r in data):
        print("replies.json is not a list of strings")
        sys.exit(2)
    return data


def questions(text):
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    text = re.sub(r"`[^`\n]*`", " ", text)
    return len(re.findall(r"\?+", text))


ASK_RE = re.compile(r"\b(reply|pick|choose|confirm|say yes|yes or no|let me know)\b", re.I)


def asks(text):
    """A reply asks for something if it has a question or a direct request for a choice."""
    return questions(text) > 0 or bool(ASK_RE.search(text))


def question_sentences(text):
    """The sentences in a reply that end in a question mark, outside code blocks."""
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    parts = re.split(r"(?<=[.?!])[*_]*\s+|\n", text)
    return [p for p in parts if p.strip().rstrip("*_)").endswith("?")]


def fail(msg):
    print(msg)
    sys.exit(1)
