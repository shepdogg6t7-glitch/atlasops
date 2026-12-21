#!/usr/bin/env bash
set -euo pipefail

API_URL="${API_URL:-http://127.0.0.1:8001}"
SMOKE_EMAIL="smoke-$(date +%s)-$$@example.com"
SMOKE_PASSWORD="SmokeTestPassword123!"
SMOKE_ORG="Smoke Test Org"
SMOKE_PROJECT="Smoke Test Project"

TMP_PDF="$(mktemp /tmp/atlasops-smoke-XXXXXX.pdf)"
trap 'rm -f "$TMP_PDF"' EXIT

printf '%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >> endobj
4 0 obj << /Length 44 >> stream
BT /F1 12 Tf 72 720 Td (AtlasOps smoke test) Tj ET
endstream endobj
xref
0 5
0000000000 65535 f 
0000000009 00000 n 
0000000058 00000 n 
0000000115 00000 n 
0000000198 00000 n 
trailer << /Size 5 /Root 1 0 R >>
startxref
292
%%EOF
' > "$TMP_PDF"

curl -fsS "${API_URL}/health" > /dev/null
REG="$(curl -fsS -X POST "${API_URL}/auth/register" -H "Content-Type: application/json" -d "{"email":"${SMOKE_EMAIL}","password":"${SMOKE_PASSWORD}","organization_name":"${SMOKE_ORG}"}")"
ORG_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["organizations"][0]["id"])' "$REG")"
LOGIN="$(curl -fsS -X POST "${API_URL}/auth/login" -H "Content-Type: application/json" -d "{"email":"${SMOKE_EMAIL}","password":"${SMOKE_PASSWORD}"}")"
TOKEN="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["access_token"])' "$LOGIN")"
PROJ="$(curl -fsS -X POST "${API_URL}/organizations/${ORG_ID}/projects" -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" -d "{"name":"${SMOKE_PROJECT}"}")"
PROJ_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$PROJ")"
UP="$(curl -fsS -X POST "${API_URL}/projects/${PROJ_ID}/documents" -H "Authorization: Bearer ${TOKEN}" -F "file=@${TMP_PDF};type=application/pdf")"
DOC_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$UP")"

for _ in $(seq 1 30); do
  DOCS="$(curl -fsS "${API_URL}/projects/${PROJ_ID}/documents" -H "Authorization: Bearer ${TOKEN}")"
  ST="$(python3 -c 'import json,sys; m=[d for d in json.loads(sys.argv[1]) if d["id"]==sys.argv[2]]; print(m[0]["status"] if m else "")' "$DOCS" "$DOC_ID")"
  [ "$ST" = "indexed" ] && break
  [ "$ST" = "error" ] && { echo "Indexing failed" >&2; exit 1; }
  sleep 1
done
[ "${ST:-}" = "indexed" ] || { echo "Timed out waiting for indexing" >&2; exit 1; }

SEARCH="$(curl -fsS -X POST "${API_URL}/projects/${PROJ_ID}/search" -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" -d '{"query":"AtlasOps smoke test","limit":5}')"
python3 -c 'import json,sys; r=json.loads(sys.argv[1]); items=r if isinstance(r,list) else r.get("results",[]); assert len(items)>0' "$SEARCH"
echo "Smoke test passed"
