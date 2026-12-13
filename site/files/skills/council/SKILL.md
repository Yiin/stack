---
name: council
description: "Put a blocked decision to a council of frontier models (the newest Opus, Fable and GPT Astra by default). Each model investigates read-only and votes, and you act on the result instead of waiting for the owner. Use when an orchestrator or long-running agent hits a decision that belongs to the owner and the owner is away, when work would otherwise stall on 'waiting for you to decide', or when the user types /council or asks to 'ask the council', 'let the models decide', or 'get a second opinion from other models' on a decision. Not for code review (interrogate) or for building an artifact (arena)."
---

# Council

The owner supervises from a distance. When a decision belongs to them and they are away, work stalls. The council removes most of those stalls. Several frontier models from different vendors investigate the same question on their own, read-only, and vote. You act on the vote, record it, and the owner can veto it later.

The value comes from model diversity, not from personas. Every seat gets the same brief and the same instructions. Different vendors fail in different ways, so agreement across them carries signal.

## When to call it

Call the council for a decision that is the owner's, blocks work you would otherwise do, and is reversible:

- Technical choices with real trade-offs the owner has not settled.
- Scope: what to cut, what goes first, whether a feature is in or out.
- Taste calls on look and feel that the owner has not settled.

Do not call it for:

- **Decisions that are already yours.** If you are the authority (in `orchestrate`, section 8 "Yours"), decide yourself. The council is expensive.
- **Owner-only decisions.** Spending money, anything outward-facing or irreversible, changes to the owner's own rules, and anything that touches another person. A council vote does not make these safe. You may still run the council to get a recommendation for the owner, but you do not act on it.
- **Questions one command answers.** If a test, a benchmark, or reading a file settles it, do that.

## 1. Write the brief

Copy `references/brief-template.md` into a file and fill it in. The brief is everything a seat knows, so make it stand alone: a seat has no memory of your session.

- Quote the owner's earlier words verbatim, with dates. They are the strongest evidence of what the owner wants.
- Name the files, beads, links, and commands a seat should check. Seats can read the repo, so point at evidence rather than paste it.
- Give each option a letter and say what it means in practice, plus what undoing it would cost.
- Leave your own lean out of the brief. A stated lean anchors the seats, and then agreement means nothing.

## 2. Run the council

```bash
~/.agents/skills/council/bin/council path/to/brief.md
```

Run it from the project root, so seats can read the repo. It runs every seat in parallel and prints the run folder plus one line per seat: name, status, pick, confidence, owner-only flag. Each seat's full answer is in `<run>/<seat>.md`.

In Claude Code, start it with `run_in_background` and keep working on other lanes. A seat at xhigh can take a long while.

Options:

- `--seat name:engine:model:effort` replaces the default seats. Repeat it once per seat. Engines: `claude` (runs `claude -p`) and `codex` (runs `codex exec`). Example: `--seat opus:claude:claude-opus-5-5:high`. A Codex model of `latest-<family>`, such as `latest-astra`, picks the newest listed model of that family from `codex debug models`.
- `--with-answers <run>` adds the answers of an earlier run to the brief, for a rebuttal round.
- `--timeout <seconds>` caps each seat. The default is 1800.
- `--out <dir>` sets the run folder. The default is `~/.local/state/council/<time>-<brief name>/`, which only this machine can read. Under `orchestrate`, always pass `--out "${ORCHESTRATE_HOME:-$HOME/.agents/orchestrate}/projects/<project>/council/<time>-<name>"`. That folder syncs to every machine, so the owner can audit the run from anywhere.

The default seats are the newest Opus at high, the newest Fable at high, and the newest GPT Astra at xhigh, so they move up when a new model ships. Claude resolves its `opus` and `fable` aliases, and the script resolves `latest-astra`. Each run writes the models it used to `<run>/seats.txt`. The defaults live at the top of `bin/council`.

Seats run read-only: Claude seats get only read tools, and the Codex seat runs in the `read-only` sandbox. The script compares `git status` before and after and warns if a seat changed the tree.

## 3. Read the votes and decide

Read every seat's full answer, not only the summary lines. Seats may propose options the brief did not list. Count two picks as one vote when they agree on the point the question hinges on and differ only in detail, and say so in the record. Then apply these rules in order:

1. **A seat flags OWNER-ONLY with a concrete reason.** Check the reason. If it holds, the decision goes back to the owner, and you continue with other work.
2. **All seats agree.** Act on the pick.
3. **A majority agrees and the dissent is low or medium confidence.** Act on the majority pick.
4. **A majority agrees and a seat dissents with high confidence on a concrete risk.** Check the risk yourself, with a command or a file read. If the risk does not hold, act on the majority pick. If it holds, or you cannot check it, take the most reversible option.
5. **No majority.** If the decision is cheap to undo, take the most reversible option and mark it contested. If it is costly to undo, run one rebuttal round with `--with-answers <run>`, then apply these rules again. After that round, take the most reversible option.

A seat that failed or timed out does not vote. With fewer than two answers, the council has no result: continue with your own default, as you would have without the council.

## 4. Record and report

Record the decision where the project tracks decisions. With bd, add a comment to the relevant bead:

```
Council decision 2026-10-20: <question> → <pick>. Votes: opus A (high), fable A (medium), astra B (high). Dissent: <one line>. Undo: <what reverting costs>. Run: <hostname>:<run folder>.
```

Then tell the owner, so they can veto. The decision is already acted on, so it is not a blocking ask:

- In an `orchestrate` report, put it under "When you have time": `**<Question>?** The council chose <pick> (<n> of <m> agree). Undo: <cost>. Say "veto" to switch to <runner-up>.` Leave model names out of the report, per the report rules.
- On the project map, send it as "Decided by council, veto?" with the same line.

If the owner answers later, their answer wins. Change course, record their words verbatim, and say which council decision it overrides.

## Cost

Each run spends three frontier-model sessions at high or xhigh effort. Use it for decisions that block real work, not for questions you can settle yourself. One brief per decision. Do not batch unrelated decisions into one brief, because the votes then mix.
