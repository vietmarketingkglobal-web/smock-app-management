"""In ra lượt n8n LỖI mới nhất kể từ <giờ UTC> của các workflow có tiền tố đã cho. Chỉ đọc database.
Dùng: py -I n8n-loi.py <database.sqlite> "<yyyy-mm-dd hh:mm:ss UTC>" L1-02 [L1-03 ...]
Không có lỗi thì không in gì."""
import json
import sqlite3
import sys

db, since, prefixes = sys.argv[1], sys.argv[2], sys.argv[3:]
c = sqlite3.connect("file:" + db.replace("\\", "/") + "?mode=ro", uri=True, timeout=3)
where = " or ".join("w.name like ?" for _ in prefixes)
row = c.execute(
    "select e.id, w.name from execution_entity e join workflow_entity w on w.id = e.workflowId "
    "where e.status in ('error', 'crashed') and e.startedAt >= ? and (" + where + ") order by e.id desc limit 1",
    [since] + [p + "%" for p in prefixes],
).fetchone()
if not row:
    sys.exit(0)

out = {"workflow": row[1], "node": "", "message": ""}
try:
    data = c.execute("select data from execution_data where executionId = ?", (row[0],)).fetchone()[0]
    a = json.loads(data)  # định dạng "flatted": chuỗi số trỏ tới phần tử khác của mảng

    def ref(v):
        return a[int(v)] if isinstance(v, str) else v

    result = ref(a[0]["resultData"])
    out["node"] = ref(result.get("lastNodeExecuted", "")) or ""
    error = ref(result.get("error", {})) or {}
    out["message"] = str(ref(error.get("message", "")) or "")[:300]
except Exception:
    pass
print(json.dumps(out))  # ASCII, khỏi lỗi mã hoá khi PowerShell đọc
