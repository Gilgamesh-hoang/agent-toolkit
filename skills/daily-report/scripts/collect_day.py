#!/usr/bin/env python3
"""Thu thap toan bo hoat dong Claude Code + git trong MOT ngay, xuat ra JSON.

Quet ~/.claude/projects/*/*.jsonl (moi file = 1 session), loc cac ban ghi co
timestamp roi vao ngay chi dinh (theo gio dia phuong, khong phai UTC), gom nhom
theo project roi theo session. Sau do chay `git log` tren tung repo tim duoc.

Script chi TRICH XUAT du kien, khong dien giai. Viec dien giai de cho model.

Usage:
    python3 collect_day.py                        # hom nay
    python3 collect_day.py --date 2026-07-15
    python3 collect_day.py --date yesterday
    python3 collect_day.py --out /tmp/day.json
"""

import argparse
import json
import os
import subprocess
import sys
from collections import defaultdict
from datetime import date, datetime, timedelta
from pathlib import Path

MAX_PROMPT_CHARS = 400
MAX_PROMPTS_PER_SESSION = 60
MAX_FILES_LISTED = 50
MAX_COMMANDS_LISTED = 30

EDIT_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit", "str_replace", "create_file"}
READ_TOOLS = {"Read", "view", "Glob", "Grep"}
RESEARCH_TOOLS = {"WebFetch", "WebSearch"}
NOISE_TOOLS = {"TodoWrite", "TodoRead"}
SUBAGENT_TOOLS = {"Task", "Agent"}

# Gia USD / 1 trieu token (input, output) — theo bang gia Anthropic first-party.
# Khop theo prefix vi model id trong transcript co the co hau to ngay.
PRICES = [
    ("claude-fable-5-1", 10.0, 50.0),
    ("claude-mythos-5-1", 10.0, 50.0),
    ("claude-fable-5", 10.0, 50.0),
    ("claude-mythos-5", 10.0, 50.0),
    ("claude-opus-5", 5.0, 25.0),
    ("claude-opus-4-8", 5.0, 25.0),
    ("claude-opus-4-7", 5.0, 25.0),
    ("claude-opus-4-6", 5.0, 25.0),
    ("claude-sonnet-5", 2.0, 10.0),
    ("claude-sonnet-4-6", 3.0, 15.0),
    ("claude-haiku-4-5", 1.0, 5.0),
]
# Fast mode (Opus 5 / 4.8) chay cung model nhung tinh gia cao hon.
FAST_PRICES = {"claude-opus-5": (10.0, 50.0), "claude-opus-4-8": (10.0, 50.0)}
CACHE_WRITE_5M = 1.25   # x gia input
CACHE_WRITE_1H = 2.0
CACHE_READ = 0.1
CACHE_READ_FABLE_5_1 = 0.025


def price_of(model, speed):
    """(input, output) USD/MTok cho model; None neu khong co trong bang gia."""
    if not model:
        return None
    for prefix, pin, pout in PRICES:
        if model.startswith(prefix):
            if speed == "fast" and prefix in FAST_PRICES:
                return FAST_PRICES[prefix]
            return (pin, pout)
    return None


def split_usage(u):
    """usage dict -> (input, cache_write_5m, cache_write_1h, cache_read, output)."""
    cw = u.get("cache_creation")
    if isinstance(cw, dict):
        w5 = int(cw.get("ephemeral_5m_input_tokens") or 0)
        w1 = int(cw.get("ephemeral_1h_input_tokens") or 0)
    else:
        # Khong co breakdown: tinh het theo gia write 5 phut.
        w5, w1 = int(u.get("cache_creation_input_tokens") or 0), 0
    return (
        int(u.get("input_tokens") or 0),
        w5,
        w1,
        int(u.get("cache_read_input_tokens") or 0),
        int(u.get("output_tokens") or 0),
    )


def cost_of(model, speed, inp, w5, w1, cr, out):
    """USD cho mot luot goi; None neu model khong co gia."""
    price = price_of(model, speed)
    if price is None:
        return None
    pin, pout = price
    read_mult = CACHE_READ_FABLE_5_1 if model.startswith("claude-fable-5-1") else CACHE_READ
    return (
        inp * pin
        + w5 * pin * CACHE_WRITE_5M
        + w1 * pin * CACHE_WRITE_1H
        + cr * pin * read_mult
        + out * pout
    ) / 1_000_000


def blank_usage():
    return {"requests": 0, "input": 0, "cache_write": 0, "cache_read": 0,
            "output": 0, "cost_usd": 0.0, "priced": True}


# ---------------------------------------------------------------- helpers

def parse_ts(raw):
    """ISO timestamp (thuong la UTC voi hau to Z) -> datetime theo gio dia phuong."""
    if not isinstance(raw, str) or not raw:
        return None
    try:
        dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    except ValueError:
        return None
    if dt.tzinfo is None:
        return None
    return dt.astimezone()


def resolve_date(token):
    if not token or token == "today":
        return date.today()
    if token == "yesterday":
        return date.today() - timedelta(days=1)
    return date.fromisoformat(token)


def blocks_of(message):
    """Chuan hoa message.content thanh list cac block dict."""
    if not isinstance(message, dict):
        return []
    content = message.get("content")
    if isinstance(content, str):
        return [{"type": "text", "text": content}]
    if isinstance(content, list):
        return [b for b in content if isinstance(b, dict)]
    return []


def clip(text, limit=MAX_PROMPT_CHARS):
    text = " ".join(str(text).split())
    return text if len(text) <= limit else text[: limit - 1] + "\u2026"


def run(cmd, cwd=None):
    """Chay lenh, tra ve stdout hoac None neu that bai."""
    try:
        r = subprocess.run(
            cmd, cwd=cwd, capture_output=True, text=True, timeout=30, check=False
        )
    except (subprocess.TimeoutExpired, OSError):
        return None
    return r.stdout if r.returncode == 0 else None


# ---------------------------------------------------------------- sessions

def new_session(session_id, cwd):
    return {
        "session_id": session_id,
        "cwd": cwd,
        "branches": set(),
        "first": None,
        "last": None,
        "prompts": [],
        "prompts_truncated": 0,
        "files_edited": set(),
        "files_read": set(),
        "commands": [],
        "commands_truncated": 0,
        "tool_counts": defaultdict(int),
        "subagents": 0,
        "researched": 0,
        "usage": defaultdict(blank_usage),
    }


def ingest_line(rec, sessions, target, seen_requests):
    ts = parse_ts(rec.get("timestamp"))
    if ts is None or ts.date() != target:
        return

    cwd = rec.get("cwd")
    if not cwd:
        return
    sid = rec.get("sessionId") or "unknown"
    key = (cwd, sid)
    s = sessions.get(key)
    if s is None:
        s = sessions[key] = new_session(sid, cwd)

    if s["first"] is None or ts < s["first"]:
        s["first"] = ts
    if s["last"] is None or ts > s["last"]:
        s["last"] = ts
    if rec.get("gitBranch"):
        s["branches"].add(rec["gitBranch"])

    rtype = rec.get("type")
    msg = rec.get("message")

    if rtype == "user" and not rec.get("isMeta") and not rec.get("isSidechain"):
        for b in blocks_of(msg):
            # tool_result = ket qua tra ve, khong phai loi nguoi dung go
            if b.get("type") != "text":
                continue
            text = b.get("text", "").strip()
            if not text or text.startswith("<"):
                continue
            if len(s["prompts"]) < MAX_PROMPTS_PER_SESSION:
                s["prompts"].append(clip(text))
            else:
                s["prompts_truncated"] += 1

    elif rtype == "assistant":
        usage = msg.get("usage") if isinstance(msg, dict) else None
        if isinstance(usage, dict):
            # Session resume ghi lai lich su -> cung mot luot goi xuat hien o
            # nhieu file transcript. Khong dedup thi chi phi doi len nhieu lan.
            req_id = rec.get("requestId") or msg.get("id")
            if req_id is None or req_id not in seen_requests:
                if req_id is not None:
                    seen_requests.add(req_id)
                model = msg.get("model") or "unknown"
                inp, w5, w1, cr, out = split_usage(usage)
                cost = cost_of(model, usage.get("speed"), inp, w5, w1, cr, out)
                bucket = s["usage"][model]
                bucket["requests"] += 1
                bucket["input"] += inp
                bucket["cache_write"] += w5 + w1
                bucket["cache_read"] += cr
                bucket["output"] += out
                if cost is None:
                    bucket["priced"] = False
                else:
                    bucket["cost_usd"] += cost

        for b in blocks_of(msg):
            if b.get("type") != "tool_use":
                continue
            name = b.get("name") or "?"
            if name in NOISE_TOOLS:
                continue
            s["tool_counts"][name] += 1
            inp = b.get("input") if isinstance(b.get("input"), dict) else {}

            if name in EDIT_TOOLS:
                path = inp.get("file_path") or inp.get("path") or inp.get("notebook_path")
                if path:
                    s["files_edited"].add(str(path))
            elif name in READ_TOOLS:
                path = inp.get("file_path") or inp.get("path") or inp.get("pattern")
                if path:
                    s["files_read"].add(str(path))
            elif name == "Bash":
                cmd = inp.get("command")
                if cmd:
                    if len(s["commands"]) < MAX_COMMANDS_LISTED:
                        s["commands"].append(clip(cmd, 200))
                    else:
                        s["commands_truncated"] += 1
            elif name in SUBAGENT_TOOLS:
                s["subagents"] += 1
            elif name in RESEARCH_TOOLS:
                s["researched"] += 1


def scan_sessions(projects_dir, target):
    sessions = {}
    seen_requests = set()
    files_seen = 0
    if not projects_dir.is_dir():
        return sessions, files_seen

    # Subagent transcripts live one level deeper and carry the parent's sessionId.
    transcripts = sorted(projects_dir.glob("*/*.jsonl")) + sorted(
        projects_dir.glob("*/*/subagents/*.jsonl")
    )
    for jf in transcripts:
        # Bo qua file khong duoc dong toi gan ngay can bao cao
        try:
            mtime = datetime.fromtimestamp(jf.stat().st_mtime).date()
        except OSError:
            continue
        if mtime < target:
            continue

        files_seen += 1
        try:
            with jf.open("r", encoding="utf-8", errors="replace") as fh:
                for line in fh:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        rec = json.loads(line)
                    except json.JSONDecodeError:
                        continue
                    if isinstance(rec, dict):
                        ingest_line(rec, sessions, target, seen_requests)
        except OSError:
            continue

    return sessions, files_seen


def finalize_session(s):
    return {
        "session_id": s["session_id"][:8],
        "start": s["first"].strftime("%H:%M") if s["first"] else None,
        "end": s["last"].strftime("%H:%M") if s["last"] else None,
        "duration_min": (
            round((s["last"] - s["first"]).total_seconds() / 60)
            if s["first"] and s["last"]
            else 0
        ),
        "branches": sorted(s["branches"]),
        "prompts": s["prompts"],
        "prompts_truncated": s["prompts_truncated"],
        "files_edited": sorted(s["files_edited"])[:MAX_FILES_LISTED],
        "files_edited_count": len(s["files_edited"]),
        "files_read_count": len(s["files_read"]),
        "commands": s["commands"],
        "commands_truncated": s["commands_truncated"],
        "tool_counts": dict(sorted(s["tool_counts"].items(), key=lambda x: -x[1])),
        "subagents": s["subagents"],
        "researched": s["researched"],
        "usage_by_model": {
            m: {k: (round(v, 4) if k == "cost_usd" else v) for k, v in u.items()}
            for m, u in sorted(s["usage"].items(), key=lambda x: -x[1]["output"])
        },
    }


# ---------------------------------------------------------------- merge

def merge_sessions(parts):
    """Gop cac entry cung session_id (session `cd` qua nhieu thu muc) thanh mot."""
    parts = sorted(parts, key=lambda x: x["first"])
    m = new_session(parts[0]["session_id"], parts[0]["cwd"])
    for s in parts:
        m["first"] = min(m["first"], s["first"]) if m["first"] else s["first"]
        m["last"] = max(m["last"], s["last"]) if m["last"] else s["last"]
        m["branches"] |= s["branches"]
        m["files_edited"] |= s["files_edited"]
        m["files_read"] |= s["files_read"]
        m["subagents"] += s["subagents"]
        m["researched"] += s["researched"]
        m["prompts_truncated"] += s["prompts_truncated"]
        m["commands_truncated"] += s["commands_truncated"]
        for name, n in s["tool_counts"].items():
            m["tool_counts"][name] += n
        for model, u in s["usage"].items():
            agg = m["usage"][model]
            for k in ("requests", "input", "cache_write", "cache_read", "output", "cost_usd"):
                agg[k] += u[k]
            agg["priced"] = agg["priced"] and u["priced"]
        for text in s["prompts"]:
            if len(m["prompts"]) < MAX_PROMPTS_PER_SESSION:
                m["prompts"].append(text)
            else:
                m["prompts_truncated"] += 1
        for cmd in s["commands"]:
            if len(m["commands"]) < MAX_COMMANDS_LISTED:
                m["commands"].append(cmd)
            else:
                m["commands_truncated"] += 1
    return m


def union_minutes(intervals):
    """Tong thoi gian cua hop cac khoang [start, end] — cac session chay song song khong cong don."""
    total = timedelta()
    cur_start = cur_end = None
    for a, b in sorted(intervals):
        if cur_end is None or a > cur_end:
            if cur_end is not None:
                total += cur_end - cur_start
            cur_start, cur_end = a, b
        elif b > cur_end:
            cur_end = b
    if cur_end is not None:
        total += cur_end - cur_start
    return round(total.total_seconds() / 60)


# ---------------------------------------------------------------- git

def repo_identity(cwd, cache):
    """(common_dir, toplevel, name) — moi worktree cua mot repo dung chung common_dir."""
    if cwd in cache:
        return cache[cwd]
    ident = None
    # cwd co the da bi xoa (build dir, worktree da go) -> leo len thu muc cha con ton tai.
    probe = Path(cwd)
    while not probe.is_dir() and probe != probe.parent:
        probe = probe.parent
    if probe.is_dir() and str(probe) != "/":
        out = run(["git", "rev-parse", "--show-toplevel", "--git-common-dir"], cwd=str(probe))
        lines = out.strip().split("\n") if out else []
        if len(lines) == 2:
            top = os.path.realpath(os.path.join(probe, lines[0]))
            common = os.path.realpath(os.path.join(probe, lines[1]))
            name = Path(common).parent.name if Path(common).name == ".git" else Path(top).name
            ident = (common, top, name)
    cache[cwd] = ident
    return ident


def git_commits(common_dir, target):
    """Commit cua nguoi dung co NGAY TAC GIA = target, khu trung theo (gio tac gia, subject)."""
    base = ["git", "--git-dir", common_dir]
    email = run(base + ["config", "user.email"])
    email = email.strip() if email else None

    # --since loc theo ngay commit (>= ngay tac gia), nen khong dat --until; loc lai theo ngay tac gia.
    cmd = base + [
        "log", "--all", "--no-merges",
        f"--since={target.isoformat()} 00:00:00",
        "--pretty=format:\x1e%h\x1f%aI\x1f%an\x1f%s",
        "--numstat",
    ]
    if email:
        cmd.insert(len(base) + 1, f"--author={email}")

    out = run(cmd)
    if not out:
        return []

    commits, seen = [], set()
    for chunk in out.split("\x1e"):
        chunk = chunk.strip("\n")
        if not chunk:
            continue
        lines = chunk.split("\n")
        parts = lines[0].split("\x1f")
        if len(parts) < 4:
            continue
        h, iso, author, subject = parts[0], parts[1], parts[2], parts[3]
        ts = parse_ts(iso)
        if ts is None or ts.date() != target or (iso, subject) in seen:
            continue
        seen.add((iso, subject))
        add = dele = files = 0
        for ln in lines[1:]:
            cols = ln.split("\t")
            if len(cols) != 3:
                continue
            files += 1
            if cols[0].isdigit():
                add += int(cols[0])
            if cols[1].isdigit():
                dele += int(cols[1])
        commits.append({
            "hash": h,
            "time": ts.strftime("%H:%M"),
            "author": author,
            "subject": subject,
            "files": files,
            "additions": add,
            "deletions": dele,
        })
    commits.sort(key=lambda c: c["time"])
    return commits


def git_uncommitted(toplevels):
    """Trang thai working tree HIEN TAI — chi co nghia khi bao cao cho hom nay."""
    lines = []
    for top in sorted(toplevels):
        if not Path(top).is_dir():
            continue
        out = run(["git", "status", "--porcelain"], cwd=top)
        if not out:
            continue
        prefix = f"[{Path(top).name}] " if len(toplevels) > 1 else ""
        lines += [prefix + ln.strip() for ln in out.strip().split("\n") if ln.strip()]
    return lines[:MAX_FILES_LISTED]


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--date", default="today",
                    help="YYYY-MM-DD | today | yesterday (mac dinh: today)")
    ap.add_argument("--projects-dir", default=str(Path.home() / ".claude" / "projects"))
    ap.add_argument("--out", help="Ghi JSON ra file thay vi stdout")
    ap.add_argument("--no-git", action="store_true", help="Bo qua phan git")
    args = ap.parse_args()

    try:
        target = resolve_date(args.date)
    except ValueError:
        print(f"Ngay khong hop le: {args.date}", file=sys.stderr)
        return 2

    projects_dir = Path(args.projects_dir).expanduser()
    sessions, files_seen = scan_sessions(projects_dir, target)

    # Mot repo = mot project, bat ke session dung o thu muc con hay o worktree nao.
    ident_cache = {}
    groups = {}
    for (cwd, _sid), s in sessions.items():
        ident = None if args.no_git else repo_identity(cwd, ident_cache)
        key = ident[0] if ident else cwd
        g = groups.setdefault(key, {"ident": ident, "cwd": cwd, "cwds": set(), "raw": []})
        g["cwds"].add(cwd)
        g["raw"].append(s)

    is_today = target == date.today()
    projects = []
    for key, g in groups.items():
        by_sid = defaultdict(list)
        for s in g["raw"]:
            by_sid[s["session_id"]].append(s)
        merged = sorted((merge_sessions(v) for v in by_sid.values()), key=lambda s: s["first"])
        ident = g["ident"]
        entry = {
            "cwd": merged[0]["cwd"],
            "cwds": sorted(g["cwds"])[:10],
            "name": ident[2] if ident else (Path(g["cwd"]).name or g["cwd"]),
            "sessions": [finalize_session(s) for s in merged],
            "commits": [],
            "uncommitted": [],
            "git_repo": ident[0] if ident else None,
            "_merged": merged,
        }
        if ident:
            entry["commits"] = git_commits(ident[0], target)
            if is_today:
                tops = {repo_identity(c, ident_cache)[1] for c in g["cwds"]
                        if repo_identity(c, ident_cache)}
                entry["uncommitted"] = git_uncommitted(tops)
        projects.append(entry)

    projects.sort(key=lambda p: p["sessions"][0]["start"] or "")

    all_merged = [s for p in projects for s in p["_merged"]]
    for p in projects:
        del p["_merged"]
    total_sessions = len({s["session_id"] for s in all_merged})
    total_edits = len({f for s in all_merged for f in s["files_edited"]})
    total_commits = sum(len(p["commits"]) for p in projects)
    active_min = union_minutes([(s["first"], s["last"]) for s in all_merged])

    by_model = {}
    unpriced = set()
    for proj in projects:
        for sess in proj["sessions"]:
            for model, u in sess["usage_by_model"].items():
                agg = by_model.setdefault(model, blank_usage())
                for k in ("requests", "input", "cache_write", "cache_read", "output"):
                    agg[k] += u[k]
                agg["cost_usd"] += u["cost_usd"]
                if not u["priced"]:
                    agg["priced"] = False
                    unpriced.add(model)
    for model, agg in by_model.items():
        agg["total_tokens"] = agg["input"] + agg["cache_write"] + agg["cache_read"] + agg["output"]
        agg["cost_usd"] = round(agg["cost_usd"], 4)
    by_model = dict(sorted(by_model.items(), key=lambda x: -x[1]["cost_usd"]))

    tokens = {
        "input": sum(u["input"] for u in by_model.values()),
        "cache_write": sum(u["cache_write"] for u in by_model.values()),
        "cache_read": sum(u["cache_read"] for u in by_model.values()),
        "output": sum(u["output"] for u in by_model.values()),
        "requests": sum(u["requests"] for u in by_model.values()),
        "cost_usd": round(sum(u["cost_usd"] for u in by_model.values()), 2),
        "unpriced_models": sorted(unpriced),
        "by_model": by_model,
    }
    tokens["total"] = (tokens["input"] + tokens["cache_write"]
                       + tokens["cache_read"] + tokens["output"])

    result = {
        "date": target.isoformat(),
        "weekday": target.strftime("%A"),
        "timezone": datetime.now().astimezone().strftime("%Z%z"),
        "generated_at": datetime.now().astimezone().isoformat(timespec="seconds"),
        "transcripts_scanned": files_seen,
        "uncommitted_is_current": is_today,
        "totals": {
            "projects": len(projects),
            "sessions": total_sessions,
            "files_edited": total_edits,
            "commits": total_commits,
            "active_minutes": active_min,
            "tokens": tokens["total"],
            "cost_usd": tokens["cost_usd"],
        },
        "usage": tokens,
        "projects": projects,
    }

    payload = json.dumps(result, ensure_ascii=False, indent=2)
    if args.out:
        Path(args.out).expanduser().write_text(payload, encoding="utf-8")
        print(f"Da ghi {args.out} \u2014 {len(projects)} project, "
              f"{total_sessions} session, {total_commits} commit, "
              f"{tokens['total']:,} token, ~${tokens['cost_usd']:.2f}.")
    else:
        print(payload)
    return 0


if __name__ == "__main__":
    sys.exit(main())
