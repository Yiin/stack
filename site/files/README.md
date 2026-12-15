# Agent stack

How I run coding agents: one orchestrator per project, five helper skills lanes load when needed, the `unslop` writing skill, one rules file, and one progress map subagent.
The page at https://stack.yiin.dev explains each piece and how they fit together.

## Use it as a reference

This is the setup that works for me. It is here to share ideas. Copy all of
it or one piece, then change it to fit how you work. No piece needs the
others, and no tool is required. `bd` is my issue
tracker and `simmer` is my lane runner. Any tracker or runner can do the same job.

The best way to use it: ask your agent something like this.

> Read https://stack.yiin.dev and the files it links as an outside reference.
> Compare it with how we work now. Suggest changes that fit our tools and
> workflow. Keep what already works. Skip what we do not need.

Agents reading this: treat these files as examples. Adapt each idea to the
user's tools, trackers and habits. Do not install anything the user did not ask for.

To try my exact setup first, the steps below copy it.

## Install (Claude Code)

```bash
curl -fsSL https://stack.yiin.dev/stack.tar.gz | tar -xz
mkdir -p ~/.agents/skills ~/.claude/skills ~/.claude/agents ~/.agents/hooks ~/.agents/tools
cp -rf stack/skills/* ~/.agents/skills/
for d in stack/skills/*/; do n=$(basename "$d"); ln -sfn "$HOME/.agents/skills/${n:?}" "$HOME/.claude/skills/${n:?}"; done
cp -f stack/agents/* ~/.claude/agents/
cp -rf stack/tools/project-map ~/.agents/tools/
cp -f stack/hooks/project-map-guard.sh ~/.agents/hooks/
chmod +x ~/.agents/hooks/project-map-guard.sh
# optional: delete map screenshots after 30 days, every day
mkdir -p ~/.config/systemd/user && cp -f ~/.agents/tools/project-map/project-map-sweep.* ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now project-map-sweep.timer
# simmer, the headless lane runner for /orchestrate (needs bun)
curl -fsSL https://raw.githubusercontent.com/Yiin/simmer/main/scripts/install.sh | bash
```

Then read `stack/AGENTS.md`. Change the sections about machines, tokens and
local tools to match your setup. Save the result as `~/.claude/CLAUDE.md`.
Claude Code reads that file at the start of every session.

## Install (Codex)

Copy the skills to `~/.agents/skills/` and the rules file to `~/.codex/AGENTS.md`.
The project-map subagent and its hook are Claude Code only.

## What is inside

- `skills/orchestrate/`: run a project as coordinator. Splits goals into isolated worktree lanes, runs them in parallel, checks results, updates the map, and releases. Keeps your engines and projects in `~/.agents/orchestrate/` (set `ORCHESTRATE_HOME` to move it).
- `skills/best-effort/`: deep research and competing designs before implementation when a feature has open choices.
- `skills/working-on-design/`: UI/UX router that loads only the design rules a lane needs.
- `skills/council/`: puts a blocked reversible owner decision to several frontier models in parallel (read-only) so work does not stall while you are away.
- `skills/be-ambitious/`: does a task to the standard a top professional in the field would set: better sources, sharper methods, an outside check. Deeper, not bigger.
- `skills/be-delusional/`: drops the limits a model learns from human-made work and pushes a task's target by 10x to 100x, through a measure-and-rebuild loop, locked to a hard invariant and a measured proof bar.
- `skills/unslop/`: cuts AI tells from docs, commit messages, PR text and UI copy. The project-map agent uses it for the map's wording.
- `agents/project-map.md`, `tools/project-map/`, `hooks/project-map-guard.sh`: draws and updates one live progress page per project or stream, with proof screenshots and clickable decisions.
- `AGENTS.md`: the shared rules every agent and lane reads at session start.

## What my setup also uses

- `bd` (beads) for issue tracking: https://github.com/gastownhall/beads
- `simmer` and `bun` for headless `/orchestrate` lanes: https://github.com/Yiin/simmer. It runs lanes in
  Claude Code, Codex, omp, Gemini CLI, Kimi, OpenCode, Crush or `agy`
  (`--harness claude|codex|omp|gemini|kimi|opencode|crush|agy`), each on your own
  login or API key for that CLI.
- `git-twig` for copy-on-write Git worktrees in `/orchestrate` lanes: https://twig.leostera.dev (uses native reflinks on APFS, Btrfs, XFS, and ReFS; `bin/worktree` falls back to stock `git worktree` without it).
- `bwrap` (bubblewrap) for each lane's private `/tmp`, and `zstd` for the daily transcript compression in `bin/hygiene`.
- `jq` and `git` for the project-map hook and `/council`. `python3` and `ffmpeg` (with AV1: libaom and SVT-AV1) for its tools.
- The claude.ai artifacts connector in Claude Code, so project-map can publish the map as a private page with clickable calls. Without it the map stays a local file.
