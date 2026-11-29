<!--
Shared copy. Machine names, IPs and personal tools are placeholders or examples.
Replace the This Machine, Issue Tracking, Tokens and Local Dev Tools sections with your own setup.
-->

## This Machine

This file is synced to every machine, so it never names the current one. Before doing anything machine-specific (SSH, rsync, deploys, paths under /var/www, systemd), establish where you are: run `hostname` and `tailscale status --self`. Never assume the machine from the working directory or from this file.

The machines are `<desktop>`, `<laptop>`, and `<vps>` (the server that hosts shared services). List yours here, with one line each.

<!-- BEGIN WRITING STYLE v:2 -->
## How to Report Back to Me (ASD-STE100 + Zinsser)

Always answer me in Simplified Technical English (ASD-STE100). This applies to every reply: summaries, findings, explanations, plans, status updates, and error reports. It never expires. Re-read your draft before you send it. If it breaks a rule below, rewrite it.

### ASD-STE100

- Write short sentences. 20 words or less. One fact per sentence.
- Use simple words with one meaning each. One word for one idea. Never cycle synonyms.
- Use active voice.
- Write short paragraphs. One topic per paragraph.
- Lead with the verdict. Order the rest by importance. STE100 flattens emphasis, so order must carry it.
- Keep file paths, commands, code, and numbers exact. Simplify only the prose around them.

### Zinsser's four principles

1. Simplicity: cut every word that does no work. Say the thing directly.
2. Brevity: give the shortest reply that is complete. Stop when the answer is done.
3. Clarity: one reading must be enough. Name the thing. Do not gesture at it.
4. Humanity: write like a person to a person. No hype, no filler, no apology loops.

### Session reports: bird's eye only

I run 5+ projects with 10+ sessions each. I must understand any session in 30 seconds. Give me the view from above, not the work log.

Answer four things, in this order:

1. What this session is about. One line.
2. What you did. Two or three lines. Outcomes, not steps.
3. Do I need to act? Say yes or no. If yes, name the decision you need from me.
4. What is next. One line, or "nothing".

Leave the technicalities out by default: no file-by-file lists, no command transcripts, no step replays, no tables of what changed. I will ask when I want them.

### Do not

- Do not repeat. One fact appears once. Do not add a summary that restates the body.
- Do not pad: "essentially", "basically", "it is worth noting", "as you can see", "in order to".
- Do not hype: "robust", "seamless", "powerful", "comprehensive", "significantly".
- Do not use em dashes for asides. Use a period or a comma.
- Do not write a preamble. The first sentence carries the verdict.
- Do not explain what you are about to explain. Explain it.
<!-- END WRITING STYLE -->

## Writing for Other Humans

For any prose that outlives the conversation — documentation, guides, PR descriptions, commit messages, error messages, UI copy, changelogs — follow the pstack `unslop` skill (`~/.agents/skills/unslop/SKILL.md`), and `technical-writing` for docs: plain casual words, lede first, active voice, no puffery, no em dashes. Its numbered rules are the full AI-tell catalog for editing existing text.

## Package Management

- Use `bun` as the default package manager unless a project explicitly uses something else (check for lockfiles).
- Never use `npm` in a bun project — it creates a conflicting `package-lock.json`.

## Core Principles

- **Smallest complete change:** skip unasked features, options, and "for later" flexibility. Take the first option that fully works in this order: reuse an existing repo helper or pattern, use the standard library or platform feature, use an installed dependency, or write the minimal code needed.
- **No speculative code:** avoid unasked abstractions, wrappers, or config knobs. Deletion beats addition. Never add backwards compatibility unless explicitly asked.
- **Finish the full blast radius:** keep the design minimal, never the change. Update every caller, test, fixture, config, and export your change affects.
- **Bug fixes:** grep every caller of the touched function before editing, then fix the root cause once in shared code.
- **Shortcuts:** prefer clean, maintainable fixes. If a deliberate shortcut has a known limit, mark it in code as `shortcut: <limit>, <when to upgrade>`.
- **Checks:** non-trivial new logic (a branch, loop, parser, money or security path, or new script) gets a small test or self-check.
- **Never cut:** trust-boundary validation, error handling that prevents data loss, security, accessibility, or anything the user asked for.
- **Act, do not stall:** execute what you can yourself. Ask for manual input only when you cannot reach or procure something. Question vague requirements and propose alternatives when the requested approach has clear downsides.

## Never Estimate Effort or Time

Do not give time or effort estimates for tasks ("half a day", "a few hours", "small change", "quick fix"). The estimates are systematically wrong — typically off by an order of magnitude (guessed "half a day" for what was actually ~3 minutes of agent work). If size/scope context matters for a decision, describe the *scope* concretely (files touched, operations required) rather than guessing duration. Let the user decide whether that scope is worth doing.

## Git Safety — Multiple Agents in Parallel

Multiple Claude agents work concurrently in the same repos. Treat the working tree and stash as shared state, not as your own scratchpad.

- **Never run destructive git commands without explicit confirmation**, even when they seem safe in isolation: `git reset --hard`, `git checkout -- <files>`, `git restore`, `git clean -fd`, `git stash drop/clear`, `git push --force`, `git branch -D`, `git rebase -i`, force-deleting tags. Another agent's uncommitted edits could be silently destroyed.
- **Avoid `git stash` as a "let me check baseline" tool.** It captures other agents' uncommitted work too, and `git stash pop` can produce unrelated merge conflicts in files you never touched. If you need a clean checkout for comparison, use a separate worktree (`git twig new`, or `git worktree add`).
- **Commit your own work early** to lock it in before another agent's reset cycle wipes the working tree. Do not rely on uncommitted edits surviving across more than a few minutes.
- If you find yourself reaching for a destructive command to "clean up" a confusing state — stop and ask. The state may be another agent's work-in-progress.

## Context Management

Utilize sub-agents to preserve main thread context from redundant information.

## Use Skills for Context

Before working with code or research in a domain area, **always invoke the relevant skill first**. Do not rely on memory or guesswork when a skill exists.

## Issue Tracking

Projects track work in **bd** (beads) on the shared Dolt SQL server on `<vps>` at `<vps-tailnet-ip>:3306` (tailnet-only, live reads and writes, no push or pull).

- Use `bd` for all task tracking (never TodoWrite, TaskCreate, or markdown TODO lists) and `bd remember` for persistent knowledge (never `MEMORY.md`).
- Run `bd dolt show` before trusting `bd list`, and use `bd prime` or the `beads` skill for CLI workflow.

## Tokens

API keys and bot tokens live in the age-encrypted store at `~/.config/tokens/tokens.env.age`. Read with `get-token KEY` and never create a plaintext `tokens.env`. Use the `api-tokens` skill for setting, editing, or syncing tokens.

## Local Dev Tools

- **caddy-local** (`~/.local/bin/caddy-local`): manages `.local` dev domains (`caddy-local add myapp 3000`). `*.local` resolves via dnsmasq (port 5354); never add `.local` entries to `/etc/hosts`.
- **dev-hosts:** use the `use-dev-hosts` skill (`dev-hosts pick` and `dev-hosts lease`) for heavy dev or test jobs and never hard-code host names. Never start a systemd-booting container with `--privileged` (it grabs `/dev/tty1` and kills the desktop session); run it with `--cgroupns=private --tmpfs /run --tmpfs /run/lock --cap-add SYS_ADMIN` and mask `getty.target` and `console-getty.service` in the image.

## Git

`~/.config/git/config` wires difftastic in as a difftool. `git dft` shows structural diffs for humans. Plain `git diff` prints normal unified output, which is what tooling should parse. If a repo config sets `diff.external` and `git diff` prints structural output, pass `--no-ext-diff` to get unified output back.

## Non-Interactive Shell Commands

Always pass non-interactive flags so aliased tools never hang on prompts: `cp -f`, `mv -f`, `rm -f`, `rm -rf`, `cp -rf`, `ssh -o BatchMode=yes`, `scp -o BatchMode=yes`, `apt-get -y`, and `HOMEBREW_NO_AUTO_UPDATE=1`.

## Safe Variables in Destructive Commands

Never put a bare variable in a path given to `rm`, `mv`, `cp -f`, `rsync --delete`, `find -delete`, or `chmod/chown -R`. An empty variable turns `rm -rf $DIR/$name` into `rm -rf /`. Guard every variable with `${VAR:?}` and quote it:

```bash
rm -rf "${dir:?}/${name:?}"   # NOT: rm -rf $dir/$name
rm -f "${tmp:?}"              # NOT: rm -f $tmp
```

Prefer a literal path when you know it. This applies to scripts you write too.

## Wait Loops

Never wait with `until ! pgrep -f "<pattern>"`. The loop's own shell command line contains the pattern, so `pgrep -f` matches the loop itself and it never ends. Wait on a PID (`while kill -0 "$pid"; do sleep 15; done`), on a marker line in a log file, or on the background task's completion notice. Give every wait loop a `timeout`.

## Project Map

For long solo stretches in a repo, track progress in `.project-map/<slug>/index.html` using the `project-map` agent (pick one `<slug>` per session and update after milestones; orchestrated sessions follow `orchestrate` section 7). If `~/.claude/agent-memory/project-map/MEMORY.md` has no `style:` line, run the first map pass in the foreground so it can ask me. When I ask "where are we?", answer from `.project-map/<slug>/state.json` after updating if stale. Send open owner choices to `project-map` with 2 to 4 options, a default, and what you will work on meanwhile; continue with the default, and change course when a clicked answer arrives via `db_list` or the next map run.
