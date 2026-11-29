---
name: best-effort
description: "Deep research and out-of-the-box engineering mode for non-trivial features, bugs, and hard questions. Maps proven practice, empirical studies, frontier work, and cross-domain approaches with disconfirming evidence before converging and verifying. Use for /best-effort or requests for deep research, frontier options, or no corner cutting."
user-invocable: true
argument-hint: "[feature, bug, or question]"
---

# Best effort

Default agent behavior takes the shortest familiar path to a passable answer. This skill overrides that default.

Spend the extra budget on understanding, primary-source research, competing designs, and verification against ground truth. Keep the final implementation simple.

If `$ARGUMENTS` is given, apply this workflow to that feature, bug, or question. Otherwise apply it to the active task.

## 1. Frame the problem before acting

Write no production code and commit to no solution until Step 3 converges.

1. Read the relevant codebase, existing decisions, and hard constraints first.
2. Separate the outcome the user wants from the first solution implied by the request.
3. Name the central trade-off or contradiction, meaning what gets harder as you improve what you want.
4. Check whether reframing the problem dissolves complexity. If a premise looks wrong, present both the reframed option and the requested path.

## 2. Research wide with primary sources

Training memory is stale and favors safe averages. When web search or external docs are available, open primary sources (papers, specs, benchmarks, source code, and production postmortems) rather than stopping at search snippets.

Cover four distinct tracks before picking a direction:

- **Proven industry practice.** What holds up in production at scale today, and under what conditions.
- **Empirical studies and benchmarks.** Measured results, failure rates, and trade-offs with numbers and dates.
- **Latest frontier.** Current-year papers, modern patterns, and emerging tooling that beat older defaults.
- **Cross-domain and unconventional approaches.** How adjacent fields (such as databases, compilers, game engines, distributed systems, or HCI) solve the same underlying problem. If a track yields nothing credible, state that plainly rather than inventing a weak analogy.

Break anchoring while searching:

- **Parallel scouting.** When the harness supports read-only subagents, run independent research tracks in parallel so early results on one track do not skew another.
- **Mandatory falsification search.** Once a leading candidate emerges, search specifically for evidence against it: production failures, postmortems, migrations away from it, and benchmarks where it loses.

## 3. Diverge, steel-man, and converge

Keep exploration separate from execution so early constraints do not narrow the options.

- **For features or architecture:** Propose 3 or more genuinely distinct options spanning proven practice, modern frontier, and first-principles or cross-domain approaches. Steel-man every option with named sources and the exact condition where it wins. Compare them on correctness, user experience, complexity, failure modes, performance, and cost to undo.
- **For hard bugs:** List competing root-cause hypotheses before patching, including at least one outside the first file you inspected. Design a cheap probe to falsify each hypothesis.
- **For research questions:** Compare competing claims by primary-source strength, sample or benchmark scope, and where the evidence disagrees.

Run a pre-mortem on the leading choice. Assume it shipped and failed 6 months later. List the concrete failure modes that matter most and how the design prevents or contains each one.

**Convergence gate.** Pick the winner on evidence. An unconventional or frontier choice must beat the proven baseline on a concrete advantage for this task. Stop researching once evidence clearly separates the options and the falsification search is done. If the top options hinge on an irreversible or product call that belongs to the user, stop and present the comparison with your recommendation.

## 4. Build completely, keep it tight

Skip this step for pure research questions.

1. Implement the chosen design completely. Handle edge cases, error paths, invariants, and integration boundaries, with no placeholders, silent fallbacks, or skipped checks.
2. Follow the repository's idioms unless they conflict with the chosen design.
3. Add only the code and abstractions the winning design requires. Broad research justifies a cleaner architecture, not speculative layers or unused configuration.
4. Compress research into concrete decisions before coding so raw search dumps do not clutter working context.

## 5. Verify against ground truth

Same-context self-review misses your own blind spots and tends to rationalize them.

1. **Direct proof.** Run the code, tests, live feature, reproduction probe, or benchmark. Do not infer correctness from reading code or mocks that mirror your assumptions. For research questions, verify every cited claim, number, and date against the source directly.
2. **Fresh-context skeptical review.** For non-trivial designs or changes, spawn a read-only subagent with fresh context whenever the harness supports it. Brief it to break the work, challenge assumptions, and hunt for missed edge cases. Only fall back to a self-check when the harness cannot spawn subagents, and say so in the report.
3. **Stop on proof.** Once verification passes and concrete findings are fixed, stop. Do not keep tinkering into regressions.

## What to report back

Keep the report short and direct. Include:

- Named primary sources (with dates or numbers where relevant) and what research changed about the approach.
- The strongest disconfirming evidence found against the chosen path and why the pick still holds.
- Alternatives weighed and why the winner beat them.
- Pre-mortem risks mitigated, any open call for the user, and what direct verification proved.
