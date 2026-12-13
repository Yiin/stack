#!/usr/bin/env bash
# Tests for bin/lane-status: active units (agent/land/fix), STALLED? detection,
# recent exited lanes, dirty worktree counts, --since filtering, and <= 25-line cap.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
status_bin="${LANE_STATUS_BIN:-$here/../bin/lane-status}"
work="$(mktemp -d)"
cleanup() { rm -rf "${work:?}"; }
trap cleanup EXIT

failures=0
check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; failures=$((failures + 1)); fi
}
has() { grep -qF -- "$2" "$1" && echo yes || echo no; }

mkdir -p "$work/bin" "$work/lanes" "$work/wt/demo-proj"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=/dev/null

# Fixed reference clock: 2026-11-29 03:00:00 UTC = 1795921200
NOW=1795921200

# Create a fake worktree with 2 dirty files for finished lane "p-dirty1"
git init --quiet -b main "$work/wt/demo-proj/dirty1"
echo a > "$work/wt/demo-proj/dirty1/a.txt"
git -C "$work/wt/demo-proj/dirty1" add a.txt
git -C "$work/wt/demo-proj/dirty1" commit --quiet -m init
echo dirty1 > "$work/wt/demo-proj/dirty1/u1.txt"
echo dirty2 > "$work/wt/demo-proj/dirty1/u2.txt"

# Active lane usage files
# 1) p-active1: running agent, active 10m ago, updated 30s ago, 1 relay
cat > "$work/lanes/p-active1.usage.json" <<'EOF'
{"running":true,"harness":"agy","model":"gemini-4-neon-high","turns":22,"peakContext":158000,"relays":1,"updatedAt":"2026-11-29T02:59:30Z"}
EOF
touch -d "@$((NOW - 30))" "$work/lanes/p-active1.usage.json"

# 2) p-stalled1: running agent, started 50m ago, last updated 40m ago -> STALLED?
cat > "$work/lanes/p-stalled1.usage.json" <<'EOF'
{"running":true,"harness":"claude","model":"claude-opus-5-5","turns":14,"peakContext":140000,"relays":0,"updatedAt":"2026-11-29T02:20:00Z"}
EOF
touch -d "@$((NOW - 2400))" "$work/lanes/p-stalled1.usage.json"

# 3) p-land1: currently in land phase, land output updated 1m ago
cat > "$work/lanes/p-land1.usage.json" <<'EOF'
{"running":false,"harness":"agy","model":"gemini-4-neon-high","turns":30,"peakContext":161000,"relays":0,"updatedAt":"2026-11-29T02:50:00Z"}
EOF
touch -d "@$((NOW - 600))" "$work/lanes/p-land1.usage.json"
echo "[land] waiting" > "$work/lanes/p-land1.land-1.out"
touch -d "@$((NOW - 60))" "$work/lanes/p-land1.land-1.out"

# 4) p-fixlane1: currently in fix1 phase
cat > "$work/lanes/p-fixlane1.fix1.usage.json" <<'EOF'
{"running":true,"harness":"claude","model":"claude-sonnet-5-5","turns":4,"peakContext":72000,"relays":0,"updatedAt":"2026-11-29T02:59:00Z"}
EOF
touch -d "@$((NOW - 60))" "$work/lanes/p-fixlane1.fix1.usage.json"

# Recently exited lanes
# a) p-done1: finished 5m ago, exit 0, landed
cat > "$work/lanes/p-done1.runner.out" <<'EOF'
LANE p-done1 exit 0
LAND-RESULT landed /tmp/summary.md
EOF
cat > "$work/lanes/p-done1.usage.json" <<'EOF'
{"running":false,"harness":"agy","model":"gemini-4-neon-high","turns":18,"peakContext":112000,"relays":0}
EOF
touch -d "@$((NOW - 300))" "$work/lanes/p-done1.runner.out" "$work/lanes/p-done1.usage.json"

# b) p-dirty1: finished 15m ago, exit 1, gate-failed, dirty worktree (2 files)
cat > "$work/lanes/p-dirty1.runner.out" <<'EOF'
LANE p-dirty1 exit 1
LAND-RESULT gate-failed /tmp/s2.md
EOF
touch -d "@$((NOW - 900))" "$work/lanes/p-dirty1.runner.out"

# c) p-old1: finished 3h ago, exit 75
cat > "$work/lanes/p-old1.runner.out" <<'EOF'
LANE p-old1 exit 75
EOF
touch -d "@$((NOW - 10800))" "$work/lanes/p-old1.runner.out"

# Fake systemctl returning the 4 active runner units + child phase units + 1 unrelated project unit
cat > "$work/bin/systemctl" <<EOF
#!/usr/bin/env bash
cat <<'OUT'
Id=runner-p-active1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:50:00 UTC
ExecStart={ path=/usr/bin/bash ; argv[]=/usr/bin/bash -lc "bin/lane p-active1 brief --out-dir $work/lanes --harness agy --model gemini-4-neon-high" ; ignore_errors=no }

Id=lane-p-active1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:50:01 UTC
ExecStart={ path=/usr/bin/env ; argv[]=simmer lane brief --out $work/lanes/p-active1.last.md ; ignore_errors=no }

Id=runner-p-stalled1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:10:00 UTC
ExecStart={ path=/usr/bin/bash ; argv[]=/usr/bin/bash -lc "bin/lane p-stalled1 brief --out-dir $work/lanes --harness claude --model claude-opus-5-5" ; ignore_errors=no }

Id=lane-p-stalled1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:10:01 UTC
ExecStart={ path=/usr/bin/env ; argv[]=simmer lane brief --out $work/lanes/p-stalled1.last.md ; ignore_errors=no }

Id=runner-p-land1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:30:00 UTC
ExecStart={ path=/usr/bin/bash ; argv[]=/usr/bin/bash -lc "bin/lane p-land1 brief --out-dir $work/lanes --harness agy --model gemini-4-neon-high" ; ignore_errors=no }

Id=lane-p-land1-land.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:55:00 UTC
ExecStart={ path=/usr/bin/env ; argv[]=bash $work/lanes/p-land1.land.sh ; ignore_errors=no }

Id=runner-p-fixlane1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:40:00 UTC
ExecStart={ path=/usr/bin/bash ; argv[]=/usr/bin/bash -lc "bin/lane p-fixlane1 brief --out-dir $work/lanes --harness claude --model claude-opus-5-5" ; ignore_errors=no }

Id=lane-p-fixlane1.fix1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:58:00 UTC
ExecStart={ path=/usr/bin/env ; argv[]=simmer lane fix --out $work/lanes/p-fixlane1.fix1.last.md ; ignore_errors=no }

Id=runner-other-proj1.service
ActiveState=active
SubState=running
ActiveEnterTimestamp=Sun 2026-11-29 02:50:00 UTC
ExecStart={ path=/usr/bin/bash ; argv[]=/usr/bin/bash -lc "bin/lane other-proj1 brief --out-dir /nonexistent/other --harness claude" ; ignore_errors=no }
OUT
EOF
chmod +x "$work/bin/systemctl"

out="$work/status.out"
PATH="$work/bin:$PATH" LANE_STATUS_NOW="$NOW" python3 "$status_bin" \
  --project demo-proj --out-dir "$work/lanes" --worktree-root "$work/wt/demo-proj" > "$out"
check "exit 0" 0 $?
check "header counts active/phases/stalled/recent" yes "$(has "$out" '[demo-proj] active=4 (agent=2 land=1 fix=1) stalled=1 recent=3')"
check "filters out unrelated project unit" no "$(has "$out" 'other-proj1')"
check "active1 shows agent phase, neon-h, turns, peak, relay" yes "$(grep -qE 'p-active1.*10m.*agent.*agy/neon-h.*t=22.*pk=158k.*r=1.*upd=30s' "$out" && echo yes || echo no)"
check "stalled1 flagged STALLED?" yes "$(grep -qE 'p-stalled1.*50m.*agent.*claude/opus.*upd=40m STALLED\?' "$out" && echo yes || echo no)"
check "land1 shows land phase" yes "$(grep -qE 'p-land1.*30m.*land.*upd=1m' "$out" && echo yes || echo no)"
check "fixlane1 shows fix1 phase and sonnet model" yes "$(grep -qE 'p-fixlane1.*20m.*fix1.*claude/sonnet.*t=4.*pk=72k' "$out" && echo yes || echo no)"
check "recent done1 shows pass and landed" yes "$(grep -qE 'p-done1.*5m.*pass.*exit=0.*land=landed.*pk=112k' "$out" && echo yes || echo no)"
check "recent dirty1 shows dirty=2" yes "$(grep -qE 'p-dirty1.*15m.*fail.*exit=1.*land=gate-failed.*dirty=2' "$out" && echo yes || echo no)"
check "recent old1 shows scrub exit=75" yes "$(grep -qE 'p-old1.*3h.*scrub.*exit=75' "$out" && echo yes || echo no)"
check "line count <= 25" yes "$([ "$(wc -l < "$out")" -le 25 ] && echo yes || echo no)"

# --since 1h hides 3h-old lane
out_since="$work/status-since.out"
PATH="$work/bin:$PATH" LANE_STATUS_NOW="$NOW" python3 "$status_bin" \
  --project demo-proj --out-dir "$work/lanes" --worktree-root "$work/wt/demo-proj" --since 1h > "$out_since"
check "--since 1h keeps recent lanes" yes "$(has "$out_since" 'p-dirty1')"
check "--since 1h drops 3h-old lane" no "$(has "$out_since" 'p-old1')"

# Hard 25-line cap even with 30 recent lanes
for i in $(seq 1 30); do
  printf 'LANE p-many%02d exit 0\nLAND-RESULT landed /tmp/s\n' "$i" > "$work/lanes/p-many$(printf '%02d' "$i").runner.out"
  touch -d "@$((NOW - 100 - i))" "$work/lanes/p-many$(printf '%02d' "$i").runner.out"
done
out_cap="$work/status-cap.out"
PATH="$work/bin:$PATH" LANE_STATUS_NOW="$NOW" python3 "$status_bin" \
  --project demo-proj --out-dir "$work/lanes" --worktree-root "$work/wt/demo-proj" --recent 30 > "$out_cap"
check "hard cap stays <= 25 lines" yes "$([ "$(wc -l < "$out_cap")" -le 25 ] && echo yes || echo no)"
check "hard cap prints truncation marker" yes "$(has "$out_cap" '... (+')"

echo
if [ "$failures" -eq 0 ]; then echo "all passed"; else echo "$failures failed"; exit 1; fi
