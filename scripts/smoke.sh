#!/usr/bin/env bash
set -euo pipefail

API_URL="${API_URL:-http://127.0.0.1:8001}"
SMOKE_EMAIL="smoke-$(date +%s)-$$@example.com"
SMOKE_PASSWORD="SmokeTestPassword123!"
SMOKE_ORG="Smoke Test Org"
SMOKE_PROJECT="Smoke Test Project"

TMP_PDF="$(mktemp /tmp/atlasops-smoke-XXXXXX.pdf)"
trap 'rm -f "$TMP_PDF"' EXIT

python3 - "$TMP_PDF" <<'PY'
import sys

content = b"BT /F1 12 Tf 72 720 Td (AtlasOps smoke test) Tj ET"
objects = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
    b"/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
    f"<< /Length {len(content)} >>\nstream\n".encode() + content + b"\nendstream",
    b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
]

pdf = bytearray(b"%PDF-1.4\n")
offsets = [0]
for index, obj in enumerate(objects, start=1):
    offsets.append(len(pdf))
    pdf.extend(f"{index} 0 obj\n".encode())
    pdf.extend(obj)
    pdf.extend(b"\nendobj\n")

xref_offset = len(pdf)
pdf.extend(f"xref\n0 {len(objects) + 1}\n".encode())
pdf.extend(b"0000000000 65535 f \n")
for offset in offsets[1:]:
    pdf.extend(f"{offset:010d} 00000 n \n".encode())
pdf.extend(
    f"trailer << /Size {len(objects) + 1} /Root 1 0 R >>\n"
    f"startxref\n{xref_offset}\n%%EOF\n".encode()
)

with open(sys.argv[1], "wb") as pdf_file:
    pdf_file.write(pdf)
PY

curl -fsS "${API_URL}/health" > /dev/null
REG_PAYLOAD="$(python3 -c 'import json,sys; print(json.dumps({"email":sys.argv[1],"password":sys.argv[2],"organization_name":sys.argv[3]}))' "$SMOKE_EMAIL" "$SMOKE_PASSWORD" "$SMOKE_ORG")"
REG="$(curl -fsS -X POST "${API_URL}/auth/register" -H "Content-Type: application/json" -d "$REG_PAYLOAD")"
ORG_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["organizations"][0]["id"])' "$REG")"
LOGIN_PAYLOAD="$(python3 -c 'import json,sys; print(json.dumps({"email":sys.argv[1],"password":sys.argv[2]}))' "$SMOKE_EMAIL" "$SMOKE_PASSWORD")"
LOGIN="$(curl -fsS -X POST "${API_URL}/auth/login" -H "Content-Type: application/json" -d "$LOGIN_PAYLOAD")"
TOKEN="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["access_token"])' "$LOGIN")"
PROJECT_PAYLOAD="$(python3 -c 'import json,sys; print(json.dumps({"name":sys.argv[1]}))' "$SMOKE_PROJECT")"
PROJ="$(curl -fsS -X POST "${API_URL}/organizations/${ORG_ID}/projects" -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" -d "$PROJECT_PAYLOAD")"
PROJ_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$PROJ")"
UP="$(curl -fsS -X POST "${API_URL}/projects/${PROJ_ID}/documents" -H "Authorization: Bearer ${TOKEN}" -F "file=@${TMP_PDF};type=application/pdf")"
DOC_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$UP")"

for _ in $(seq 1 90); do
  DOCS="$(curl -fsS "${API_URL}/projects/${PROJ_ID}/documents" -H "Authorization: Bearer ${TOKEN}")"
  ST="$(python3 -c 'import json,sys; m=[d for d in json.loads(sys.argv[1]) if d["id"]==sys.argv[2]]; print("indexed" if m and m[0]["is_indexed"] else m[0]["status"] if m else "")' "$DOCS" "$DOC_ID")"
  [ "$ST" = "indexed" ] && break
  [ "$ST" = "error" ] && { echo "Indexing failed" >&2; exit 1; }
  sleep 1
done
[ "${ST:-}" = "indexed" ] || { echo "Timed out waiting for indexing" >&2; exit 1; }

SEARCH="$(curl -fsS -X POST "${API_URL}/projects/${PROJ_ID}/search" -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" -d '{"query":"AtlasOps smoke test","limit":5}')"
python3 -c 'import json,sys; r=json.loads(sys.argv[1]); items=r if isinstance(r,list) else r.get("results",[]); assert len(items)>0' "$SEARCH"
echo "Smoke test passed"
