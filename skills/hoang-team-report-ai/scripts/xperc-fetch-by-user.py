#!/usr/bin/env python3
"""Tai Daily Report cua MOT SO USER cu the trong MOT NGAY tu channel report tren xperc chat.

Usage:  xperc-fetch-by-user.py <id1,id2,...> [DATE]     # DATE = YYYY-MM-DD, mac dinh HOM QUA

Doc token tu bien moi truong XPERC_CHAT_TOKEN. Loc theo author.id + ngay, tai file .md ve
thu muc tam, in manifest. Nguoi goi co trach nhiem xoa thu muc do sau khi dung xong.
"""
import json, os, sys, re, subprocess, tempfile
from datetime import datetime, timedelta, timezone

THREAD_ID = "6a8ebf15caa46e3c3d2fd436"
BASE = "https://gw.xperc.com/chat"
SIZE = 50
MAX_PAGES = 40

token = os.environ.get("XPERC_CHAT_TOKEN", "").strip()
if not token:
    sys.exit("XPERC_CHAT_TOKEN chua duoc set. Export token roi chay lai.")

if len(sys.argv) < 2:
    sys.exit("Thieu danh sach user id. Vi du: xperc-fetch-by-user.py 5456,5458,5690 2026-09-03")

want_ids = {s.strip() for s in sys.argv[1].split(",") if s.strip()}
if not want_ids:
    sys.exit("Danh sach user id rong.")


def local_tz():
    return datetime.now().astimezone().tzinfo


def parse_day(argv):
    tz = local_tz()
    day = (datetime.strptime(argv[0], "%Y-%m-%d").date() if argv
           else (datetime.now(tz).date() - timedelta(days=1)))  # mac dinh hom qua
    lo = datetime.combine(day, datetime.min.time(), tz).astimezone(timezone.utc)
    hi = datetime.combine(day, datetime.max.time(), tz).astimezone(timezone.utc)
    return day, lo, hi


def get(url):
    proc = subprocess.run(
        ["curl", "-sS", "--fail-with-body", "-w", "\n%{http_code}", "--max-time", "60",
         "-H", "accept: application/json, text/plain, */*",
         "-H", f"authorization: Bearer {token}",
         "-H", "origin: https://syrix.ai",
         "-H", "referer: https://syrix.ai/",
         url],
        capture_output=True)
    if proc.returncode not in (0, 22):
        sys.exit(f"curl loi khi goi {url.split('?')[0]}: {proc.stderr.decode(errors='replace').strip()}")
    body, _, code = proc.stdout.rpartition(b"\n")
    code = code.decode().strip()
    if code in ("401", "403"):
        sys.exit(f"HTTP {code} — token het han hoac khong co quyen doc thread. "
                 "Cap nhat XPERC_CHAT_TOKEN roi chay lai.")
    if not code.startswith("2"):
        sys.exit(f"HTTP {code} khi goi {url.split('?')[0]}")
    return json.loads(body)


def download(url):
    proc = subprocess.run(
        ["curl", "-sS", "--fail-with-body", "-w", "\n%{http_code}", "--max-time", "120", url],
        capture_output=True)
    body, _, code = proc.stdout.rpartition(b"\n")
    code = code.decode().strip()
    if not code.startswith("2"):
        sys.exit(f"HTTP {code} khi tai file dinh kem — chay lai command tu dau.")
    return body


def iso(ts):
    return datetime.fromisoformat(ts.replace("Z", "+00:00"))


def author_id(m):
    a = m.get("author") or {}
    for k in ("id", "userId", "_id"):  # phong ho API dat ten khac nhau
        if a.get(k) is not None:
            return str(a[k])
    return None


def main():
    day, lo, hi = parse_day(sys.argv[2:])
    picked, page = [], 0

    # Thread tra ASC (cu -> moi), nen quet het cac trang thay vi dung som theo moc thoi gian.
    while page < MAX_PAGES:
        data = get(f"{BASE}/message/thread/{THREAD_ID}?page={page}&size={SIZE}")
        rows = data.get("content", [])
        if not rows:
            break
        for m in rows:
            created = iso(m["createdAt"])
            if not (lo <= created <= hi):
                continue
            if author_id(m) not in want_ids:
                continue
            mds = [a for a in (m.get("attachments") or []) if a.get("name", "").endswith(".md")]
            text = (m.get("rawContent") or m.get("content") or "").strip()
            if mds or text:
                picked.append((m, created, mds, text))
        if data.get("last"):
            break
        page += 1

    if not picked:
        print(f"NGAY: {day}\nKhong tim thay report cua user {sorted(want_ids)} trong ngay nay.")
        return

    outdir = tempfile.mkdtemp(prefix="xperc-userreport-")
    print(f"NGAY: {day}")
    print(f"THUMUC: {outdir}")
    print(f"SO REPORT: {len(picked)}\n")

    for m, created, mds, text in sorted(picked, key=lambda x: x[1]):
        a = m.get("author") or {}
        author = a.get("name", "unknown")
        aid = author_id(m)
        if mds:
            for att in mds:
                day_name = re.sub(r"\.md$", "", att["name"])
                safe = re.sub(r"[^A-Za-z0-9._-]", "_", f"{aid}__{author}__{day_name}")
                path = os.path.join(outdir, safe + ".md")
                with open(path, "wb") as f:
                    f.write(download(att["fullUrl"]))
                print(f"{created.astimezone(local_tz()):%Y-%m-%d %H:%M} | id={aid} | {author} | {os.path.basename(path)}")
        else:
            safe = re.sub(r"[^A-Za-z0-9._-]", "_", f"{aid}__{author}__inline")
            path = os.path.join(outdir, safe + ".md")
            with open(path, "w") as f:
                f.write(text)
            print(f"{created.astimezone(local_tz()):%Y-%m-%d %H:%M} | id={aid} | {author} | {os.path.basename(path)} (text)")


if __name__ == "__main__":
    main()
