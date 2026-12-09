#!/usr/bin/env python3
"""Render a project map from its data.json, and the hub that links every map.

    render.py map <map dir>          writes index.html, artifact.html, state.json, publish.json
    render.py hub <.project-map dir> [--out index.html]

data.json is the one source of a map. The schema is in README.md beside this file.
Each render deletes proof media older than the proof life (30 days) and marks it expired,
so a map never ships stale screenshots.
"""
import datetime as dt
import html
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TEMPLATE = HERE / "template.html"
LIFE_DAYS = 30
STATUSES = {"done", "prog", "idle", "stuck"}


def today():
    return dt.datetime.now(dt.timezone.utc).date()


def expired(shot, life=LIFE_DAYS):
    if shot.get("expired"):
        return True
    captured = dt.date.fromisoformat(str(shot["captured"])[:10])
    return today() >= captured + dt.timedelta(days=life)


def fail(msg):
    sys.exit(f"render.py: {msg}")


TESTS_HINT = (
    "rewrite it with the current headline numbers only, as one short line (max 160 chars) "
    "or a list of 1 to 5 short bullets (max 110 chars each); never append old benchmark history"
)


def validate_tests(p):
    tests = (p.get("proof") or {}).get("tests")
    if tests is None:
        return
    pid = p["id"]
    if isinstance(tests, str):
        if len(tests.strip()) > 160:
            fail(f"part {pid} proof.tests is {len(tests.strip())} chars (max 160): {TESTS_HINT}")
        return
    if not isinstance(tests, list):
        fail(f"part {pid} proof.tests is a {type(tests).__name__}: use a string or a list of strings; {TESTS_HINT}")
    if not 1 <= len(tests) <= 5:
        fail(f"part {pid} proof.tests has {len(tests)} items (must be 1 to 5): {TESTS_HINT}")
    for idx, item in enumerate(tests):
        if not isinstance(item, str) or not item.strip():
            fail(f"part {pid} proof.tests[{idx}] must be a non-empty string")
        if len(item.strip()) > 110:
            fail(f"part {pid} proof.tests[{idx}] is {len(item.strip())} chars (max 110): {TESTS_HINT}")


def validate(d):
    for key in ("project", "updated_at", "milestones", "parts"):
        if key not in d:
            fail(f"data.json has no '{key}'")
    codes = {m["code"] for m in d["milestones"]}
    ids = set()
    for p in d["parts"]:
        for key in ("id", "m", "name", "status", "summary"):
            if key not in p:
                fail(f"part {p.get('id', '?')} has no '{key}'")
        if p["id"] in ids:
            fail(f"part id {p['id']} is used twice")
        ids.add(p["id"])
        if p["m"] not in codes:
            fail(f"part {p['id']} names milestone {p['m']}, which is not in milestones")
        if p["status"] not in STATUSES:
            fail(f"part {p['id']} has status {p['status']}; use one of {sorted(STATUSES)}")
        if p["status"] == "stuck" and not p.get("waiting_on"):
            fail(f"part {p['id']} is stuck but names nothing in waiting_on")
        if p.get("t") and p.get("d", 0) > p["t"]:
            fail(f"part {p['id']} has d > t")
        summary = str(p.get("summary") or "").strip()
        if len(summary) > 280:
            fail(
                f"part {p['id']} summary is {len(summary)} chars (max 280): "
                "rewrite as 1 to 2 short sentences of current state, never append a changelog diary; "
                "put short bullets in done_now and coming_next"
            )
        left = str(p.get("left") or "").strip()
        if len(left) > 180:
            fail(f"part {p['id']} left is {len(left)} chars (max 180): keep it to one short line")
        for list_key, max_items in (("done_now", 5), ("coming_next", 4)):
            items = p.get(list_key)
            if items is None:
                continue
            if not isinstance(items, list):
                fail(f"part {p['id']} {list_key} must be a list of short strings")
            if len(items) > max_items:
                fail(f"part {p['id']} {list_key} has {len(items)} items (max {max_items})")
            for idx, item in enumerate(items):
                text = str(item).strip()
                if len(text) > 110:
                    fail(f"part {p['id']} {list_key}[{idx}] is {len(text)} chars (max 110)")
        validate_tests(p)
    for c in d.get("needs_you", []):
        for key in ("id", "question", "options", "default"):
            if key not in c:
                fail(f"call {c.get('id', '?')} has no '{key}'")


def prune_media(map_dir, d, dry=False):
    """Delete expired proof files and mark them expired. Returns the removed paths."""
    life = d.get("proof_days", LIFE_DAYS)
    removed = []
    for p in d["parts"]:
        for s in (p.get("proof") or {}).get("shots", []):
            if s.get("expired"):
                continue
            if expired(s, life):
                f = map_dir / s["src"]
                if not dry and f.is_file():
                    f.unlink()
                removed.append(s["src"])
                if not dry:
                    s["expired"] = True
                    s.pop("bytes", None)
    return removed


def check_media(map_dir, d):
    for p in d["parts"]:
        for s in (p.get("proof") or {}).get("shots", []):
            if s.get("expired"):
                continue
            if "captured" not in s:
                fail(f"shot {s.get('src')} in part {p['id']} has no captured date")
            f = map_dir / s["src"]
            if not f.is_file():
                fail(f"shot {s['src']} in part {p['id']} is missing on disk")
            s["bytes"] = f.stat().st_size


def inline_md(text):
    """Render inline markdown (code, links, bold, italic) with strict HTML escaping."""
    tokens = []
    def stash(h):
        tokens.append(h)
        return f"\x00T{len(tokens) - 1}\x00"

    def repl_code(m):
        return stash(f"<code>{html.escape(m.group(1))}</code>")

    s = re.sub(r"`([^`]+)`", repl_code, text)

    def repl_link(m):
        label = html.escape(m.group(1))
        url = m.group(2).strip()
        if re.match(r"^https?://", url, re.I):
            return stash(f'<a href="{html.escape(url, quote=True)}" target="_blank" rel="noopener noreferrer">{label}</a>')
        return stash(f"<span>{label}</span>")

    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", repl_link, s)
    s = html.escape(s)
    s = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)
    s = re.sub(r"(?<!\*)\*([^*]+)\*(?!\*)", r"<em>\1</em>", s)
    for i, h in enumerate(tokens):
        s = s.replace(f"\x00T{i}\x00", h)
    return s


def md_to_html(md):
    """Minimal safe Markdown-to-HTML renderer for embedded project-map docs."""
    lines = md.replace("\r\n", "\n").split("\n")
    out = []
    i = 0
    n = len(lines)
    while i < n:
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        if line.strip().startswith("```"):
            buf = []
            i += 1
            while i < n and not lines[i].strip().startswith("```"):
                buf.append(lines[i])
                i += 1
            if i < n:
                i += 1
            out.append(f"<pre><code>{html.escape(chr(10).join(buf))}</code></pre>")
            continue
        m = re.match(r"^(#{1,4})\s+(.*)$", line)
        if m:
            lvl = min(4, len(m.group(1)))
            out.append(f"<h{lvl}>{inline_md(m.group(2).strip())}</h{lvl}>")
            i += 1
            continue
        if re.match(r"^\s*([-*_])\1\1+\s*$", line):
            out.append("<hr>")
            i += 1
            continue
        if line.lstrip().startswith(">"):
            q = []
            while i < n and lines[i].lstrip().startswith(">"):
                q.append(re.sub(r"^\s*>\s?", "", lines[i]))
                i += 1
            out.append(f"<blockquote><p>{inline_md(' '.join(x.strip() for x in q if x.strip()))}</p></blockquote>")
            continue
        if "|" in line and i + 1 < n and re.match(r"^\s*\|?[\s:|-]+\|[\s:|-]*$", lines[i + 1]):
            def split_row(r):
                r = r.strip()
                if r.startswith("|"):
                    r = r[1:]
                if r.endswith("|") and not r.endswith("\\|"):
                    r = r[:-1]
                cells, buf, in_code, esc = [], [], False, False
                for ch in r:
                    if esc:
                        buf.append(ch)
                        esc = False
                    elif ch == "\\" and not in_code:
                        esc = True
                    elif ch == "`":
                        in_code = not in_code
                        buf.append(ch)
                    elif ch == "|" and not in_code:
                        cells.append("".join(buf).strip())
                        buf = []
                    else:
                        buf.append(ch)
                if esc:
                    buf.append("\\")
                cells.append("".join(buf).strip())
                return cells
            head = split_row(line)
            i += 2
            rows = []
            while i < n and "|" in lines[i] and lines[i].strip():
                rows.append(split_row(lines[i]))
                i += 1
            th = "".join(f"<th>{inline_md(c)}</th>" for c in head)
            tb = "".join("<tr>" + "".join(f"<td>{inline_md(c)}</td>" for c in r) + "</tr>" for r in rows)
            out.append(f'<div class="doc-table"><table><thead><tr>{th}</tr></thead><tbody>{tb}</tbody></table></div>')
            continue
        if re.match(r"^\s*[-*+]\s+", line):
            items = []
            while i < n and re.match(r"^\s*[-*+]\s+", lines[i]):
                items.append(re.sub(r"^\s*[-*+]\s+", "", lines[i]).strip())
                i += 1
            out.append("<ul>" + "".join(f"<li>{inline_md(x)}</li>" for x in items) + "</ul>")
            continue
        if re.match(r"^\s*\d+\.\s+", line):
            items = []
            while i < n and re.match(r"^\s*\d+\.\s+", lines[i]):
                items.append(re.sub(r"^\s*\d+\.\s+", "", lines[i]).strip())
                i += 1
            out.append("<ol>" + "".join(f"<li>{inline_md(x)}</li>" for x in items) + "</ol>")
            continue
        p = []
        while i < n and lines[i].strip() and not re.match(r"^(#{1,4}\s|```|\s*[-*+]\s|\s*\d+\.\s|\s*>|\s*([-*_])\2\2+\s*$)", lines[i]):
            if "|" in lines[i] and i + 1 < n and re.match(r"^\s*\|?[\s:|-]+\|[\s:|-]*$", lines[i + 1]):
                break
            p.append(lines[i].strip())
            i += 1
        out.append(f"<p>{inline_md(' '.join(p))}</p>")
    return "\n".join(out)


def load_docs(map_dir, d):
    """Resolve optional data.json 'docs' entries into rendered HTML for embedding in the page."""
    raw_docs = d.get("docs") or []
    if not raw_docs:
        return []
    repo_root = map_dir.parent.parent if map_dir.parent.name == ".project-map" else map_dir.parent
    resolved = []
    for doc in raw_docs:
        entry = dict(doc)
        md = entry.pop("markdown", None)
        if md is None and entry.get("file"):
            rel = entry["file"]
            git_ref = entry.get("git_ref")
            if git_ref:
                res = subprocess.run(
                    ["git", "-C", str(repo_root), "show", f"{git_ref}:{rel}"],
                    capture_output=True, text=True
                )
                if res.returncode == 0:
                    md = res.stdout
            if md is None:
                p = Path(rel) if Path(rel).is_absolute() else (repo_root / rel)
                if p.is_file():
                    md = p.read_text()
                else:
                    fail(f"doc {entry.get('id', rel)} file not found: {rel}")
        if md is not None:
            entry["body_html"] = md_to_html(md)
        resolved.append(entry)
    return resolved


def page(d, inline=False, docs_resolved=None):
    data = dict(d, inline=inline)
    if docs_resolved is not None:
        data["docs"] = docs_resolved
    blob = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")
    title = d.get("page_title") or f"{d['project']} Map"
    return TEMPLATE.read_text().replace("__TITLE__", html.escape(title)).replace("__MAP_DATA__", blob)


def state_of(d, old):
    parts = d["parts"]
    nxt = next((m for m in d["milestones"] if not m.get("exit_met")), None)
    left = [p for p in parts if nxt and p["m"] == nxt["code"] and p["status"] != "done"]
    keep = {k: old[k] for k in ("artifact_url",) if k in old}
    return {
        **keep,
        "slug": d.get("slug"),
        "epic": d.get("epic"),
        "title": d.get("title") or d["project"],
        "project": d["project"],
        "updated_at": d["updated_at"],
        "artifact_url": d.get("artifact_url") or keep.get("artifact_url"),
        "artifact_slug": d.get("artifact_slug"),
        "commit": d.get("commit"),
        "next_milestone": f"{nxt['code']} {nxt['name']}" if nxt else None,
        "left_count": len(left),
        "next_step": d.get("claude_on"),
        "open_calls": [c["id"] for c in d.get("needs_you", [])],
        "parts": [
            {k: p.get(k) for k in ("id", "name", "m", "status", "d", "t", "waiting_on", "summary")}
            | {"proof": bool((p.get("proof") or {}).get("tests") or (p.get("proof") or {}).get("shots"))}
            for p in parts
        ],
    }


def render_map(map_dir):
    map_dir = Path(map_dir).resolve()
    data_file = map_dir / "data.json"
    if not data_file.is_file():
        fail(f"{data_file} does not exist")
    d = json.loads(data_file.read_text())
    validate(d)
    removed = prune_media(map_dir, d)
    check_media(map_dir, d)
    data_file.write_text(json.dumps(d, ensure_ascii=False, indent=2) + "\n")

    docs_resolved = load_docs(map_dir, d)
    (map_dir / "index.html").write_text(page(d, docs_resolved=docs_resolved))
    (map_dir / "artifact.html").write_text(page(d, inline=True, docs_resolved=docs_resolved))

    state_file = map_dir / "state.json"
    old = json.loads(state_file.read_text()) if state_file.is_file() else {}
    state_file.write_text(json.dumps(state_of(d, old), ensure_ascii=False, indent=2) + "\n")

    files = ["index.html"] + [
        s["src"] for p in d["parts"] for s in (p.get("proof") or {}).get("shots", []) if not s.get("expired")
    ]
    pub_file = map_dir / "publish.json"
    before = json.loads(pub_file.read_text()).get("files", []) if pub_file.is_file() else []
    remove = sorted((set(before) - set(files)) | set(removed))
    pub = {"files": files, "remove": remove, "map_dir": str(map_dir)}
    pub_file.write_text(json.dumps(pub, indent=2) + "\n")

    size = sum((map_dir / f).stat().st_size for f in files)
    print(f"rendered {map_dir}/index.html: {len(d['parts'])} parts, {len(files) - 1} media files, "
          f"{size / 1024:.0f} KB to publish, {len(remove)} to remove, {len(removed)} expired now")
    return pub


HUB_CSS_KEYS = ("--bg", "--surface", "--line", "--text", "--muted", "--accent", "--track", "--ok")


def render_hub(maps_dir, out_name="index.html"):
    maps_dir = Path(maps_dir).resolve()
    rows = []
    for state_file in sorted(maps_dir.glob("*/state.json")):
        s = json.loads(state_file.read_text())
        data_file = state_file.parent / "data.json"
        pct = None
        if data_file.is_file():
            d = json.loads(data_file.read_text())
            tot = sum(p.get("t", 0) for p in d["parts"])
            pct = round(100 * sum(p.get("d", 0) for p in d["parts"] if p.get("t")) / tot) if tot else None
        rows.append((s.get("updated_at") or "", state_file.parent.name, s, pct))
    rows.sort(reverse=True)
    items = "".join(
        f'<a class="row" href="{html.escape(slug)}/index.html"><span class="t">{html.escape(s.get("title") or slug)}'
        f'<small>{html.escape(s.get("epic") or "")}</small></span>'
        f'<span class="bar"><i style="width:{pct or 0}%"></i></span><span class="pct">{"" if pct is None else str(pct) + "%"}</span>'
        f'<span class="nx">{html.escape(s.get("next_step") or "")}</span>'
        f'<span class="up">{html.escape((s.get("updated_at") or "")[:16].replace("T", " "))}</span></a>'
        for _, slug, s, pct in rows
    ) or '<p class="empty">No maps yet.</p>'
    doc = f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Project Maps</title>
<link href="https://fonts.googleapis.com/css2?family=Instrument+Serif&family=Inter:wght@400;500;600&display=swap" rel="stylesheet">
<style>
:root{{--bg:#f3f2ee;--surface:#fff;--line:#dcd9d0;--text:#17171a;--muted:#67666e;--accent:#5b46c9;--track:#e3e1da}}
@media (prefers-color-scheme:dark){{:root{{--bg:#0b0b0d;--surface:#131316;--line:#25252b;--text:#ededf0;--muted:#9393a0;--accent:#b9a6ff;--track:#232329}}}}
*{{box-sizing:border-box}}html,body{{margin:0;background:var(--bg);color:var(--text)}}
body{{font:14px/1.5 Inter,system-ui,sans-serif}}main{{max-width:1100px;margin:0 auto;padding:40px 20px}}
h1{{font:400 48px/1 "Instrument Serif",Georgia,serif;margin:0 0 24px}}
.list{{background:var(--surface);border:1px solid var(--line);border-radius:16px;overflow:hidden}}
.row{{display:grid;grid-template-columns:minmax(0,1.4fr) 120px 44px minmax(0,2fr) 120px;gap:14px;align-items:center;padding:14px 18px;border-top:1px solid var(--line);color:inherit;text-decoration:none}}
.row:first-child{{border-top:0}}.row:hover{{background:var(--bg)}}
.t{{font-weight:600}}.t small{{display:block;font-weight:400;color:var(--muted);font-size:12px}}
.bar{{height:6px;background:var(--track);border-radius:99px;overflow:hidden}}.bar i{{display:block;height:100%;background:var(--accent)}}
.pct,.up{{color:var(--muted);font-size:12.5px}}.nx{{color:var(--muted);font-size:13px}}.empty{{color:var(--muted)}}
@media (max-width:700px){{.row{{grid-template-columns:1fr 60px}}.bar,.nx,.up{{display:none}}}}
</style></head><body><main><h1>Project maps</h1><div class="list">{items}</div></main></body></html>
"""
    (maps_dir / out_name).write_text(doc)
    print(f"hub: {maps_dir / out_name}, {len(rows)} maps")


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "map":
        render_map(sys.argv[2])
    elif len(sys.argv) >= 3 and sys.argv[1] == "hub":
        out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else "index.html"
        render_hub(sys.argv[2], out)
    else:
        sys.exit(__doc__)
