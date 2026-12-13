# Routing rulebook with effort levels (Nov 2026)

The owner's reference for which model and effort run each kind of lane. It is the starting point, not a fixed law: the coordinator adjusts routing from lane results (SKILL.md section 4). `owner.md` maps these models to start commands and holds the adjustments.

Prioritize efficient usage first: never spend a heavyweight model on tasks that a smaller or cheaper model handles reliably. Effort is the main cost/quality dial. Higher effort buys more thinking tokens, longer latency, and better results on hard or ambiguous work, with strong diminishing returns. Prefer lower effort plus stronger verification (tests, acceptance criteria, owner check) over maxing effort.

## Defaults and general rules

- **Claude Opus 5.5 & Gemini 4 Carbon (`agy`):** co-equal top-tier models in capabilities and design taste (owner rule 2026-12-06). Default **medium** (or **high** for high-stakes reviews, design/taste, and releases). Use either interchangeably based on quota and harness fit (`--harness claude --model claude-opus-5-5` or `--harness agy --model gemini-4-carbon-<e>`).
- **Claude Sonnet 5.5:** default **medium** in Claude Code, **high** on the pure API. Use for `*.fix*` agents and small or routine Claude lanes instead of Opus high.
- **Gemini 4 Neon (`agy`):** default **`gemini-4-neon-high`** for standard `agy` implementation lanes, including `guardrail-impl`. Measured data across 762 `agy` rows: `neon-high` hit 90.0% pass at 9.9M avg cache-read, beating `gemini-4-neon-xhigh` (81.8% at 14.0M, +41% cost). Do not route `agy` lanes to `neon-xhigh` or `claude-opus-5-5-high` (tiny third-party quota). Escalate failed `neon-high` lanes to `gemini-4-carbon-high`, `claude-opus-5-5`, or read-only `codex` instead.
- **GPT-6.2 Sol (`codex` default):** default **medium** or **high** (`--harness codex --model gpt-6.2-sol`). Fast, reliable default for well-scoped Codex implementation lanes and secret/env/accounts-protocol lanes routed off `agy`.
- **GPT-6.2 Astra (`--harness codex --model gpt-6.2-astra`):** targeted option for **hard, clearly measurable problems** — adversarial security/correctness reviews, perf/bundle hillclimbing with a deterministic eval oracle, hard concurrency/sandbox proofs, or escalations when a smaller model stalls. Default **high** (escalate to **xhigh** only after high stalls). Do not use Astra for routine coding where Sol, Neon, or Sonnet succeed cleanly. Levels: low, medium, high, xhigh, max, ultra (no "none"). **Stay on `gpt-6.2-astra` over `gpt-6.3-astra` (bakeoff 2026-12-13):** on 4 real past bug fixes at high, both passed 4/4 hidden tests, and a blind Opus judge scored them 99 to 97 (6.3 won 2, lost 1, tied 1). 6.3 took 44% more wall time and 34% more output tokens. Retest on bugs that 6.2 fails.
- **DeepSeek V4.1 Flash-1017:** continuous 1-100 (API aliases: low ≈ 50, high ≈ 75, max = 100). Default often high. Settings of 25-50 cut tokens with little quality loss on many tasks.
- Escalate only when the lower level fails twice or the cost of failure is high. Prefer xhigh over max for long agentic coding: max often overthinks on pure coding.

## Role routing and effort

| Role | Primary model + effort | Value / alternative + effort | Escalate when |
|------|------------------------|------------------------------|---------------|
| **Orchestration** | Opus 5.5 or Gemini 4 Carbon **medium** (default) / **high**; Gemini 4 Neon | Sonnet 5.5 **medium/high**; `gpt-6.2-astra` **high** only for extreme long-horizon work | The task spans many systems, priorities are unclear, or medium failed. Use xhigh only for multi-hour autonomous runs. |
| **Research** | Sonnet 5.5 **medium** or **high** | Gemini 4 Argon (medium/high); DeepSeek **low-high** (50-75) for volume | Conflicting sources, long documents, or deep synthesis: Opus or Gemini 4 Carbon medium/high, or `gpt-6.2-astra` high. |
| **Planning** | Opus 5.5 or Gemini 4 Carbon **medium** or **high** | `gpt-6.2-sol` / `gpt-6.2-astra` **medium/high**; Sonnet **high** for scoped plans | High ambiguity, multi-constraint tradeoffs, or architecture decisions: Opus high/xhigh, Gemini 4 Carbon high, or `gpt-6.2-astra` high/xhigh. |
| **Graphics / taste** | Opus 5.5 or Gemini 4 Carbon **medium** or **high** | Gemini 4 Neon **high**; `gpt-6.2-sol` **medium/high** | Visual hierarchy, 3D, web design, or judging looks: start at high. Max is rarely needed. |
| **Implementation, complex / multi-system** | Opus 5.5 or Gemini 4 Carbon **medium**, then **high**; `gpt-6.2-sol` **high** | `agy` `gemini-4-neon-high` (including `guardrail-impl`); Sonnet 5.5 **high** | Hard perf/metric hillclimbing, deep concurrency/sandbox bugs, or after a smaller model stalls: `gpt-6.2-astra` **high** (read-only/eval oracle) or Opus/Carbon **high**. |
| **Implementation, standard / basic** | `agy` `gemini-4-neon-high`, `gpt-6.2-sol` **medium/high**, or Sonnet 5.5 **medium** | DeepSeek **low-medium** (25-50); Sonnet **low** for pure mechanical work | Clear acceptance criteria and tests exist. Do not spend Astra, Opus high, or Carbon high here. |
| **Fix agents (`*.fix*`) and small/routine lanes** | `claude-sonnet-5-5` (medium/high), `agy` `gemini-4-neon-high`, or `gpt-6.2-sol` **high** | Opus 5.5 or Gemini 4 Carbon **medium** | `bin/lane` defaults `--fix-model` to `claude-sonnet-5-5` (Claude) and `gemini-4-neon-high` (`agy`). Escalate only if round 1 fails on a deep issue. |
| **Testing and reviewing** | Opus 5.5 or Gemini 4 Carbon **medium/high**, or `gpt-6.2-astra` **high** (adversarial/security) | Sonnet 5.5 / `gpt-6.2-sol` **medium/high**; DeepSeek **high** for a cheap high-recall pass | Security-sensitive, high-stakes, or cross-family adversarial reviews: `gpt-6.2-astra` **high**, Gemini 4 Carbon **high**, or Opus high/xhigh. |

## Effort cheat-sheet

| Effort | Best for | Avoid for |
|--------|----------|-----------|
| **Low** | Mechanical edits, extraction, classification, simple renames, high-volume verified work | Anything ambiguous or multi-step |
| **Medium** | Most daily work: well-scoped features, research synthesis, standard implementation, orchestration of clear tasks | Long open-ended agent runs, hard debugging |
| **High** | Multi-file bugs, complex planning, deeper reviews, graphics and taste, harder agent tasks | Pure mechanical or high-volume work |
| **Xhigh** | Long-horizon agentic coding (>30 min), security-sensitive review, ambiguous multi-constraint planning | Everyday tasks (diminishing returns, higher cost) |
| **Max** | Last resort after xhigh failed; the deepest open-ended reasoning | Defaults and routine coding (overthinks, much higher cost) |

## Dispatch heuristics

1. Classify the lane's complexity and its cost of failure first.
2. Start at the recommended model at medium, or low for purely mechanical work.
3. When a lane reports incomplete results, repeats tool failures, or fails verification: raise effort one level, or switch model.
4. Cap max. Xhigh and max need a stated reason or an earlier failure.
5. For many mid-tier lanes, fix agents (`*.fix*`), and small/routine tasks, prefer `claude-sonnet-5-5` or `claude-opus-5-5` medium (or `agy` `gemini-4-neon-high`) over Opus high or Carbon high.
6. **Cap `agy` briefs at 1-2 closely related beads.** Bundling 2+ unrelated beads doubled the failure rate on `agy`.
7. **Route secret/env/accounts-protocol lanes off `agy`.** Files containing synthetic tokens, keys, or auth fixtures trip `agy`'s `secret-scrub` hook (exit 75). Route those lanes to `gpt-6.2-sol` (or Claude) instead of `agy`.
8. **Log exact model slugs with `bin/ledger-stats --append` and review every 10 lanes.** Record the actual model (`gpt-6.2-sol`, `gpt-6.2-astra`, `gemini-4-neon`, `claude-sonnet-5-5`), separate effort, and full `in=... out=... cr=...` cost (including subagent child usage) in the routing ledger. Run `bin/ledger-stats` at session start and every 10 finished lanes to catch dominated models, relay storms, and uncosted rows.
9. **Occasional head-to-head calibration bakeoffs.** Periodically run the same non-trivial task (e.g. a read-only review, hard bug, or isolated feature where only the winner lands) across 2–3 models (e.g. `gpt-6.2-sol` vs `gpt-6.2-astra` vs `gemini-4-neon-high`), compare quality, wall-clock time, and token/dollar cost, log every entrant with a `bakeoff:` note in `routing-ledger.tsv`, and tighten routing rules from the evidence.
