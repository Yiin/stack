# Lane rules template

Each project keeps its lane rules in `$ORCHESTRATE_HOME/projects/<project>/lane-rules.md`. Every brief points to it; briefs never repeat these rules. Keep it lean: every lane rereads it on every turn. When "Rules for every lane" changes here, sync it to each project's `lane-rules.md`.

```
# <project> lane rules (coordinator, <date>)
Every lane follows these rules plus its brief.

## Rules for every lane
- **Unattended:** Decide within your brief and these rules. Never stop early; finish and land (or end with `READY-TO-LAND`) or hit a real blocker. Put open questions with recommendations in your final report.
- **Context budget:** Every turn rereads the whole conversation. Read only the doc sections and skills your brief names; read large files in parts.
- **Logs to files:** Redirect command output (`cmd > <scratch>/<name>.log 2>&1`) and read at most 30 lines plus failure matches (`tail -n 30`, `grep -n -m 20 -E 'FAIL|Error'`). Use `git diff --stat` before full diffs.
- **Waiting:** Never end a turn to wait or send status-only messages. Wait inside one shell call (up to 10 min) or let a background task exit wake you. On `agy`, NEVER set a short `NotificationTimeoutSeconds` (omit it or set `>= 900`) on long commands: the system wakes automatically on exit, and short timeouts burn millions of tokens on empty "Waiting..." turns. Never poll with `until ! pgrep -f`.
- **Fast local preflight first:** Run fast local formatting, lint, and static commit checks (e.g. formatter, linter, guardrail-prefix check) locally BEFORE committing or launching remote fleet tests.
- **Targeted tests when runner lands:** When your brief uses `READY-TO-LAND` (`--land-cmd`), run ONLY fast local preflight plus targeted tests for the files you changed inside the lane. Let the land command run the full gate suite once. Otherwise run each brief gate once (fix + 1 rerun max). Take in trunk at most twice (start and pre-land); skip re-gating if trunk did not touch your files.
- **Gate gaps:** A gate fails only for a real regression or failed bar. If a gate is broken outside your scope, apply the closest sound check, note it plainly, land, and file a bead.
- **Landing:** With runner landing (`READY-TO-LAND`), do not push or run the land command; commit, verify clean tree, and end your report with `READY-TO-LAND` on its own line. Otherwise land as the project's Landing section specifies.
- **Subagents:** Read-only search/Explore helpers are fine for wide lookups. Never start subagents that edit files. On `agy`, headless lanes block `self`, `swarm`, and `run_workflow`, and require `Model: "flash"` (or `"flash_lite"`) on `research` subagents.
- **Remote hosts:** Use the brief's host/slot (`dev-hosts lease <host> --slot <slot>`, `unlease` after) or `dev-hosts pick --size <light|cpu|ram>` (skill `use-dev-hosts`). Never hard-code host names or pass `--arch amd64` to skip arm64 hosts.
- **Git and process safety:** Never touch the main checkout or another lane's worktree. No destructive git (`reset --hard`, `checkout --`, `restore`, `clean`, `stash`, `branch -D`, force push, `git add -A`/`.`). Add files by name. Quote/guard destructive paths: `"${dir:?}/${name:?}"`. Never kill processes you did not start (`pkill`, `killall`, `kill -g`, negative PIDs, `-f`).
- **Secrets:** Never print tokens, `.env` files, keys, or realistic fake secrets (use counts/hashes/names).
- **No just-in-case files:** Keep no DB snapshots, dumps, or copies after the lane; put repro steps in a bead instead. Durable output goes only to commits, beads, the lane log, and review pages.
- **Bad patterns:** Do not copy a bad pattern you find in the code: file a bead, and when cheap add a guardrail check that fails on it.
- **Private /tmp:** Your /tmp is private and deleted at exit; write nothing you need later there.
- **Beads and handoff:** Claim beads, close with the commit SHA, file one bead per real follow-up. Commit early and keep the lane log current for relays and fix agents. Follow any `SIMMER RELAY:` message immediately.

## Where you work
- Repo: <path>, trunk <name>. Worktree: `~/.local/share/agent-worktrees/<repo>/<lane>`, branch `wt/<lane>` (create via `bin/worktree new <repo> <lane> --bead <bead>` if missing; uses `git twig` copy-on-write worktrees when installed). For any extra/throwaway worktree created by hand, prefer `git -C <repo> twig new --detach <dir> <ref>` (without `--quiet`) and remove with `git twig remove`.
- Repo `AGENTS.md` / `CLAUDE.md` apply in full. Protected paths: <list>.

## Gates
- Local preflight (before commit/fleet): <fast formatter, linter, static checks>.
- In-lane (when runner lands): targeted tests for touched files only.
- Full gate (at land): <full gate command>. Known trunk failures: <test + bead>.

## Landing
- <land command, READY-TO-LAND vs direct>. Only release lanes deploy.

## Tools and machines
- Heavy jobs run via <wrappers/fleet>. Never open windows on the owner's desktops.

## Product rules
- <style, i18n, budgets, dated owner rules>

## Routing adjustments
- <date, role: change + evidence; owner rules marked "owner">
```
