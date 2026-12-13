#!/usr/bin/env bash
# Tests for bin/retention (the .retention contract), bin/compress-transcripts, and the exec bits of the
# scripts bin/hygiene runs. Uses a temporary HOME only.
#   bash ~/.agents/skills/orchestrate/tests/hygiene.test.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
bin="$here/../bin"
work="$(mktemp -d)"
sleeper=""
trap '[ -n "$sleeper" ] && kill "$sleeper" 2>/dev/null; rm -rf "${work:?}"' EXIT

failures=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; failures=$((failures + 1)); fi
}
exists() { [ -e "$1" ] && echo yes || echo no; }
old() { touch -h -d "$1 days ago" "$2"; } # days path
retention() { HOME="$work/home" PATH="$work/fakebin:$PATH" python3 "$bin/retention" "$@"; }

# Exec bits: a file sync tool can drop them.
for f in hygiene retention compress-transcripts worktree lanes lane lanes lane-status; do
  check "exec bit bin/$f" yes "$([ -x "$bin/$f" ] && echo yes || echo no)"
done

h="$work/home"
mkdir -p "$h/.cache" "$h/.local/state" "$h/.local/share"

# keep: days 7 (children judged by their newest mtime, including files deep inside)
d="$h/.cache/daysdir"; mkdir -p "$d/oldrun/sub" "$d/newrun" "$d/oldtree/deep"
printf 'owner: t\nkeep: days 7\nwhy: test\n' > "$d/.retention"
echo x > "$d/oldrun/sub/f"; old 10 "$d/oldrun/sub/f"; old 10 "$d/oldrun/sub"; old 10 "$d/oldrun"
echo x > "$d/newrun/f"
echo x > "$d/oldtree/deep/fresh"; old 10 "$d/oldtree/deep"; old 10 "$d/oldtree"
echo x > "$d/oldfile"; old 9 "$d/oldfile"
old 30 "$d/.retention"

# keep: last 2
l="$h/.local/state/lastdir"; mkdir -p "$l"
printf 'owner: t\nkeep: last 2\n' > "$l/.retention"
for i in 1 2 3 4; do mkdir "$l/run$i"; echo x > "$l/run$i/f"; old $((10 - i)) "$l/run$i/f"; old $((10 - i)) "$l/run$i"; done

# keep: live / forever / tool never touched, even when old and over cap
for k in live forever tool; do
  p="$h/.local/share/$k"; mkdir -p "$p/ancient"; echo x > "$p/ancient/f"; old 400 "$p/ancient/f"; old 400 "$p/ancient"
  printf 'owner: t\nkeep: %s\ncap: 1K\n' "$k" > "$p/.retention"
  head -c 20000 /dev/zero > "$p/big"; old 400 "$p/big"
done

# nested owner (two levels down) and a bad file
n="$h/.local/share/proj/backups"; mkdir -p "$n/2020"; echo x > "$n/2020/f"; old 100 "$n/2020/f"; old 100 "$n/2020"
printf 'owner: proj\nkeep: days 30\n' > "$n/.retention"
# owner inside an owned folder: the inner rule applies, the outer rule leaves the inner folder alone
o="$h/.local/state/outer"; mkdir -p "$o/runs/r1" "$o/runs/r2" "$o/runs/r3"
printf 'owner: t\nkeep: days 1\n' > "$o/.retention"; printf 'owner: t\nkeep: last 1\n' > "$o/runs/.retention"
for i in 1 2 3; do old $((5 - i)) "$o/runs/r$i"; done; old 10 "$o/runs/.retention"; old 10 "$o/runs"
b="$h/.cache/badrule"; mkdir -p "$b/old"; old 100 "$b/old"
printf 'owner: t\nkeep: days\n' > "$b/.retention"
nb="$h/.cache/noowner"; mkdir -p "$nb/old"; old 100 "$nb/old"
printf 'keep: days 1\n' > "$nb/.retention"

# in use: a process has its cwd inside an old child
u="$h/.cache/inuse"; mkdir -p "$u/busy" "$u/idle"
printf 'owner: t\nkeep: days 1\n' > "$u/.retention"
old 10 "$u/busy"; old 10 "$u/idle"
(cd "$u/busy" && exec sleep 300) & sleeper=$!
sleep 0.3

# a symlink child: the link goes, its target stays
outside="$work/outside"; mkdir -p "$outside"; echo keep > "$outside/f"
ln -s "$outside" "$d/oldlink"; old 10 "$d/oldlink"

# A top-level symlink to a folder elsewhere (for example ~/.local/state/orchestrate -> /srv/...)
# counts as a folder under the root, with owners found down to depth 4. Links into ~/Projects are ignored.
lk="$work/srv-orch"; c="$lk/lanes/proj/coord"; mkdir -p "$c/oldlane" "$c/newlane"
printf 'owner: t\nkeep: days 7\n' > "$c/.retention"; old 30 "$c/oldlane"
ln -s "$lk" "$h/.local/state/orch"
mkdir -p "$work/srv-wt/repo"; ln -s "$work/srv-wt" "$h/.local/share/wtlink"
pr="$h/Projects/repo"; mkdir -p "$pr/old"; printf 'owner: t\nkeep: days 1\n' > "$pr/.retention"; old 30 "$pr/old"
ln -s "$pr" "$h/.local/share/projlink"

# unowned
mkdir -p "$h/.cache/stray"; head -c 50000 /dev/urandom > "$h/.cache/stray/blob"

# Lane folders: review folders, running lanes and lanes with an open bead stay (fake systemctl and bd)
fb="$work/fakebin"; mkdir -p "$fb"
printf '#!/bin/sh\necho "lane-RUN-land.service loaded active running x"\n' > "$fb/systemctl"
# Fake bd answers by the folder it runs in: home (prefix me) or the proj repo (prefix proj-x, named with ~/ in
# its README). A README path to a folder with no .beads is ignored.
cat > "$fb/bd" <<'SH'
#!/bin/sh
case "$(basename "$PWD")/$2" in
  home/me-open.1) echo '[{"id":"me-open.1","status":"open"}]' ;;
  home/me-done.1) echo '[{"id":"me-done.1","status":"closed"}]' ;;
  projrepo/proj-x-open.1) echo '[{"id":"proj-x-open.1","status":"in_progress"}]' ;;
  projrepo/proj-x-done.1) echo '[{"id":"proj-x-done.1","status":"closed"}]' ;;
  *) echo '{"error":"no issues found matching the provided IDs"}' ;;
esac
SH
mkdir -p "$h/.beads" "$h/Projects/projrepo/.beads" "$h/.agents/orchestrate/projects/a" "$h/.agents/orchestrate/projects/b"
echo 'issue-prefix: "me"' > "$h/.beads/config.yaml"
printf '# issue-prefix: "wrong"\nissue-prefix: "proj-x"\n' > "$h/Projects/projrepo/.beads/config.yaml"
echo "- Beads: run bd from $h." > "$h/.agents/orchestrate/projects/a/README.md"
echo '- Repo: ~/Projects/projrepo (trunk main). Notes in ~/Projects/nobeads.' > "$h/.agents/orchestrate/projects/b/README.md"
chmod +x "$fb/systemctl" "$fb/bd"
lf="$h/.local/state/lanefold"; mkdir -p "$lf/X-review" "$lf/review"
printf 'owner: t\nkeep: days 7\n' > "$lf/.retention"
echo "claim me-open.1" > "$lf/OPEN.brief.md"; echo "claim me-done.1" > "$lf/DONE.brief.md"; echo "claim other-db.2" > "$lf/GONE.brief.md"
echo "claim me-gone.9" > "$lf/MISS.brief.md"
echo "Beads: proj-x-open.1" > "$lf/POPEN.brief.md"; echo "claim proj-x-done.1" > "$lf/PDONE.brief.md"
for f in RUN.log OPEN.last.md DONE.log; do echo x > "$lf/$f"; done
for f in RUN.log OPEN.brief.md OPEN.last.md DONE.brief.md DONE.log GONE.brief.md MISS.brief.md POPEN.brief.md PDONE.brief.md X-review review; do old 30 "$lf/$f"; done

dry="$(retention)"
check "dry run deletes nothing" yes "$(exists "$d/oldrun")"
check "dry run lists days child" 1 "$(grep -c "^retention delete [0-9]* $d/oldrun (days 7)$" <<<"$dry")"
check "dry run lists last child" 1 "$(grep -c "^retention delete [0-9]* $l/run1 (last 2)$" <<<"$dry")"
check "dry run reports in-use child" 1 "$(grep -c "^retention skip $u/busy: in use$" <<<"$dry")"
check "bad keep reported" 1 "$(grep -c "^retention bad $b/.retention: bad keep: days$" <<<"$dry")"
check "missing owner reported" 1 "$(grep -c "^retention bad $nb/.retention: no owner$" <<<"$dry")"
check "over cap reported (live)" 1 "$(grep -c "^retention over-cap [0-9]* 1024 $h/.local/share/live$" <<<"$dry")"
check "unowned listed" 1 "$(grep -c "^unowned [0-9]* $h/.cache/stray$" <<<"$dry")"
check "owned top folder not unowned" 0 "$(grep -c " $d$" <<<"$dry")"
check "folder with nested owner still unowned at top" 1 "$(grep -c "^unowned [0-9]* $h/.local/share/proj$" <<<"$dry")"
check "linked folder: depth-4 owner enforced (dry)" 1 "$(grep -c "^retention delete [0-9]* $c/oldlane (days 7)$" <<<"$dry")"
check "linked folder with no owner: unowned under its link" 1 "$(grep -c "^unowned [0-9]* $h/.local/share/wtlink$" <<<"$dry")"
check "link into ~/Projects: ignored" 0 "$(grep -c "projlink\|$pr" <<<"$dry")"
check "unowned sorted by size" "$h/.cache/stray" "$(grep '^unowned' <<<"$dry" | head -1 | cut -d' ' -f3)"

retention --apply > "$work/apply.log"
check "days: old child deleted" no "$(exists "$d/oldrun")"
check "days: old file deleted" no "$(exists "$d/oldfile")"
check "days: new child kept" yes "$(exists "$d/newrun")"
check "days: old folder with a fresh file kept" yes "$(exists "$d/oldtree/deep/fresh")"
check "days: .retention kept" yes "$(exists "$d/.retention")"
check "days: symlink child removed" no "$(exists "$d/oldlink")"
check "days: symlink target kept" yes "$(exists "$outside/f")"
check "last: two oldest deleted" "no no" "$(exists "$l/run1") $(exists "$l/run2")"
check "last: two newest kept" "yes yes" "$(exists "$l/run3") $(exists "$l/run4")"
for k in live forever tool; do
  check "$k: untouched" "yes yes" "$(exists "$h/.local/share/$k/ancient/f") $(exists "$h/.local/share/$k/big")"
done
check "nested owner enforced" no "$(exists "$n/2020")"
check "inner owner: outer rule keeps it" yes "$(exists "$o/runs/.retention")"
check "inner owner: own rule applied" "no no yes" "$(exists "$o/runs/r1") $(exists "$o/runs/r2") $(exists "$o/runs/r3")"
check "bad rule: nothing deleted" yes "$(exists "$b/old")"
check "no owner: nothing deleted" yes "$(exists "$nb/old")"
check "in use: busy child kept" yes "$(exists "$u/busy")"
check "in use: idle child deleted" no "$(exists "$u/idle")"
check "linked folder: old child deleted, new kept" "no yes" "$(exists "$c/oldlane") $(exists "$c/newlane")"
check "linked folder: link kept" yes "$([ -L "$h/.local/state/orch" ] && echo yes || echo no)"
check "link into ~/Projects: untouched" yes "$(exists "$pr/old")"
check "unowned: never deleted" yes "$(exists "$h/.cache/stray/blob")"
check "lane: review folders kept" "yes yes" "$(exists "$lf/X-review") $(exists "$lf/review")"
check "lane: running lane kept" yes "$(exists "$lf/RUN.log")"
check "lane: open bead keeps its lane" "yes yes" "$(exists "$lf/OPEN.brief.md") $(exists "$lf/OPEN.last.md")"
check "lane: closed bead lane deleted" "no no" "$(exists "$lf/DONE.brief.md") $(exists "$lf/DONE.log")"
check "lane: bead of an unknown prefix keeps its lane" yes "$(exists "$lf/GONE.brief.md")"
check "lane: bead bd cannot find keeps its lane" yes "$(exists "$lf/MISS.brief.md")"
check "lane: unresolved bead reported" 1 "$(grep -c "^retention skip $lf/GONE.brief.md: lane GONE claims bead other-db.2 that bd cannot resolve (kept as open)$" "$work/apply.log")"
check "lane: other project's open bead keeps its lane" yes "$(exists "$lf/POPEN.brief.md")"
check "lane: other project's closed bead lane deleted" no "$(exists "$lf/PDONE.brief.md")"
check "lane: skip reason given" 1 "$(grep -c "^retention skip $lf/OPEN.last.md: lane OPEN claims open bead me-open.1$" "$work/apply.log")"
kill "$sleeper" 2>/dev/null; sleeper=""

# Transcript compression
if command -v zstd >/dev/null; then
  t="$work/projects"; mkdir -p "$t/p/s1/tool-results" "$t/p/memory"
  python3 - "$t/p/a.jsonl" <<'PY'
import json, sys, random
random.seed(1)
with open(sys.argv[1], 'w') as f:
    for i in range(20000):
        f.write(json.dumps({'type': 'assistant', 'i': i, 'text': 'tool call result ' * random.randint(1, 20)}) + '\n')
PY
  cp -f "$t/p/a.jsonl" "$work/a.orig"
  head -c 20000 /dev/zero | tr '\0' x > "$t/p/s1/tool-results/out.txt"
  head -c 20000 /dev/zero | tr '\0' m > "$t/p/memory/MEMORY.md"
  head -c 20000 /dev/zero > "$t/p/new.jsonl"
  head -c 20000 /dev/zero > "$t/p/open.jsonl"
  echo small > "$t/p/small.jsonl"
  for f in a.jsonl s1/tool-results/out.txt memory/MEMORY.md open.jsonl small.jsonl; do old 20 "$t/p/$f"; done
  exec 7<"$t/p/open.jsonl"
  mtime_before="$(stat -c %Y "$t/p/a.jsonl")"
  dry="$(python3 "$bin/compress-transcripts" 14 "$t")"
  check "compress dry run changes nothing" yes "$(exists "$t/p/a.jsonl")"
  check "compress dry run counts" "compress total 2 $(( $(stat -c %s "$t/p/a.jsonl") + 20000 )) 0 $t" "$(tail -1 <<<"$dry")"
  python3 "$bin/compress-transcripts" --apply 14 "$t" > "$work/compress.log"
  check "compressed jsonl" "no yes" "$(exists "$t/p/a.jsonl") $(exists "$t/p/a.jsonl.zst")"
  check "byte-identical after decompress" yes "$(zstd -dcq "$t/p/a.jsonl.zst" | cmp -s - "$work/a.orig" && echo yes || echo no)"
  check "zst keeps mtime" "$mtime_before" "$(stat -c %Y "$t/p/a.jsonl.zst")"
  orig=$(stat -c %s "$work/a.orig"); comp=$(stat -c %s "$t/p/a.jsonl.zst")
  check "ratio at least 4x" yes "$([ $((orig / comp)) -ge 4 ] && echo yes || echo no)"
  check "tool-results compressed" yes "$(exists "$t/p/s1/tool-results/out.txt.zst")"
  check "memory file untouched" "yes no" "$(exists "$t/p/memory/MEMORY.md") $(exists "$t/p/memory/MEMORY.md.zst")"
  check "new file untouched" yes "$(exists "$t/p/new.jsonl")"
  check "open file untouched" "yes no" "$(exists "$t/p/open.jsonl") $(exists "$t/p/open.jsonl.zst")"
  check "small file untouched" yes "$(exists "$t/p/small.jsonl")"
  check "no tmp left" 0 "$(find "$t" -name '*.tmp' | wc -l)"
  check "second run is a no-op" "compress total 0 0 0 $t" "$(python3 "$bin/compress-transcripts" --apply 14 "$t" | tail -1)"
  exec 7<&-
else
  echo "skip compression tests: zstd missing"
fi

bash "$bin/hygiene" bogus >/dev/null 2>&1
check "hygiene rejects unknown args" 2 "$?"
check "hygiene parses" 0 "$(bash -n "$bin/hygiene"; echo $?)"
# A dry run in an empty HOME: every step it calls exists (bin/worktree has no salvage-idle any more).
mkdir -p "$work/dry/home"
dry_err="$(HOME="$work/dry/home" ORCHESTRATE_WT_ROOT="$work/dry/root" bash "$bin/hygiene" --dry-run 2>&1 >/dev/null)"
check "hygiene --dry-run: exit 0, no errors" "0" "$?$dry_err"

[ "$failures" -eq 0 ] && echo "all hygiene tests passed" || { echo "$failures failed"; exit 1; }
