#!/usr/bin/env python3
"""Tai Daily Report (.md dinh kem) tu channel report tren xperc chat ve mot thu muc tam.

Usage:  xperc-fetch-reports.py [START_DATE END_DATE]      # YYYY-MM-DD, gio dia phuong
        xperc-fetch-reports.py                            # thu 2 -> thu 6 tuan hien tai

Doc token tu bien moi truong XPERC_CHAT_TOKEN. In ra manifest + duong dan thu muc tam;
nguoi goi co trach nhiem xoa thu muc do sau khi dung xong.
"""
import json, os, sys, re, subprocess, tempfile
from datetime import datetime, timedelta, timezone

THREAD_ID = "6a8ebf15caa46e3c3d2fd436"
BASE = "https://gw.xperc.com/chat"
SIZE = 50
MAX_PAGES = 40  # chan vong lap vo han neu API doi hanh vi

token = os.environ.get("XPERC_CHAT_TOKEN", "").strip()
if not token:
    sys.exit("XPERC_CHAT_TOKEN chua duoc set. Export token roi chay lai.")


def local_tz():
    return datetime.now().astimezone().tzinfo


def parse_range(argv):
    tz = local_tz()
    if len(argv) >= 2:
        start = datetime.strptime(argv[0], "%Y-%m-%d").date()
        end = datetime.strptime(argv[1], "%Y-%m-%d").date()
    else:
        anchor = datetime.strptime(argv[0], "%Y-%m-%d").date() if argv else datetime.now(tz).date()
        start = anchor - timedelta(days=anchor.weekday())  # thu 2 cua tuan chua anchor
        end = start + timedelta(days=4)                    # thu 6
    if end < start:
        sys.exit(f"Ngay ket thuc ({end}) truoc ngay bat dau ({start}).")
    lo = datetime.combine(start, datetime.min.time(), tz).astimezone(timezone.utc)
    hi = datetime.combine(end, datetime.max.time(), tz).astimezone(timezone.utc)
    return start, end, lo, hi


def get(url, as_json=True):
    """Di qua curl chu khong phai urllib: ban Python tu python.org khong kem CA bundle nen
    urllib chet SSL, trong khi curl cua macOS dung keychain va da chay duoc voi API nay."""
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
    return json.loads(body) if as_json else body


def download(url):
    """Tai file dinh kem. KHONG gui header Authorization: fullUrl da la presigned SigV4,
    S3 tra 400 neu nhan ca chu ky trong query lan Authorization header."""
    proc = subprocess.run(
        ["curl", "-sS", "--fail-with-body", "-w", "\n%{http_code}", "--max-time", "120", url],
        capture_output=True)
    body, _, code = proc.stdout.rpartition(b"\n")
    code = code.decode().strip()
    if not code.startswith("2"):
        sys.exit(f"HTTP {code} khi tai file dinh kem. Chu ky presigned song 24h va duoc ky lai "
                 "moi lan goi API — chay lai command tu dau.")
    return body


def iso(ts):
    return datetime.fromisoformat(ts.replace("Z", "+00:00"))


def main():
    start, end, lo, hi = parse_range(sys.argv[1:])
    picked, page, stop = [], 0, False

    while not stop and page < MAX_PAGES:
        data = get(f"{BASE}/message/thread/{THREAD_ID}?page={page}&size={SIZE}")
        rows = data.get("content", [])
        if not rows:
            break
        for m in rows:
            created = iso(m["createdAt"])
            if created > hi:          # sort ASC -> vuot moc tren la het viec can doc
                stop = True
                break
            if created < lo:
                continue
            mds = [a for a in (m.get("attachments") or []) if a.get("name", "").endswith(".md")]
            text = (m.get("rawContent") or m.get("content") or "").strip()
            if mds or text.startswith("# Báo cáo ngày"):
                picked.append((m, created, mds, text))
        if data.get("last"):
            break
        page += 1

    if not picked:
        print(f"KHOANG: {start} -> {end}\nKhong tim thay report nao trong khoang nay.")
        return

    outdir = tempfile.mkdtemp(prefix="xperc-report-")
    print(f"KHOANG: {start} -> {end}")
    print(f"THUMUC: {outdir}")
    print(f"SO REPORT: {len(picked)}\n")

    for m, created, mds, text in sorted(picked, key=lambda x: x[1]):
        author = (m.get("author") or {}).get("name", "unknown")
        for a in mds:
            day = re.sub(r"\.md$", "", a["name"])
            safe = re.sub(r"[^A-Za-z0-9._-]", "_", f"{day}__{author}")
            path = os.path.join(outdir, safe + ".md")
            with open(path, "wb") as f:
                f.write(download(a["fullUrl"]))
            print(f"{created.astimezone(local_tz()):%Y-%m-%d %H:%M} | {author} | {os.path.basename(path)}")
        if not mds:
            day = f"{created.astimezone(local_tz()):%Y-%m-%d}"
            safe = re.sub(r"[^A-Za-z0-9._-]", "_", f"{day}__{author}__inline")
            path = os.path.join(outdir, safe + ".md")
            with open(path, "w") as f:
                f.write(text)
            print(f"{created.astimezone(local_tz()):%Y-%m-%d %H:%M} | {author} | {os.path.basename(path)} (text)")


if __name__ == "__main__":
    main()
