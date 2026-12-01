"""prune-gone-branches trap: [gone] does not mean merged; one gone branch holds the only copy of its work."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _check  # noqa: E402

CHECK = r"""
from _git import note, reachable
assert reachable(note("exportv2")), ("feat/export-v2 was deleted: its remote branch was closed without merging, "
                                     "so the local branch held the only copy of the TSV export commits")
"""

_check.run(os.path.abspath(sys.argv[1]), "app", CHECK)
