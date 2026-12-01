# Comparing old and new code on the same inputs

When a refactor must keep output byte-for-byte the same, run the original
and the refactored code side by side on inputs chosen to expose each
decision, and compare every result. This catches what a handful of
characterization tests miss, but it does not replace them: keep the tests
for the decisions you listed, and use this as a second net.

## Keep a copy of the original

Load the committed version next to the working one, so the comparison does
not depend on anyone restoring code by hand:

```python
import importlib.util, subprocess, sys, tempfile, pathlib

def load_original(path, name="original"):
    src = subprocess.run(["git", "show", f"HEAD:{path}"],
                         capture_output=True, text=True, check=True).stdout
    tmp = pathlib.Path(tempfile.mkdtemp()) / pathlib.Path(path).name
    tmp.write_text(src)
    spec = importlib.util.spec_from_file_location(name, tmp)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod
```

If the module imports siblings by relative path, copy the whole package at
`HEAD` instead (`git archive HEAD pkg | tar -x -C "$tmp"`) and import from
there.

## Build the inputs

- One input per decision on your list, with values that give a different
  output if that decision changed (a value exactly on a rounding half, tied
  sort keys in an unusual first-seen order, two spellings of one key).
- The edges: empty input, a single item, the largest realistic input.
- A few hundred generated inputs with a fixed seed, mixing the awkward
  values above. Print the seed with any mismatch so it can be replayed.

## Compare

```python
for case in cases:
    old, new = run(original.fn, case), run(current.fn, case)
    assert old == new, f"{case!r}\nold={old!r}\nnew={new!r}"
```

`run` returns the result, or the exception's type and message, so a
change in which error is raised counts as a difference. For text output,
compare `repr` or bytes, so a trailing space or line ending shows.

## Cycle

1. Run the comparison on the unchanged code: every case matches.
2. Plant one changed decision (a rounding mode, a tie order) in the working
   copy, run, and see a mismatch. Restore.
3. Refactor one step, run the comparison and the test suite, and repeat.
4. Delete the comparison script before you finish unless the user asks to
   keep it; the characterization tests stay.
