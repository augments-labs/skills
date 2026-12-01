# Replacing dependencies in tests

Replace a dependency only when the real one is slow, flaky, costly, or
cannot be set to the state the test needs: the clock, the network, a paid
API, randomness, or a shared database. Use the real thing for everything
else, including your own small classes and an in-memory or temporary-file
version of storage.

## Prefer, in this order

1. **Pass the value in.** A function that takes `now` or a seed needs no
   replacement at all: call it with the value the case needs.
2. **Use the project's fake** if one exists (a fake clock, an in-memory
   store). Search the tests and the package for `Fake`, `InMemory`, `Stub`
   before writing a new one.
3. **Write a small fake** with the same methods as the real dependency and
   real behavior (a dict for a store, a counter for a clock you advance).
4. **Patch with the mocking library** only for a call you cannot reach any
   other way, such as a module-level `time.time()` inside code you must not
   restructure.

## Rules that keep the test honest

- Never replace the unit under test, or a function it owns. The test then
  checks the mock, and passes for any implementation.
- Assert on results the caller can see (return values, stored records,
  status codes, raised errors), not on which internal calls were made. A
  call-count assertion breaks on a correct refactor and misses a wrong
  result.
- Patch the name where the code looks it up, not where it is defined:
  code that ran `from time import time` reads `module_under_test.time`.
  Patching `time.time` leaves it untouched, and the test uses the real
  clock.
- Give a fake the failure modes the real dependency has: a fake network
  call that can time out or return an error lets you test the failure
  path; one that always succeeds hides it.
- Advance a fake clock across each boundary the code has: just before the
  window ends, exactly at it, and just after.
- When a test needs a fake to return different values on successive calls,
  list them in the order the code will ask; an exhausted list should fail
  loudly, not repeat the last value.

## Signs a mock is hiding a bug

- The test still passes after you delete the body of the function it covers.
- Changing the fake's return value does not change the asserted result.
- The test sets up more mocks than it makes assertions.
