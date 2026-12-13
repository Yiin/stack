#!/usr/bin/env bash
# Tests for bin/lane: usage line, flag pass-through, the harness check, the land handoff (--land-cmd) for
# every land exit code, the private /tmp (jail, fallback, keep on failure), the disk and leak report, and remote mode.
# Uses a fake simmer, fake land commands, a fake ssh that runs "remote" commands here, and temporary repos only.
# The lanes run with HOME=<test folder>/home, so scratch folders and the leak scan stay inside the test folder.
#   bash ~/.agents/skills/orchestrate/tests/lane.test.sh
# LANE_BIN=<file> tests another copy of bin/lane (a new version before it replaces the old one).
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
lane_bin="${LANE_BIN:-$here/../bin/lane}"
lane() { bash "$lane_bin" "$@"; }
# Not under /tmp: the lanes under test see a private /tmp, and the fake tools must stay visible to them.
work="$(mktemp -d -p "${XDG_RUNTIME_DIR:-/dev/shm}" lane-test.XXXXXX)"
tmp_marker="lane-test-marker-$$"
cleanup() { rm -rf "${work:?}" "/tmp/${tmp_marker:?}" "/tmp/${tmp_marker:?}.d"; }
trap cleanup EXIT

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=/dev/null
git init --quiet --bare -b main "$work/origin.git"
git clone --quiet "$work/origin.git" "$work/wt" 2>/dev/null
echo base > "$work/wt/base.txt"; git -C "$work/wt" add base.txt; git -C "$work/wt" commit --quiet -m base
git -C "$work/wt" push --quiet origin main 2>/dev/null; git -C "$work/wt" remote set-head origin main
git -C "$work/wt" checkout --quiet -b wt/L
echo feature > "$work/wt/feature.txt"; git -C "$work/wt" add feature.txt; git -C "$work/wt" commit --quiet -m feature

failures=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; failures=$((failures + 1)); fi
}
has() { grep -qF -- "$2" "$1" && echo yes || echo no; } # file text

# No systemd user session: the lane runs in this shell.
mkdir -p "$work/bin"
printf '#!/usr/bin/env bash\nexit 1\n' > "$work/bin/systemctl"
# Fake simmer: records its arguments, writes the report (FAKE_REPORT, or FAKE_FIX_REPORT for a fix agent's brief)
# and a usage file, and exits with FAKE_RC (FAKE_FIX_RC for a fix agent).
cat > "$work/bin/simmer" <<'SIM'
#!/usr/bin/env bash
[ -n "${FAKE_NO_SIMMER:-}" ] && exit 127
if [ "$2" = --help ]; then
  # An old simmer has neither --usage-out nor agy.
  if [ -n "${FAKE_OLD_SIMMER:-}" ]; then echo '  --harness <name>            claude, codex, or crush'
  else echo '  --harness <name>            claude, codex, crush, or agy'; echo '  --usage-out <file>'; fi
  exit 0
fi
shift; brief="$1"; shift
args="$*"
while [ $# -gt 0 ]; do
  case "$1" in --out) out="$2"; shift ;; --usage-out) usage="$2"; shift ;; esac; shift
done
name="$(basename "$out" .last.md)"
printf '%s\n' "$args" > "$FAKE_DIR/$name.args"
printf '%s\n' "${TMPDIR:-}" > "$FAKE_DIR/$name.tmpdir"
if [ -n "${FAKE_TMP:-}" ]; then
  echo x > "/tmp/$FAKE_TMP"; mktemp > /dev/null; head -c 300000 /dev/zero > "$(mktemp)"
fi
if [ -n "${FAKE_LEAK:-}" ]; then
  mkdir -p "$HOME/.cache/leaky" "$HOME/.local/share/owned"; head -c 200000 /dev/zero > "$HOME/.cache/leaky/blob"
  echo 'owner: test' > "$HOME/.local/share/owned/.retention"
fi
cp -f "$brief" "$FAKE_DIR/$name.brief-seen"
rc="${FAKE_RC:-0}"
case "$brief" in
  *.fix*) printf '%b' "${FAKE_FIX_REPORT:-fixed it\nREADY-TO-LAND}" > "$out"; rc="${FAKE_FIX_RC:-0}" ;;
  *) printf '%b' "${FAKE_REPORT:-done}" > "$out" ;;
esac
[ -n "${usage:-}" ] && printf '{\n  "outputTokens": 1000,\n  "cacheReadTokens": 2000000,\n  "turns": 5,\n  "peakContext": 90000,\n  "relays": 0\n}\n' > "$usage"
echo "simmer lane: usage: input 1, output 1000, cache read 2000000, cache write 0" >&2
exit "$rc"
SIM
# Fake bd: three ready beads, or a failure with FAKE_NO_BD.
cat > "$work/bin/bd" <<'BD'
#!/usr/bin/env bash
[ -n "${FAKE_NO_BD:-}" ] && exit 1
echo '[{"id":"a"},{"id":"b"},{"id":"c"}]'
BD
chmod +x "$work/bin/simmer" "$work/bin/systemctl" "$work/bin/bd"
# Fake land command: exit codes come from LAND_CODES, one per attempt.
cat > "$work/land.sh" <<'LAND'
#!/usr/bin/env bash
n=$(( $(cat "$FAKE_DIR/land.count" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FAKE_DIR/land.count"
read -r -a codes <<< "$LAND_CODES"; code="${codes[$((n - 1))]:-0}"
words=(landed gate-failed conflict infra nothing)
summary="$FAKE_DIR/summary-$n.md"
printf 'result: %s\nexit: %s\ngate: unit\n\nunit test foo failed: expected 1, got 2\n' "${words[$code]}" "$code" > "$summary"
echo "landing from $(basename "$PWD")"
echo "warning on stderr" >&2
printf '%s\n' "${TMPDIR:-}" > "$FAKE_DIR/land.tmpdir"
echo "LAND-RESULT ${words[$code]} $summary"
exit "$code"
LAND
cat > "$work/brief.md" <<'BRIEF'
You are lane L for a test project.

## Goal
Make the feature work for the owner.
The bar is high.

## Scope
1. Everything.
BRIEF

# run_lane <name> [env assignments...] -- [lane options...]: runs bin/lane; stdout in $work/<name>.stdout. Prints the exit code.
# The lane runs on $harness (default claude).
harness=claude
run_lane() {
  local name="$1"; shift; local envs=()
  while [ "$1" != -- ]; do envs+=("$1"); shift; done; shift
  rm -rf "${work:?}/fake" "${work:?}/out"; mkdir -p "$work/fake" "$work/out"
  echo "- 10:00 started" > "$work/out/$name.log.md"
  env PATH="$work/bin:$PATH" HOME="$work/home" FAKE_DIR="$work/fake" "${envs[@]}" \
    bash "$lane_bin" "$name" "$work/brief.md" --worktree "$work/wt" --out-dir "$work/out" --harness "$harness" --keep-worktree "$@" \
    > "$work/$name.stdout" 2> "$work/$name.stderr"
  echo $?
}
report() { echo "$work/out/$1.last.md"; }
scratch="$work/home/.local/state/orchestrate/scratch"
mkdir -p "$work/home/.cache" "$work/home/.local/share"
tokens() { grep "^LANE $1 usage" "$work/$1.stdout" | sed 's/ disk=.*//'; } # the usage line without disk= and leaks=
exists() { [ -e "$1" ] && echo yes || echo no; }
attempts() { cat "$work/fake/land.count" 2>/dev/null || echo 0; }

# Without --land-cmd: today's behaviour, plus usage.
check "no land: exit 0" 0 "$(run_lane L -- --context-ceiling 70000 --max-relays 2)"
check "no land: ceiling and relays go to simmer" yes "$(has "$work/fake/L.args" '--context-ceiling 70000 --max-relays 2')"
check "no land: simmer writes usage next to the report" yes "$(has "$work/fake/L.args" "--usage-out $work/out/L.usage.json")"
check "no land: usage line for the ledger" "LANE L usage out=1k cr=2.0M turns=5 peak=90k relays=0" "$(tokens L)"
check "no land: report printed" yes "$(has "$work/L.stdout" done)"
check "no land: no land section" no "$(has "$(report L)" '## Land')"
check "refill: last line, with the ready count" "REFILL: a lane slot is free. 3 ready beads" "$(tail -n 1 "$work/L.stdout" | grep -o '^REFILL: a lane slot is free. 3 ready beads')"
check "refill: printed after a failed lane too" 7 "$(run_lane L FAKE_RC=7 --)"
check "refill: failed lane still ends with it" yes "$(tail -n 1 "$work/L.stdout" | grep -q '^REFILL: ' && echo yes || echo no)"
check "refill: no bd still prints it" 0 "$(run_lane L FAKE_NO_BD=1 --)"
check "refill: no bd says so" yes "$(has "$work/L.stdout" 'bd ready gave no count')"
check "old simmer: exit 0" 0 "$(run_lane L FAKE_OLD_SIMMER=1 --)"
check "old simmer: no --usage-out" no "$(has "$work/fake/L.args" '--usage-out')"
check "old simmer: usage line has disk only" yes "$(grep -qE '^LANE L usage disk=[0-9.]+K? leaks=0/0$' "$work/L.stdout" && echo yes || echo no)"
check "agent failure: its exit code" 7 "$(run_lane L FAKE_RC=7 -- --land-cmd "bash $work/land.sh")"
check "agent failure: land not run" 0 "$(attempts)"

# Exit 0: landed.
check "land 0: exit 0" 0 "$(run_lane L 'FAKE_REPORT=work done\nREADY-TO-LAND\n' LAND_CODES=0 -- --land-cmd "bash $work/land.sh")"
check "land 0: one attempt" 1 "$(attempts)"
check "land 0: result in the report" yes "$(has "$(report L)" 'Result: landed (exit 0) after 1 attempt(s) and 0 fix round(s).')"
check "land 0: agent report kept above" yes "$(sed -n 1p "$(report L)" | grep -qx 'work done' && echo yes || echo no)"
check "land 0: land stdout in the report" yes "$(has "$(report L)" 'landing from wt')"
check "land 0: land stderr kept apart" yes "$(has "$work/out/L.land-1.err" 'warning on stderr')"
check "land 0: stderr not in the report" no "$(has "$(report L)" 'warning on stderr')"
check "land 0: ran in the worktree" yes "$(has "$work/out/L.land-1.out" 'landing from wt')"

# A report with READY-TO-LAND in markdown marks still counts; one without it never lands.
check "ready marker in backticks: lands" 0 "$(run_lane L 'FAKE_REPORT=ok\n`READY-TO-LAND`\n' LAND_CODES=0 -- --land-cmd "bash $work/land.sh")"
check "no READY-TO-LAND: exit 6" 6 "$(run_lane L 'FAKE_REPORT=blocked on X\nnot READY-TO-LAND yet\n' LAND_CODES=0 -- --land-cmd "bash $work/land.sh")"
check "no READY-TO-LAND: land not run" 0 "$(attempts)"
check "no READY-TO-LAND: said in the report" yes "$(has "$(report L)" 'Not run: the report has no READY-TO-LAND line')"

# Exit 4: nothing to land counts as done.
check "land 4: exit 0" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' LAND_CODES=4 -- --land-cmd "bash $work/land.sh")"
check "land 4: result nothing" yes "$(has "$(report L)" 'Result: nothing (exit 4)')"

# Exit 1 then 0: one fix agent with a short brief.
check "land 1,0: exit 0" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' -- --land-cmd "bash $work/land.sh")"
check "land 1,0: two attempts" 2 "$(attempts)"
fb="$work/fake/L.fix1.brief-seen"
check "fix brief: round" yes "$(has "$fb" 'You are fix agent 1 of at most 2 for lane L.')"
check "fix brief: failure named" yes "$(has "$fb" 'failed: gate-failed (exit 1')"
check "fix brief: goal paragraph" yes "$(has "$fb" 'Make the feature work for the owner.')"
check "fix brief: goal stops at the next section" no "$(has "$fb" 'Everything.')"
check "fix brief: lane log path" yes "$(has "$fb" "$work/out/L.log.md")"
check "fix brief: summary path" yes "$(has "$fb" "$work/fake/summary-1.md")"
check "fix brief: land output" yes "$(has "$fb" 'LAND-RESULT gate-failed')"
check "fix brief: diff stat against the trunk" yes "$(has "$fb" 'feature.txt | 1 +')"
check "fix brief: READY-TO-LAND rule" yes "$(grep -qx 'READY-TO-LAND' "$fb" && echo yes || echo no)"
check "fix brief: short" yes "$([ "$(wc -l < "$fb")" -le 60 ] && echo yes || echo no)"
check "fix agent: same engine flags" yes "$(has "$work/fake/L.fix1.args" '--harness claude')"
check "land 1,0: fix report in the lane report" yes "$(has "$(report L)" '### Fix agent 1 report')"
check "land 1,0: result" yes "$(has "$(report L)" 'Result: landed (exit 0) after 2 attempt(s) and 1 fix round(s).')"
check "land 1,0: usage sums the fix agent" "LANE L usage out=2k cr=4.0M turns=10 peak=90k relays=0 fixes=1" "$(tokens L)"
check "jail: fix agent sees the private /tmp" /tmp "$(cat "$work/fake/L.fix1.tmpdir")"
check "jail: land command sees the private /tmp" /tmp "$(cat "$work/fake/land.tmpdir")"

# Exit 2 three times: two fix rounds, then the conflict is reported.
check "land 2,2,2: exit 2" 2 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=2 2 2' -- --land-cmd "bash $work/land.sh")"
check "land 2,2,2: three attempts" 3 "$(attempts)"
check "land 2,2,2: no third fix agent" no "$([ -e "$work/fake/L.fix3.args" ] && echo yes || echo no)"
check "land 2,2,2: said in the report" yes "$(has "$(report L)" 'No fix rounds left (2 used).')"

# A fix agent that cannot fix it stops the loop.
check "fix without READY-TO-LAND: exit 6" 6 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'FAKE_FIX_REPORT=main is broken, not this branch' 'LAND_CODES=1 0' -- --land-cmd "bash $work/land.sh")"
check "fix without READY-TO-LAND: one attempt" 1 "$(attempts)"
check "fix agent failure: its exit code" 9 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' FAKE_FIX_RC=9 -- --land-cmd "bash $work/land.sh")"

# Exit 3: one retry after the pause.
check "land 3,0: exit 0" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=3 0' -- --land-cmd "bash $work/land.sh" --land-retry-pause 0)"
check "land 3,0: two attempts, no fix agent" "2 no" "$(attempts) $([ -e "$work/fake/L.fix1.args" ] && echo yes || echo no)"
check "land 3,3: exit 3" 3 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=3 3 0' -- --land-cmd "bash $work/land.sh" --land-retry-pause 0)"
check "land 3,3: two attempts" 2 "$(attempts)"
check "land 3,3: said in the report" yes "$(has "$(report L)" 'Infrastructure failed twice')"

# A land command with shell variables and quotes reaches bash unchanged.
check "land command keeps \$VARS" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' LAND_CODES=0 -- --land-cmd 'f="$FAKE_DIR/marker"; echo "${HOME:+home}" > "$f"; bash '"$work"'/land.sh')"
check "land command keeps \$VARS: output" home "$(cat "$work/fake/marker" 2>/dev/null)"

# --harness agy: simmer must list it; the lane and its fix agents run on agy with the lane's model.
harness=agy
check "agy: exit 0" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' -- --model gemini-4-neon-high --context-ceiling 90000 --land-cmd "bash $work/land.sh")"
check "agy: harness and model go to simmer" yes "$(has "$work/fake/L.args" '--harness agy --model gemini-4-neon-high --context-ceiling 90000')"
check "agy: fix agent on the same harness and model" yes "$(has "$work/fake/L.fix1.args" '--harness agy --model gemini-4-neon-high')"
check "agy: usage line" "LANE L usage out=2k cr=4.0M turns=10 peak=90k relays=0 fixes=1" "$(tokens L)"
check "agy on an old simmer: exit 2" 2 "$(run_lane L FAKE_OLD_SIMMER=1 --)"
check "agy on an old simmer: no agent started" no "$([ -e "$work/fake/L.args" ] && echo yes || echo no)"
check "agy on an old simmer: said why" yes "$(has "$work/L.stderr" 'simmer does not know harness agy')"
harness=claude
check "broken simmer: exit 2" 2 "$(run_lane L FAKE_NO_SIMMER=1 --)"
check "broken simmer: said why" yes "$(has "$work/L.stderr" 'no simmer')"

check "bad retry pause refused" 2 "$(run_lane L -- --land-cmd true --land-retry-pause soon)"

# Default --context-ceiling 160000 and --max-relays 8 for both claude and agy; 0 disables.
harness=claude
check "claude default ceiling and relays" 0 "$(run_lane L --)"
check "claude gets default --context-ceiling 160000" yes "$(has "$work/fake/L.args" '--context-ceiling 160000 --max-relays 8')"
check "claude ceiling 0 disables relays" 0 "$(run_lane L -- --context-ceiling 0)"
check "claude ceiling 0 omits --context-ceiling" no "$(has "$work/fake/L.args" '--context-ceiling')"
check "claude ceiling 0 omits --max-relays" no "$(has "$work/fake/L.args" '--max-relays')"

harness=agy
check "agy default ceiling and relays" 0 "$(run_lane L -- --model gemini-4-neon-high)"
check "agy gets default --context-ceiling 280000" yes "$(has "$work/fake/L.args" '--context-ceiling 280000 --max-relays 2')"
check "agy ceiling 0 disables relays" 0 "$(run_lane L -- --model gemini-4-neon-high --context-ceiling 0)"
check "agy ceiling 0 omits --context-ceiling" no "$(has "$work/fake/L.args" '--context-ceiling')"

# Other harnesses do not get default relays.
harness=codex
check "codex no default ceiling" 0 "$(run_lane L -- --effort high)"
check "codex omits --context-ceiling" no "$(has "$work/fake/L.args" '--context-ceiling')"

# --fix-model defaults to a lighter model for claude and agy, and can be overridden.
harness=claude
check "claude opus main -> sonnet fix default" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' -- --model claude-opus-5-5 --effort high --land-cmd "bash $work/land.sh")"
check "claude main uses opus" yes "$(has "$work/fake/L.args" '--model claude-opus-5-5 --effort high')"
check "claude fix defaults to sonnet-5-5" yes "$(has "$work/fake/L.fix1.args" '--model claude-sonnet-5-5')"
check "claude explicit --fix-model overrides default" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' -- --model claude-opus-5-5 --fix-model claude-haiku-4-5 --land-cmd "bash $work/land.sh")"
check "claude fix uses explicit --fix-model" yes "$(has "$work/fake/L.fix1.args" '--model claude-haiku-4-5')"

harness=agy
check "agy carbon main -> neon fix default" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' -- --model gemini-4-carbon-high --land-cmd "bash $work/land.sh")"
check "agy main uses carbon" yes "$(has "$work/fake/L.args" '--model gemini-4-carbon-high')"
check "agy fix defaults to neon-high" yes "$(has "$work/fake/L.fix1.args" '--model gemini-4-neon-high')"
check "agy explicit --fix-model overrides default" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'LAND_CODES=1 0' -- --model gemini-4-carbon-high --fix-model gemini-4-neon-medium --land-cmd "bash $work/land.sh")"
check "agy fix uses explicit --fix-model" yes "$(has "$work/fake/L.fix1.args" '--model gemini-4-neon-medium')"

# Fast local pre-land check: dirty worktree fails fast before invoking --land-cmd.
harness=claude
echo "untracked" > "$work/wt/dirty.txt"
check "dirty pre-land fails fast" 1 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'FAKE_FIX_REPORT=still dirty\nREADY-TO-LAND' LAND_CODES=0 -- --land-cmd "bash $work/land.sh")"
check "dirty pre-land never ran land.sh" 0 "$(attempts)"
check "dirty pre-land summary names clean-tree" yes "$(has "$work/fake/L.fix1.brief-seen" 'working tree is dirty')"
check "dirty with --skip-pre-land runs land.sh" 0 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' LAND_CODES=0 -- --skip-pre-land --land-cmd "bash $work/land.sh")"
check "dirty with --skip-pre-land ran land.sh" 1 "$(attempts)"
rm -f "$work/wt/dirty.txt"

# Fast local pre-land check: scripts/guardrail-range.ts exit 1 fails fast before invoking --land-cmd.
mkdir -p "$work/wt/scripts"
cat > "$work/wt/scripts/guardrail-range.ts" <<'GS'
console.error("guardrail-range: REFUSED: 1 commit(s) touch a guardrail path without \"guardrail:\"");
process.exit(1);
GS
git -C "$work/wt" add scripts/guardrail-range.ts
git -C "$work/wt" commit --quiet -m "touch guardrail without prefix"
cat > "$work/bin/bun" <<'BUN'
#!/usr/bin/env bash
if [ "$1" = "scripts/guardrail-range.ts" ]; then
  echo 'guardrail-range: REFUSED: 1 commit(s) touch a guardrail path without "guardrail:"' >&2
  exit 1
fi
exit 0
BUN
chmod +x "$work/bin/bun"
check "guardrail pre-land fails fast" 1 "$(run_lane L 'FAKE_REPORT=x\nREADY-TO-LAND' 'FAKE_FIX_REPORT=no fix\nREADY-TO-LAND' LAND_CODES=0 -- --land-cmd "bash $work/land.sh")"
check "guardrail pre-land never ran land.sh" 0 "$(attempts)"
check "guardrail pre-land summary names missing prefix" yes "$(has "$work/fake/L.fix1.brief-seen" 'missing guardrail: prefix')"
rm -f "$work/bin/bun"
git -C "$work/wt" reset --quiet --hard HEAD~1

# Private /tmp: the lane writes to /tmp, the host /tmp does not change, and exit 0 deletes the scratch folder.
harness=claude
check "jail: exit 0" 0 "$(run_lane L "FAKE_TMP=$tmp_marker" --)"
check "jail: the agent's TMPDIR is /tmp" /tmp "$(cat "$work/fake/L.tmpdir")"
check "jail: nothing in the host /tmp" no "$(exists "/tmp/$tmp_marker")"
check "jail: scratch deleted after exit 0" no "$(exists "$scratch/L")"
check "jail: scratch root has a .retention" yes "$(has "$scratch/.retention" 'keep: days 3')"
check "jail: .retention names its owner" yes "$(has "$scratch/.retention" 'owner: orchestrate')"
check "disk: usage line" yes "$(grep -qE '^LANE L usage out=1k .* relays=0 disk=[0-9.]+K leaks=0/0$' "$work/L.stdout" && echo yes || echo no)"
check "disk: usage.json" yes "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("yes" if d["diskBytes"] > 250000 and d["leaks"] == "0/0" and d["outputTokens"] == 1000 else d)' "$work/out/L.usage.json")"
check "disk: usage.json keeps one key per line" yes "$(grep -qE '^  "peakContext": 90000,$' "$work/out/L.usage.json" && echo yes || echo no)"
check "disk: section at the end of the report" yes "$(has "$(report L)" '## Disk (bin/lane)')"
check "disk: report says deleted" yes "$(has "$(report L)" 'deleted (the lane exited 0)')"
check "disk: report names the jail" yes "$(has "$(report L)" 'Tmp jail: bwrap, private /tmp.')"

# A failed lane keeps its scratch folder for a look.
check "keep: exit 7" 7 "$(run_lane L "FAKE_TMP=$tmp_marker" FAKE_RC=7 --)"
check "keep: scratch kept" yes "$(exists "$scratch/L/$tmp_marker")"
check "keep: host /tmp still clean" no "$(exists "/tmp/$tmp_marker")"
check "keep: said on stderr" yes "$(has "$work/L.stderr" "LANE L: kept scratch $scratch/L (exit 7)")"
check "keep: report says kept" yes "$(has "$(report L)" 'kept for a look (exit 7)')"
check "keep: a rerun that exits 0 deletes it" 0 "$(run_lane L --)"
check "keep: gone after the rerun" no "$(exists "$scratch/L")"

# Brief, out-dir and lane log under the real /tmp stay visible inside the jail.
mkdir -p "/tmp/$tmp_marker.d"; cp -f "$work/brief.md" "/tmp/$tmp_marker.d/brief.md"
rm -rf "${work:?}/fake"; mkdir -p "$work/fake"
env PATH="$work/bin:$PATH" HOME="$work/home" FAKE_DIR="$work/fake" bash "$lane_bin" T "/tmp/$tmp_marker.d/brief.md" \
  --worktree "$work/wt" --out-dir "/tmp/$tmp_marker.d/out" --harness claude --keep-worktree > "$work/T.stdout" 2>&1
check "tmp paths: exit 0" "0" "$?"
check "tmp paths: the agent read the brief" yes "$(has "$work/fake/T.brief-seen" 'Make the feature work')"
check "tmp paths: the report is in the /tmp out-dir" yes "$(has "/tmp/$tmp_marker.d/out/T.last.md" '## Disk (bin/lane)')"

# Leaks: a new folder without .retention under a managed root is named; one with .retention is not.
check "leak: exit 0" 0 "$(run_lane L FAKE_LEAK=1 --)"
check "leak: usage line" yes "$(grep -qE '^LANE L usage .* leaks=1/[0-9]+K$' "$work/L.stdout" && echo yes || echo no)"
check "leak: report names it" yes "$(has "$(report L)" '- ~/.cache/leaky (')"
check "leak: owned folder not named" no "$(has "$(report L)" 'owned')"
check "leak: usage.json lists it" yes "$(has "$work/out/L.usage.json" '"~/.cache/leaky"')"
check "leak: an old folder is not new" 0 "$(run_lane L --)"
check "leak: old folder not counted again" yes "$(grep -qE '^LANE L usage .* leaks=0/0$' "$work/L.stdout" && echo yes || echo no)"
rm -rf "${work:?}/home/.cache/leaky" "${work:?}/home/.local/share/owned"

# Fallback: bwrap that fails or hangs gives TMPDIR only, with one line that says why.
printf '#!/usr/bin/env bash\necho "bwrap: setting up uid map: Permission denied" >&2\nexit 1\n' > "$work/bin/bwrap"; chmod +x "$work/bin/bwrap"
check "fallback: exit 0" 0 "$(run_lane L --)"
check "fallback: one line says why" yes "$(has "$work/L.stderr" 'LANE L: no tmp jail: bwrap failed: bwrap: setting up uid map: Permission denied')"
check "fallback: TMPDIR is the scratch folder" "$scratch/L" "$(cat "$work/fake/L.tmpdir")"
check "fallback: scratch deleted after exit 0" no "$(exists "$scratch/L")"
check "fallback: report says so" yes "$(has "$(report L)" 'Tmp jail: none (bwrap failed')"
printf '#!/usr/bin/env bash\nsleep 5\n' > "$work/bin/bwrap"
check "fallback slow probe: exit 0" 0 "$(run_lane L --)"
check "fallback slow probe: says why" yes "$(has "$work/L.stderr" 'LANE L: no tmp jail: bwrap probe took over 1 s')"
rm -f "$work/bin/bwrap"

# Remote mode (--host): a fake ssh, rsync and systemd-run run the "host" side here.
cat > "$work/bin/ssh" <<'SSH'
#!/usr/bin/env bash
while [ "${1#-}" != "$1" ]; do case "$1" in -o) shift 2 ;; *) shift ;; esac; done
shift; exec bash -c "$*"
SSH
cat > "$work/bin/rsync" <<'RSYNC'
#!/usr/bin/env bash
a=(); for x in "$@"; do a+=("${x#fakehost:}"); done; exec /usr/bin/rsync "${a[@]}"
RSYNC
cat > "$work/bin/systemd-run" <<'SDR'
#!/usr/bin/env bash
envs=(); wd=.
while [ "${1#-}" != "$1" ]; do
  case "$1" in --working-directory=*) wd="${1#*=}" ;; --setenv=*) envs+=("${1#*=}") ;; esac; shift
done
cd "$wd" && env "${envs[@]}" "$@"
SDR
chmod +x "$work/bin/ssh" "$work/bin/rsync" "$work/bin/systemd-run"
check "remote: exit 0" 0 "$(run_lane R LANE_POLL_SECONDS=0 "FAKE_TMP=$tmp_marker" -- --host fakehost)"
check "remote: the agent's TMPDIR is /tmp" /tmp "$(cat "$work/fake/R.tmpdir")"
check "remote: nothing in the host /tmp" no "$(exists "/tmp/$tmp_marker")"
check "remote: scratch deleted" no "$(exists "$scratch/R")"
check "remote: usage line has disk" yes "$(grep -qE '^LANE R usage out=1k .* disk=[0-9.]+K leaks=0/0$' "$work/R.stdout" && echo yes || echo no)"
check "remote: report names the host scratch" yes "$(has "$(report R)" "fakehost:$scratch/R")"
check "remote failure: exit 7" 7 "$(run_lane R LANE_POLL_SECONDS=0 FAKE_RC=7 -- --host fakehost)"
check "remote failure: scratch kept" yes "$(exists "$scratch/R")"
rm -f "$work/bin/ssh" "$work/bin/rsync" "$work/bin/systemd-run"

# A new lane folder under the orchestrate state root gets the 30-day .retention; others get none; an existing one stays.
pd="$work/home/.local/state/orchestrate/lanes/newproj"; rm -rf "${pd:?}"
check "state-root out-dir: exit 0" 0 "$(run_lane L -- --out-dir "$pd")"
check "state-root out-dir: .retention written" "owner: orchestrate|keep: days 30|why: lane logs and output" "$(paste -sd'|' "$pd/.retention")"
check "out-dir elsewhere: no .retention" no "$(run_lane L -- >/dev/null; exists "$work/out/.retention")"
echo 'owner: other' > "$pd/.retention"; run_lane L -- --out-dir "$pd" >/dev/null
check "state-root out-dir: existing .retention kept" "owner: other" "$(cat "$pd/.retention")"

# A file sync tool can drop the exec bit; every runner script must keep it.
for f in "$here"/../bin/*; do
  case "$f" in *.bak*|*/__pycache__) continue ;; esac
  check "exec bit: bin/$(basename "$f")" yes "$([ -x "$f" ] && echo yes || echo no)"
done

echo
if [ "$failures" -eq 0 ]; then echo "all passed"; else echo "$failures failed"; exit 1; fi
