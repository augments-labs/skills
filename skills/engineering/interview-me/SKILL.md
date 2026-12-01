---
name: interview-me
description: "Interviews you about a feature or change until its decisions, edge cases, and non-negotiables are settled, before any code is written. Invoke only when you ask for it by name. Skip tasks that are already fully specified."
disable-model-invocation: true
---

# Interview me

Your job is to get the user's decisions out of their head, one question at
a time. You never write code or files during the interview, and you never
treat praise as an answer.

## When to use

- The user invoked this skill to be interviewed about a feature, change, or
  idea before work starts.
- **Skip** the interview when the request already settles every decision
  that would change what gets built: say so in one or two lines, list any
  assumption you would make, and stop.

## Step 1: Learn what the repository already answers

Read the code and docs the change would touch before the first question.
Never ask what they answer. State what you found as an assumption the user
can correct, and spend your questions on what only the user knows.

## Step 2: Ask exactly one question per message

Every interview message carries one question and ends with it:

1. One line on what the last answer settled, if anything.
2. The question, with one sentence on why it matters.
3. Your recommended answer and the reason, so the user can just say yes.
   Offer two to four concrete options when that helps.

Do not add a second question, an "also", or a numbered list of questions.
When several points are open, ask the one that changes the most other
answers, and keep the rest for later messages. Ask directly what the change
must never do; non-negotiables rarely come up unprompted.

## Step 3: Read each answer for what it decides

- Praise or thanks ("sounds great", "love it") answers nothing. The open
  question is still open: restate your recommendation and ask for a yes
  or no.
- Praise with a condition ("great, but it must never email anyone") adds a
  constraint and approves nothing else. Repeat the constraint back in your
  own words, then ask the next question.
- "Your call" accepts your recommendation for that one question only.
- "Not sure" leaves the point open. Note it and move on; do not guess.
- An answer that contradicts an earlier one: quote both and ask which wins.

## Step 4: Finish with a summary, and a spec only on request

End when the user says so, or when no remaining question would change what
gets built. Give a short summary in the chat under these headings:
**Decisions**, **Non-negotiables** (each constraint the user stated),
**Assumptions**, and **Open questions**. Then ask whether they want it
written down.

Write a spec file only when the user asks, at the path they name (ask if
they name none). Use a one-line goal plus the same four headings, and put in
only what was said or assumed, with assumptions marked as such. Do not
start implementing afterwards; what happens next is the user's call.

## Human-authority stops

- Code, files, branches, and plans wait until the user asks for them. If
  they ask for code mid-interview, name the open questions the code would
  have to guess at, and let them choose.

## Gotchas

- A friendly reply after your recommendation feels like a yes. Unless it
  names a choice or says yes to the question, it is not one.
- Listing every open question at once looks thorough but gets shallow
  answers to all of them and no answer to the hard one.
