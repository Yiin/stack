#!/usr/bin/env bash
# Self-check for bin/ledger-stats: normalizes 11-col and 12-col rows, flags dominated tiers, and appends valid 11-col rows.
set -euo pipefail
bin="$(cd "$(dirname "$0")/../bin" && pwd)/ledger-stats"
chmod +x "$bin"
work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT

ledger="$work/routing-ledger.tsv"
today="$(date -u +%Y-%m-%d)"

cat > "$ledger" <<EOF
date	project	lane	role	harness	model	effort	attempt	outcome	cost	note
$today	web	L1	impl	agy	gemini-4-neon-high	-	1	pass	in=180k out=20k cr=8.0M turns=30 peak=190k relays=0	clean
$today	web	L2	impl	agy	gemini-4-neon	high	1	pass	in=200k out=22k cr=9.0M turns=32 peak=200k relays=0	clean
$today	api	L3	impl	sub	agy	gemini-4-neon-high	high	1	pass	in=190k out=18k cr=8.5M turns=28 peak=185k relays=0	shifted-12-col
$today	web	L4	impl	antigravity	gemini-4-neon-high	-	1	pass	in=170k out=19k cr=8.2M turns=29 peak=180k relays=0	t3
$today	web	L5	impl	agy	gemini-4-neon-high	-	1	pass	in=160k out=15k cr=7.8M turns=25 peak=175k relays=0	clean
$today	web	X1	impl	agy	gemini-4-neon-xhigh	-	1	pass	in=600k out=40k cr=14.0M turns=60 peak=270k relays=2	slow
$today	web	X2	impl	agy	gemini-4-neon-xhigh	-	1	fail	in=700k out=45k cr=15.0M turns=65 peak=275k relays=2	gate
$today	web	X3	impl	agy	gemini-4-neon	xhigh	1	pass	in=550k out=38k cr=13.5M turns=58 peak=260k relays=2	ok
$today	web	X4	impl	agy	gemini-4-neon-xhigh	-	1	stopped	in=650k out=42k cr=14.5M turns=62 peak=272k relays=2	429
$today	web	X5	impl	agy	gemini-4-neon-xhigh	-	1	pass	in=580k out=39k cr=13.0M turns=55 peak=255k relays=1	ok
EOF

python3 "$bin" --ledger "$ledger" --append \
  --project web --lane L6 --role impl --harness agy --model gemini-4-neon-high \
  --outcome pass --cost "in=150k out=16k cr=8.1M turns=24 peak=170k relays=0" --note "appended"

last_cols="$(tail -n 1 "$ledger" | awk -F'\t' '{print NF}')"
[ "$last_cols" = 11 ] || { echo "FAIL: expected 11 columns, got $last_cols"; exit 1; }
echo "ok   append writes strict 11-column TSV with split model/effort"

out="$(python3 "$bin" --ledger "$ledger" --days 7)"
echo "$out" | grep -q "agy:gemini-4-neon:high | 6 | 100.0%" || { echo "FAIL: merged neon:high stats missing: $out"; exit 1; }
echo "ok   normalizes 11-col, 12-col, antigravity->agy, and model-suffix rows"

echo "$out" | grep -q "WARN dominated: agy:gemini-4-neon:xhigh" || { echo "FAIL: dominated warning missing: $out"; exit 1; }
echo "ok   flags dominated xhigh tier automatically"

echo "$out" | grep -q "WARN high-relays: agy:gemini-4-neon:xhigh" || { echo "FAIL: high-relays warning missing: $out"; exit 1; }
echo "ok   flags high relay average automatically"

# Default paths: append goes to routing-ledger.<host>.tsv; stats read the base file
# plus every per-host file and skip sync-conflict copies.
home="$work/home"
mkdir -p "$home"
cp -f "$ledger" "$home/routing-ledger.tsv"
host="$(python3 -c 'import socket; print(socket.gethostname().split(".")[0])')"
ORCHESTRATE_HOME="$home" python3 "$bin" --append \
  --project web --lane H1 --role impl --harness agy --model gemini-4-neon-high \
  --outcome pass --cost "in=150k out=16k cr=8.1M turns=24 peak=170k relays=0" --note "host"
[ -f "$home/routing-ledger.$host.tsv" ] || { echo "FAIL: no per-host ledger routing-ledger.$host.tsv"; exit 1; }
[ "$(grep -c 'H1' "$home/routing-ledger.tsv" || true)" = 0 ] || { echo "FAIL: append touched the shared base ledger"; exit 1; }
echo "ok   default append writes routing-ledger.<host>.tsv, not the shared file"

printf '%s\tweb\tC1\timpl\tagy\tgemini-4-neon\thigh\t1\tfail\t-\tconflict\n' "$today" \
  > "$home/routing-ledger.sync-conflict-20260101-000000-ABCDEFG.tsv"
out="$(ORCHESTRATE_HOME="$home" python3 "$bin" --days 7)"
echo "$out" | grep -q "agy:gemini-4-neon:high | 7 | 100.0%" || { echo "FAIL: base + host rows not merged, or conflict copy read: $out"; exit 1; }
echo "ok   stats merge base and per-host ledgers and skip sync-conflict copies"
