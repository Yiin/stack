#!/usr/bin/env bash
# Tests for bin/worktree retire/clean and the retire step in bin/lane. Uses temporary repos only.
#   bash ~/.agents/skills/orchestrate/tests/worktree.test.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# Through bash, as bin/lane and bin/hygiene call them: a file sync tool can drop the executable bit.
wt() { bash "$here/../bin/worktree" "$@"; }
lane() { bash "$here/../bin/lane" "$@"; }
work="$(mktemp -d)"
sleepers=()
cleanup() { for p in "${sleepers[@]}"; do kill "$p" 2>/dev/null; done; rm -rf "${work:?}"; }
trap cleanup EXIT

# A private HOME: `clean` also manages stray worktrees of ~/Projects repos, and those must be the test's own.
export HOME="$work/home"; mkdir -p "$HOME/Projects"
# Fake bd (bead state from $work/beads/<id>; comments to $work/bd-comments.log) and a systemctl with no user
# session, except that `show` lists $FAKE_LANE_DIR as a running lane unit's working directory.
mkdir -p "$work/fake" "$work/beads"
cat > "$work/fake/bd" <<'BD'
#!/usr/bin/env bash
case "$1 $2" in
  "show --json") [ -f "$FAKE_BEADS/$3" ] || exit 1; printf '[{"id":"%s","status":"%s"}]\n' "$3" "$(cat "$FAKE_BEADS/$3")" ;;
  "comments add") shift 2; echo "$*" >> "$FAKE_BEADS/../bd-comments.log"; echo ok ;;
  *) exit 1 ;;
esac
BD
cat > "$work/fake/systemctl" <<'SC'
#!/usr/bin/env bash
if [ "$2" = show ] && [ -n "${FAKE_LANE_DIR:-}" ]; then echo "WorkingDirectory=$FAKE_LANE_DIR"; exit 0; fi
exit 1
SC
chmod +x "$work/fake/bd" "$work/fake/systemctl"
export PATH="$work/fake:$PATH" FAKE_BEADS="$work/beads"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=/dev/null
git init --quiet --bare -b main "$work/origin.git"
git clone --quiet "$work/origin.git" "$work/repo" 2>/dev/null
printf 'node_modules/\n.env\n*.log\n.beads/*\n!.beads/config.yaml\n' > "$work/repo/.gitignore"
git -C "$work/repo" add .gitignore && git -C "$work/repo" commit --quiet -m init && git -C "$work/repo" push --quiet origin main
git -C "$work/repo" remote set-head origin main

# The root is a symlink to the real folder, as on a host that keeps worktrees on another disk.
mkdir -p "$work/real-root"
ln -s "$work/real-root" "$work/root"
export ORCHESTRATE_WT_ROOT="$work/root"

failures=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; failures=$((failures + 1)); fi
}
new() { wt new "$work/repo" "$1" >/dev/null 2>&1; echo "$work/real-root/repo/$1"; }
outcome() { wt retire "$1" | awk '{print $1}'; } # removed | kept
land() { # commits a file in the worktree and pushes it to the trunk
  echo "$2" > "$1/$2" && git -C "$1" add "$2" && git -C "$1" commit --quiet -m "$2" && git -C "$1" push --quiet origin HEAD:main 2>/dev/null
}

d="$(new landed)"; land "$d" a.txt
check "landed and clean: removed" removed "$(outcome "$d")"
check "landed and clean: folder gone" no "$([ -e "$d" ] && echo yes || echo no)"
check "landed and clean: branch deleted" "" "$(git -C "$work/repo" branch --list wt/landed)"

d="$(new fresh)"
check "fresh worktree with no changes: removed" removed "$(outcome "$d")"

d="$(new unlanded)"; echo x > "$d/b.txt"; git -C "$d" add b.txt; git -C "$d" commit --quiet -m b
check "unlanded commit: kept" kept "$(outcome "$d")"

d="$(new modified)"; land "$d" c.txt; echo changed > "$d/c.txt"
check "modified tracked file: kept" kept "$(outcome "$d")"

d="$(new untracked)"; land "$d" d.txt; echo new > "$d/notes.md"
check "untracked file: kept" kept "$(outcome "$d")"

d="$(new dotenv)"; land "$d" e.txt; echo SECRET=1 > "$d/.env"
check "ignored .env: kept" kept "$(outcome "$d")"
check "ignored .env: reason names it" yes "$(wt retire "$d" | grep -q '\.env' && echo yes || echo no)"

d="$(new deps)"; land "$d" f.txt; mkdir -p "$d/node_modules/x" "$d/apps/web/node_modules"; echo 1 > "$d/node_modules/x/i.js"; echo 1 > "$d/debug.log"
mkdir -p "$d/tools/gen/node_modules/y"; echo 1 > "$d/tools/gen/node_modules/y/i.js"
check "only node_modules and logs ignored: removed" removed "$(outcome "$d")"

d="$(new beads)"; land "$d" o.txt; mkdir -p "$d/.beads"; touch "$d/.beads/last-touched" "$d/.beads/.sync-head" "$d/.beads/.beads.gate.lock"
check "only bd runtime files ignored: removed" removed "$(outcome "$d")"
d="$(new beadsdb)"; land "$d" p.txt; mkdir -p "$d/.beads/embeddeddolt"; echo db > "$d/.beads/embeddeddolt/data"
check "embedded beads database ignored: kept" kept "$(outcome "$d")"

d="$(new folded)"; land "$d" n.txt; mkdir -p "$d/scratch/node_modules"; echo 1 > "$d/scratch/node_modules/i.js"; echo K=1 > "$d/scratch/.env"
check "ignored .env inside a folded folder: kept" kept "$(outcome "$d")"

# Repos ignore the bd gate files and husky hooks at the root; this repo does so through info/exclude.
printf '/.beads.gate.lock\n/.sync-head\n/.husky/_/\n' >> "$work/repo/.git/info/exclude"
d="$(new rootbd)"; land "$d" q.txt
mkdir -p "$d/.husky/_"; touch "$d/.beads.gate.lock" "$d/.sync-head" "$d/.husky/_/husky.sh" "$d/.husky/_/h"
check "only root bd gate files and husky hooks ignored: removed" removed "$(outcome "$d")"

d="$(new busy)"; land "$d" g.txt; mkdir -p "$d/sub"
(cd "$d/sub" && exec sleep 300) & sleepers+=($!)
sleep 0.2
check "process working inside: kept" kept "$(outcome "$d")"
check "process working inside via symlinked path: kept" kept "$(outcome "$work/root/repo/busy")"

check "main checkout: kept" kept "$(outcome "$work/repo")"

d="$(new nofetch)"; land "$d" h.txt
git -C "$d" remote set-url origin "$work/missing.git"
check "failed fetch: kept" kept "$(outcome "$d")"
git -C "$d" remote set-url origin "$work/origin.git"

# clean walks the symlinked root and removes the landed worktree. The rest have an open bead, so it keeps them.
d="$(new sweep)"; land "$d" i.txt
echo open > "$work/beads/t-keep"
for kept in unlanded modified untracked dotenv folded busy; do wt own "$work/real-root/repo/$kept" t-keep >/dev/null; done
export _WT_TEST_IDLE_MINUTES=0
dry="$(wt clean)"
check "clean dry run sees worktrees under a symlinked root" yes "$(grep -q "^remove  $d " <<<"$dry" && echo yes || echo no)"
check "clean dry run removes nothing" yes "$([ -d "$d" ] && echo yes || echo no)"
applied="$(wt clean --apply)"
check "clean --apply removes the landed worktree" no "$([ -e "$d" ] && echo yes || echo no)"
check "clean --apply removes the failed-fetch worktree once fetch works" no "$([ -e "$work/real-root/repo/nofetch" ] && echo yes || echo no)"
for kept in unlanded modified untracked dotenv folded busy; do
  check "clean --apply keeps $kept" yes "$([ -d "$work/real-root/repo/$kept" ] && echo yes || echo no)"
done
unset _WT_TEST_IDLE_MINUTES

# salvage saves ignored files that a build does not recreate, and never overwrites an earlier salvage.
export ORCHESTRATE_SALVAGE="$work/salvage"
# A test fixture left a read-only folder behind (as a real project's tests once did); salvage must still remove the worktree.
mkdir -p "$work/real-root/repo/dotenv/sealed/inner"; echo x > "$work/real-root/repo/dotenv/sealed/inner/f"
chmod a-w "$work/real-root/repo/dotenv/sealed/inner/f" "$work/real-root/repo/dotenv/sealed/inner" "$work/real-root/repo/dotenv/sealed"
out1="$(wt salvage "$work/real-root/repo/dotenv")"
check "salvage gives the repo folder a 30-day rule" "keep: days 30" "$(grep '^keep:' "$(dirname "$out1")/.retention")"
check "salvage removes the worktree, read-only folders too" no "$([ -e "$work/real-root/repo/dotenv" ] && echo yes || echo no)"
check "salvage keeps the branch" wt/dotenv "$(git -C "$work/repo" branch --list wt/dotenv | tr -d ' *')"
check "salvage tars the ignored secret file" yes "$(tar -tzf "$out1/untracked.tgz" 2>/dev/null | grep -qx '.env' && echo yes || echo no)"
git -C "$work/repo" worktree add --quiet -b wt/dotenv-again "$work/real-root/other/dotenv" main
out2="$(wt salvage "$work/real-root/other/dotenv")"
check "second salvage of one lane name on one day gets its own folder" "$out1-2" "$out2"

git -C "$work/repo" worktree add --quiet --detach "$work/real-root/repo/detached" main
echo y > "$work/real-root/repo/detached/y.txt"; git -C "$work/real-root/repo/detached" add y.txt
git -C "$work/real-root/repo/detached" commit --quiet -m detached-work
head="$(git -C "$work/real-root/repo/detached" rev-parse HEAD)"
out3="$(wt salvage "$work/real-root/repo/detached")"
check "salvage of a detached HEAD keeps its commit on a branch" "$head" "$(git -C "$work/repo" rev-parse "salvage/$(basename "$out3")" 2>/dev/null)"


# bin/lane: fake simmer and a systemctl that has no user session, so the lane runs in this shell.
mkdir -p "$work/bin" "$work/out"
printf '#!/usr/bin/env bash\nexit 1\n' > "$work/bin/systemctl"
cat > "$work/bin/simmer" <<'SIM'
#!/usr/bin/env bash
# Fake simmer: writes a report next to --out and exits with $FAKE_RC.
# bin/lane probes `simmer lane --help` first.
[ "$*" = "lane --help" ] && { echo "  --harness <name>  claude or codex"; exit 0; }
while [ $# -gt 0 ]; do [ "$1" = --out ] && out="$2"; shift; done
echo report > "$out"; exit "${FAKE_RC:-0}"
SIM
chmod +x "$work/bin/systemctl" "$work/bin/simmer"
echo brief > "$work/brief.md"
run_lane() { # lane-name worktree rc [extra args]
  local name="$1" dir="$2" rc="$3"; shift 3
  PATH="$work/bin:$PATH" FAKE_RC="$rc" lane "$name" "$work/brief.md" --worktree "$dir" --out-dir "$work/out" --harness claude "$@" >/dev/null 2>&1
}
d="$(new lane-ok)"; land "$d" j.txt; run_lane L1 "$d" 0
check "lane exit 0, landed: worktree removed" no "$([ -e "$d" ] && echo yes || echo no)"
d="$(new lane-fail)"; land "$d" k.txt; run_lane L2 "$d" 1
check "lane exit 1: worktree kept" yes "$([ -d "$d" ] && echo yes || echo no)"
d="$(new lane-keep)"; land "$d" l.txt; run_lane L3 "$d" 0 --keep-worktree
check "lane --keep-worktree: worktree kept" yes "$([ -d "$d" ] && echo yes || echo no)"
d="$(new lane-dirty)"; land "$d" m.txt; echo wip > "$d/m.txt"; run_lane L4 "$d" 0
check "lane exit 0 with uncommitted work: worktree kept" yes "$([ -d "$d" ] && echo yes || echo no)"
check "lane exit 0 with uncommitted work: work intact" wip "$(cat "$d/m.txt")"

# git-twig integration: uses git-twig without --quiet, prints only the path on stdout, and falls back when disabled.
mkdir -p "$work/twig-bin"
cat > "$work/twig-bin/git-twig" <<'TWIG'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${TWIG_LOG:?}"
case "$1" in
  new) shift; git worktree add "$@" ;;
  remove) shift; git worktree remove "$@" ;;
  list) shift; git worktree list "$@" ;;
  *) exit 2 ;;
esac
TWIG
chmod +x "$work/twig-bin/git-twig"
twig_log="$work/twig.log"
: > "$twig_log"
out_path="$(PATH="$work/twig-bin:$PATH" TWIG_LOG="$twig_log" wt new "$work/repo" twig-check)"
check "twig new prints only worktree path on stdout" "$work/real-root/repo/twig-check" "$out_path"
check "twig new invokes git-twig new without --quiet" yes "$(grep -qx "new -b wt/twig-check $out_path origin/main" "$twig_log" && echo yes || echo no)"
PATH="$work/twig-bin:$PATH" TWIG_LOG="$twig_log" wt retire "$out_path" >/dev/null
check "twig retire invokes git-twig remove" yes "$(grep -qx "remove $out_path" "$twig_log" && echo yes || echo no)"
out_salv="$(PATH="$work/twig-bin:$PATH" TWIG_LOG="$twig_log" wt new "$work/repo" twig-salv)"
echo dirty > "$out_salv/dirty.txt"
PATH="$work/twig-bin:$PATH" TWIG_LOG="$twig_log" wt salvage "$out_salv" >/dev/null
check "twig salvage invokes git-twig remove --force" yes "$(grep -qx "remove --force $out_salv" "$twig_log" && echo yes || echo no)"
: > "$twig_log"
out_notwig="$(PATH="$work/twig-bin:$PATH" TWIG_LOG="$twig_log" ORCHESTRATE_NO_TWIG=1 wt new "$work/repo" no-twig)"
check "ORCHESTRATE_NO_TWIG=1 bypasses git-twig" 0 "$(wc -l < "$twig_log" | tr -d ' ')"
check "ORCHESTRATE_NO_TWIG=1 still creates worktree" yes "$([ -f "$out_notwig/.git" ] && echo yes || echo no)"
ORCHESTRATE_NO_TWIG=1 wt retire "$out_notwig" >/dev/null

# Landing by rebase or squash: the branch tip is not an ancestor of the trunk, but its changes are in it.
d="$(new rebased)"; echo r > "$d/r.txt"; git -C "$d" add r.txt; git -C "$d" commit --quiet -m r
git -C "$work/repo" pull --quiet origin main 2>/dev/null; echo other > "$work/repo/other.txt"; git -C "$work/repo" add other.txt
git -C "$work/repo" commit --quiet -m other; git -C "$work/repo" cherry-pick --quiet "$(git -C "$d" rev-parse HEAD)"
git -C "$work/repo" push --quiet origin main
check "rebased onto the trunk (same patch): removed" removed "$(outcome "$d")"
d="$(new squashed)"; for f in s1 s2; do echo "$f" > "$d/$f.txt"; git -C "$d" add "$f.txt"; git -C "$d" commit --quiet -m "$f"; done
git -C "$work/repo" pull --quiet origin main 2>/dev/null; git -C "$work/repo" merge --quiet --squash "wt/squashed" >/dev/null
git -C "$work/repo" commit --quiet -m squash; git -C "$work/repo" push --quiet origin main
check "squash-merged into the trunk: removed" removed "$(outcome "$d")"
check "squash-merged: branch deleted" "" "$(git -C "$work/repo" branch --list wt/squashed)"
d="$(new halfsquash)"; for f in h1 h2; do echo "$f" > "$d/$f.txt"; git -C "$d" add "$f.txt"; git -C "$d" commit --quiet -m "$f"; done
git -C "$work/repo" pull --quiet origin main 2>/dev/null; git -C "$work/repo" cherry-pick --quiet "$(git -C "$d" rev-parse HEAD~1)"
git -C "$work/repo" push --quiet origin main
check "only part of the branch in the trunk: kept" kept "$(outcome "$d")"

# The lifetime rule in `clean`, in its own root. _WT_TEST_IDLE_MINUTES=0 makes every worktree idle.
export ORCHESTRATE_WT_ROOT="$work/root2"
new2() { # new2 <lane> [bead]: a worktree with one unlanded commit
  local d
  d="$(wt new "$work/repo" "$1" ${2:+--bead "$2"} 2>/dev/null)"
  echo "$1" > "$d/$1.txt"; git -C "$d" add "$1.txt"; git -C "$d" commit --quiet -m "$1"; echo wip > "$d/wip.md"
  echo "$d"
}
d_open="$(new2 open1 t-1)"; echo open > "$work/beads/t-1"
d_closed="$(new2 closed1 t-2)"; echo closed > "$work/beads/t-2"
d_landed="$(wt new "$work/repo" landed2 --bead t-3)"; echo closed > "$work/beads/t-3"; land "$d_landed" landed2.txt
mkdir -p "$d_landed/vendor/pkg"; echo 1 > "$d_landed/vendor/pkg/a.php"
d_unknown="$(new2 unknown1 t-404)"
d_nobead="$(new2 nobead1)"
d_fresh="$(new2 fresh1)"
d_lane="$(new2 lane1)"
d_proc="$(new2 proc1)"; (cd "$d_proc" && exec sleep 300) & sleepers+=($!)
d_owned="$(new2 owned1)"; wt own "$d_owned" t-5 >/dev/null; echo in_progress > "$work/beads/t-5"
check "new --bead records the owner" t-1 "$(cat "$(git -C "$d_open" rev-parse --absolute-git-dir)/orchestrate-bead")"
mkdir -p "$work/root2/repo/OLD-review"; echo log > "$work/root2/repo/OLD.log"; ln -s "$work/gone" "$work/root2/repo/deadlink"
sleep 0.2
dry="$(_WT_TEST_IDLE_MINUTES=0 FAKE_LANE_DIR="$d_lane" wt clean)"
check "clean dry run changes nothing" yes "$([ -d "$d_closed" ] && [ -d "$d_nobead" ] && [ -e "$work/root2/repo/OLD.log" ] && echo yes || echo no)"
check "clean dry run names the salvage" yes "$(grep -q "^salvage $d_closed " <<<"$dry" && echo yes || echo no)"
# The fresh worktree is not idle: run clean on it alone first, without the hook.
fresh_line="$(wt clean | grep -F "$d_fresh ")"
check "no bead, changed today: kept" yes "$(grep -q 'no bead, changed within 2d' <<<"$fresh_line" && echo yes || echo no)"
mv -f "$d_fresh" "$work/fresh-aside"   # hide it from the idle run below
applied="$(_WT_TEST_IDLE_MINUTES=0 FAKE_LANE_DIR="$d_lane" wt clean --apply)"
mv -f "$work/fresh-aside" "$d_fresh"
gone() { [ -e "$1" ] && echo no || echo yes; }
check "open bead: kept" no "$(gone "$d_open")"
check "open bead: reason names it" yes "$(grep -q "$d_open .*bead t-1 is open" <<<"$applied" && echo yes || echo no)"
check "in_progress bead set by own: kept" no "$(gone "$d_owned")"
check "bead state unknown (bd fails): kept" no "$(gone "$d_unknown")"
check "running lane unit: kept" no "$(gone "$d_lane")"
check "process inside, no bead, idle: kept" no "$(gone "$d_proc")"
check "closed bead, landed, vendor only: removed" yes "$(gone "$d_landed")"
check "closed bead, unlanded: removed" yes "$(gone "$d_closed")"
salv="$(sed -n "s|^salvaged $d_closed .* -> ||p" <<<"$applied")"
check "closed bead, unlanded: patch and untracked saved" yes "$([ -f "$salv/changes.patch" ] && tar -tzf "$salv/untracked.tgz" | grep -qx wip.md && echo yes || echo no)"
check "closed bead, unlanded: branch kept" wt/closed1 "$(git -C "$work/repo" branch --list wt/closed1 | tr -d ' *+')"
check "closed bead, unlanded: salvage noted on the bead" yes "$(grep -q "^t-2 .*$salv" "$work/bd-comments.log" && echo yes || echo no)"
check "no bead, idle, unlanded: salvaged" yes "$(gone "$d_nobead")"
check "no bead, idle: branch kept" wt/nobead1 "$(git -C "$work/repo" branch --list wt/nobead1 | tr -d ' *+')"
root_salv="$ORCHESTRATE_SALVAGE/repo/root-entries-$(date +%Y%m%d)"
check "old lane log in the root: moved to salvage" yes "$([ ! -e "$work/root2/repo/OLD.log" ] && [ -f "$root_salv/OLD.log" ] && echo yes || echo no)"
check "old review folder in the root: moved to salvage" yes "$([ ! -e "$work/root2/repo/OLD-review" ] && [ -d "$root_salv/OLD-review" ] && echo yes || echo no)"
check "dead link in the root: deleted" yes "$([ -L "$work/root2/repo/deadlink" ] && echo no || echo yes)"
echo new > "$work/root2/repo/NEW.log"
# A bulk move resets ctime but not mtime. The entry is still idle.
mkdir -p "$work/root2/repo/MOVED-review"; touch -m -d '2026-01-01' "$work/root2/repo/MOVED-review"
check "old mtime, new ctime: idle" yes "$(_WT_TEST_IDLE_MINUTES=60 wt clean | grep -q "^salvage $work/root2/repo/MOVED-review " && echo yes || echo no)"
check "new lane log in the root: kept" yes "$(wt clean --apply >/dev/null; [ -e "$work/root2/repo/NEW.log" ] && echo yes || echo no)"
check "clean rejects --older-than 0" 2 "$(wt clean --older-than 0 >/dev/null 2>&1; echo $?)"

# Stray agent worktrees outside ~/Projects follow the same rule, and so do the worktrees Claude Code
# (<repo>/.claude/worktrees/) and simmer (<repo>/.git/simmer-tmp/) put inside a checkout. Other worktrees
# inside a ~/Projects checkout are only listed.
ln -s "$work/repo" "$HOME/Projects/repo"
ln -s "$work/repo" "$HOME/Projects/repo-alias" # a second name for the same checkout
git -C "$work/repo" worktree add --quiet -b wt/stray1 "$work/elsewhere/stray1" main
echo s > "$work/elsewhere/stray1/s.txt"
git -C "$work/repo" worktree add --quiet -b wt/inproj "$work/repo/.claude/worktrees/inproj" main
echo s > "$work/repo/.claude/worktrees/inproj/s.txt"
git -C "$work/repo" worktree add --quiet -b wt/cc-open "$work/repo/.claude/worktrees/cc-open" main
wt own "$work/repo/.claude/worktrees/cc-open" t-6 >/dev/null; echo open > "$work/beads/t-6"
git -C "$work/repo" worktree add --quiet -b simmer/e-child-1 "$work/repo/.git/simmer-tmp/child-a1" main
echo s > "$work/repo/.git/simmer-tmp/child-a1/s.txt"
git -C "$work/repo" worktree add --quiet -b wt/other "$work/repo/scratch-wt" main
strays="$(wt strays)"
check "strays lists a worktree outside the root" yes "$(grep -q "^stray   $work/elsewhere/stray1 " <<<"$strays" && echo yes || echo no)"
dry="$(_WT_TEST_IDLE_MINUTES=0 wt clean)"
check "clean dry run names the idle Claude Code worktree" yes "$(grep -q "^salvage $work/repo/.claude/worktrees/inproj " <<<"$dry" && echo yes || echo no)"
check "clean dry run names the idle simmer worktree" yes "$(grep -q "^salvage $work/repo/.git/simmer-tmp/child-a1 " <<<"$dry" && echo yes || echo no)"
check "clean lists a worktree once when two ~/Projects names reach its checkout" 1 "$(grep -c "^salvage $work/repo/.claude/worktrees/inproj " <<<"$dry")"
_WT_TEST_IDLE_MINUTES=0 wt clean --apply >/dev/null
check "idle stray outside ~/Projects: salvaged" yes "$(gone "$work/elsewhere/stray1")"
check "idle Claude Code worktree in a checkout: salvaged" yes "$(gone "$work/repo/.claude/worktrees/inproj")"
check "idle Claude Code worktree: branch kept" wt/inproj "$(git -C "$work/repo" branch --list wt/inproj | tr -d ' *+')"
check "Claude Code worktree with an open bead: kept" no "$(gone "$work/repo/.claude/worktrees/cc-open")"
check "idle simmer worktree in .git/simmer-tmp: salvaged" yes "$(gone "$work/repo/.git/simmer-tmp/child-a1")"
check "idle simmer worktree: branch kept" simmer/e-child-1 "$(git -C "$work/repo" branch --list simmer/e-child-1 | tr -d ' *+')"
check "other worktree inside a ~/Projects checkout: left alone" no "$(gone "$work/repo/scratch-wt")"

echo
if [ "$failures" -eq 0 ]; then echo "all passed"; else echo "$failures failed"; exit 1; fi
