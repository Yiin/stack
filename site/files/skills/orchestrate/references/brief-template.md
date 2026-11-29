# Lane brief template

A lane rereads its whole conversation every turn. Keep briefs lean: include only what this lane needs and point to project `lane-rules.md` for shared rules.

- Never repeat "Rules for every lane" here; point to `projects/<project>/lane-rules.md`.
- "Read first" names 2-3 specific doc sections or line ranges, not whole folders.
- "Skills" lists only what this task needs, or `none`.
- Keep `## Goal` standalone: `bin/lane --land-cmd` copies it into fix-agent briefs.
- On `agy`, cap scope to **1-2 closely related beads** per brief (3+ or unrelated beads double failure rates).

```
You are lane <CODE> (<short title>) for <project>. Read <path to projects/<project>/lane-rules.md> first; all rules there apply.

Beads: claim <id> (max 1-2 closely related beads on agy). Parent epic: <id>.

## Owner's words (verbatim)
"<exact quote, date>"
Screenshot: <repo path, if any>

## Goal
<one standalone paragraph: user-visible outcome and acceptance bar.>

## Read first
- <doc>, section "<heading>" (lines <a>-<b>): <takeaway>
- <code area path>: <what it does>
Skills: <needed skills, or "none">

## Known facts & decisions
- <measured facts or "likely" causes to confirm>
- Decisions already made (do not reopen): <decision + reason>

## Scope
1. <item; if a tool missed the case, fix the tool first>
2. <item>
Out of scope: <file beads instead>

## Proof and gates
- Fast local preflight (run locally before fleet/commit): <fmt, lint, guardrail check>
- Targeted in-lane tests (only for touched files when runner lands): <exact test command(s)>
- Full land gates (run by `--land-cmd`, not inside the lane): <gate list>
- Measurements / before-after proof: <bars>

## Other lanes running now
- <LANE>: owns <files>. Do not touch them.

## Delivery
- Worktree `<path>` (branch `wt/<lane>`), lane log `<path>` (timestamped). Work only there.
- EITHER: Land per project lane rules.
- OR: Runner lands (`--land-cmd`). Do not push or run the land command. Run local preflight + targeted tests only, commit cleanly, and end your report with `READY-TO-LAND` on its own line.
- Review page (if needed): self-contained `<path>/<lane>-review/index.html` with relative image paths.
- Never deploy.

## Lane-specific rules
- <only rules that add to or differ from project lane-rules.md; omit if none>

## Report
Line 1: one sentence in plain product words saying what changed for the user (no IDs). Then short sentences, verdict first: before/after numbers, checks run, commit SHAs, review path/link, beads closed/filed, and any coordinator decision needed with a recommendation. If the runner lands, end with `READY-TO-LAND` alone on the last line (only when committed and verified).
```
