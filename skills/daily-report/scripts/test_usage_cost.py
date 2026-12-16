#!/usr/bin/env python3
"""Self-check cho phan tinh token/chi phi cua collect_day.py:  python3 test_usage_cost.py"""

import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("cd", Path(__file__).with_name("collect_day.py"))
cd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cd)

# Gia khop theo prefix, ke ca khi model id co hau to ngay.
assert cd.price_of("claude-opus-5", "standard") == (5.0, 25.0)
assert cd.price_of("claude-haiku-4-5-20251001", "standard") == (1.0, 5.0)
assert cd.price_of("claude-sonnet-4-6", "standard") == (3.0, 15.0)
assert cd.price_of("<synthetic>", None) is None, "model la khong co gia -> None, khong duoc doan"

# Fast mode tinh gia gap doi, va chi ap cho model duoc ho tro.
assert cd.price_of("claude-opus-5", "fast") == (10.0, 50.0)
assert cd.price_of("claude-sonnet-4-6", "fast") == (3.0, 15.0)

# Breakdown cache: 5m va 1h phai tach ra vi gia khac nhau (1.25x vs 2x).
u = {"input_tokens": 10, "cache_read_input_tokens": 40, "output_tokens": 5,
     "cache_creation_input_tokens": 30,
     "cache_creation": {"ephemeral_5m_input_tokens": 20, "ephemeral_1h_input_tokens": 10}}
assert cd.split_usage(u) == (10, 20, 10, 40, 5)

# Khong co breakdown -> coi nhu write 5 phut.
assert cd.split_usage({"cache_creation_input_tokens": 30}) == (0, 30, 0, 0, 0)

# Chi phi: 1M input + 1M write5m + 1M write1h + 1M read + 1M output tren Opus 5
# = 5 + 6.25 + 10 + 0.5 + 25 = 46.75 USD
M = 1_000_000
assert abs(cd.cost_of("claude-opus-5", "standard", M, M, M, M, M) - 46.75) < 1e-9
# Cache read cua Fable 5.1 re hon (0.025x thay vi 0.1x): 10 * 0.025 = 0.25 USD/MTok
assert abs(cd.cost_of("claude-fable-5-1", "standard", 0, 0, 0, M, 0) - 0.25) < 1e-9
assert cd.cost_of("<synthetic>", None, M, 0, 0, 0, M) is None

# Dedup: cung requestId xuat hien o nhieu transcript (session resume) chi tinh 1 lan.
rec = {
    "type": "assistant", "timestamp": "2026-09-04T10:00:00Z", "sessionId": "s1", "cwd": "/tmp",
    "requestId": "req_1",
    "message": {"model": "claude-opus-5", "usage": {"input_tokens": 100, "output_tokens": 10}},
}
from datetime import date
target = cd.parse_ts(rec["timestamp"]).date()
sessions, seen = {}, set()
for _ in range(3):
    cd.ingest_line(dict(rec), sessions, target, seen)
bucket = next(iter(sessions.values()))["usage"]["claude-opus-5"]
assert bucket["requests"] == 1, f"phai dedup theo requestId, dem duoc {bucket['requests']}"
assert bucket["input"] == 100 and bucket["output"] == 10

# Ban ghi khong co cwd (api-request, queue-operation...) khong duoc tao session ma.
sessions, seen = {}, set()
cd.ingest_line({"type": "queue-operation", "timestamp": "2026-09-04T10:00:00Z", "sessionId": "s1"},
               sessions, target, seen)
assert not sessions, "ban ghi khong cwd phai bi bo qua"

# Tool `Agent` (ten moi cua `Task`) phai duoc dem la subagent.
sessions, seen = {}, set()
cd.ingest_line({"type": "assistant", "timestamp": "2026-09-04T10:00:00Z", "sessionId": "s1", "cwd": "/tmp",
                "message": {"content": [{"type": "tool_use", "name": "Agent", "input": {}}]}},
               sessions, target, seen)
assert next(iter(sessions.values()))["subagents"] == 1

# Prompt cua subagent (isSidechain) khong phai loi nguoi dung.
sessions, seen = {}, set()
cd.ingest_line({"type": "user", "isSidechain": True, "timestamp": "2026-09-04T10:00:00Z", "sessionId": "s1",
                "cwd": "/tmp", "message": {"content": "task prompt cho subagent"}}, sessions, target, seen)
assert next(iter(sessions.values()))["prompts"] == []

# Hop khoang: hai session chay song song khong cong don.
from datetime import datetime, timezone
t = lambda h, m: datetime(2026, 9, 4, h, m, tzinfo=timezone.utc)
assert cd.union_minutes([(t(9, 0), t(10, 0)), (t(9, 30), t(11, 0)), (t(13, 0), t(13, 30))]) == 150

# Gop entry cung session_id (cd qua nhieu thu muc) thanh mot, usage cong don.
a, b = cd.new_session("s1", "/x"), cd.new_session("s1", "/x/sub")
a["first"], a["last"], b["first"], b["last"] = t(9, 0), t(9, 30), t(9, 20), t(10, 0)
a["usage"]["m"]["requests"], b["usage"]["m"]["requests"] = 2, 3
m = cd.merge_sessions([a, b])
assert (m["first"], m["last"], m["usage"]["m"]["requests"]) == (t(9, 0), t(10, 0), 5)

print("OK - tat ca self-check deu pass")
