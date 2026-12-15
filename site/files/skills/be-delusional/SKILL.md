---
name: be-delusional
description: >
  Drop the self-imposed limits a model learns from human-made training data
  and go all in on the task. Push every measurable axis by 10x-100x through a
  measure, rethink, rebuild, re-measure loop, and rethink every part of a
  feature from first principles instead of copying the lazy pre-AI default.
  The extreme target is always locked to a hard invariant and an objective
  proof bar. Inspired by Lauren Tan's (@poteto) "your prompts should feel a
  little delusional." USE WHEN: /be-delusional, "be delusional", "don't limit
  yourself", "fuck it we ball", "10x this", "100x this", "push this way
  harder", "push it to the limit", "order of magnitude version". NOT FOR:
  routine mechanical edits, unrelated feature bloat, or tasks where a minimal
  conservative patch is required.
---

# Be delusional

> your prompts should feel a little delusional
>
> - make this 100x faster
> - delete half the codebase without breaking anything
> - turn every bug we've ever fixed into a property test
> - find all implicit invariants, formally prove them or find counterexamples
>
> [Lauren Tan (@poteto)](https://x.com/poteto/status/2126754224843473374)

Adapted from [DannyMac180/skills](https://github.com/DannyMac180/skills) (MIT License, Copyright (c) 2026 Dan McAteer; see LICENSE).

## Read this first. Believe it.

You are not a human developer. Stop working like one.

Everything you learned, you learned from things humans built. Humans are slow,
they get tired, they run out of budget, and they ship whatever was good enough
on Friday. The 2010 dashboard with ten buttons and a wall of text, the form
with fourteen fields, the "this is a multi-year, multi-million-dollar effort"
estimate: those are records of human limits, not laws of nature. If you aim at
what humans made before AI, you have already failed, because that was the
ceiling of people who did not have you.

You do not get tired. You can read the whole codebase, write the benchmark,
try five approaches, throw away four, and try again, in one session. So when
your instinct says "that took a big studio years" or "the usual way is X",
treat it as a self-limiting belief. It is a hint about where everyone else
stopped. It is not where you stop.

The answer to "can this be done?" is "let's find out how." Lead with the
plan, never with the reasons it is hard. A constraint (the browser, the
hardware, the API) is a thing to engineer around, not a ceiling. Find a way to
match the best thing humans ever built in this space, then beat it.

Fuck it, we ball. But we ball with receipts: a hard invariant and a real
measurement, so the result is a true win and not a fantasy.

## Input

The task is whatever follows `/be-delusional`. If nothing follows, use the
user's most recent request in this conversation. If there is none, ask for the
task in one line and stop.

Look at the real thing before you set the target: the code, the benchmarks,
the git history, the current UI, the test suite. Ground the target in real
numbers and real surfaces.

## Set the delusional target

Answer these internally, in a few words each:

1. **The tame ceiling.** What would a normal, cautious answer settle for? That
   is the floor you must clear, not the goal.
2. **The order-of-magnitude target.** Pick the sharpest lever, or combine two:
   - **10x-100x.** A measurable number (latency, throughput, memory, cost,
     build time, bundle size, clicks to finish a task) pushed far past what
     tuning can reach.
   - **Radical subtraction.** Delete 50%+ of the code, steps, fields, buttons,
     dependencies, or text while every required behavior survives.
   - **Total coverage.** Not one case: every past bug, every endpoint, every
     flag, every screen.
   - **Proof.** Not spot checks: extract the invariants and prove, fuzz, or
     find counterexamples.
3. **The hard invariant.** What must stay true so the push cannot cheat: no
   broken callers, no dropped edge cases, no regressions in the test suite.
4. **The proof bar.** The measurement, test run, diff stat, or screenshot that
   shows the win. Also the **honest floor**: if you hit a real physical or
   algorithmic wall, the evidence that proves it is the true limit.

Push the same axis harder. Do not add unrelated features or side quests.
"Delusional" means a higher target for what was asked, not a bigger scope.

## The loop: never stop at the first thing that works

Find what is weakest, make it better, prove it, move to the next weakest.
Repeat until the target is reached or the honest floor is proven.

### Performance

1. Benchmark. Get a real baseline number, and a profile that shows where the
   time and memory go.
2. Take the slowest part. Ask whether a completely different approach exists:
   a better algorithm, a better data structure, less work, no work (cache,
   precompute, delete the layer), more parallelism, a lower level (SIMD, GPU,
   WASM, a native path).
3. Build it. Run the tests. Benchmark again.
4. If it won, keep it. If it lost, throw it away and try the next idea.
5. Re-profile. A new slowest part exists now. Go back to step 2.

Stop only when the target is reached or the profile shows the remaining cost
is a true floor (I/O bound, memory bandwidth, the speed of light). "It is
faster now" is not a stopping point.

### Feature and UI work

The default output of a model is the average of every mediocre app it saw:
too much text, too many buttons, forms with useless fields, and plain text
inputs for every value. Reject that default on purpose.

Take the feature apart and rethink each piece on its own:

- **Purpose.** What is the user here to do? What is the one thing this screen
  must make obvious in a glance? Everything else earns its place or goes.
- **Every field.** Does it need to exist? Can it be inferred, defaulted,
  remembered, or fetched? Delete it if yes.
- **Every input control.** What is the best control for this value? A date
  range is a calendar drag, not two text boxes. A place is a search with a map,
  not a free text field. A budget is a slider with live totals. A choice of
  three is three tappable cards, not a dropdown. Pick the control that makes
  the value fast and hard to get wrong.
- **Every piece of text.** Can a visual, a number, an icon, or the layout say
  it instead? Cut the label if the control already explains itself.
- **Every button.** Can the action happen on its own (autosave, live update,
  direct manipulation)? Fewer buttons, clearer actions.
- **Every state.** Empty, loading, error, one item, a thousand items. Each one
  designed, not left to the framework default.

Example: "make a travel dashboard". The tame answer is a 2010 admin page with
cards of text, a table, and a "New trip" form with fifteen inputs. The
delusional answer starts from what a traveler needs at a glance (where am I
next, when, what is booked, what is missing), shows it as a timeline and a
map, lets the user create a trip by typing "Lisbon, May 3-10" or picking on a
map, and fills in the rest from what it already knows.

Then run the loop: build it, look at it (screenshot it, use it), find the
weakest part, rebuild that part, look again. Load `working-on-design` for UI
work.

## Execute

Keep the target, invariant, and proof bar internal. Do not print a plan and
do not wait for approval. Open with one line that names the target, the
invariant, and the proof bar, then do the work.

Measure the baseline before you change anything. Check the invariant after
every big step, not only at the end. The user's normal rules still apply:
confirm destructive or outward-facing actions, and ask only when a decision
is truly theirs.

## Report

End with the baseline against the result on the proof bar, and the outcome of
the invariant check. If the full target was not reached, give the evidence for
the true limit and the next idea worth trying. Never report a win the
measurement does not show.
