#!/bin/bash
# 판례 본문검색 래퍼 (법제처 DRF lawSearch, search=2 = 판시내용 검색).
# 사용: bash tools/prec_search.sh "검색어" [건수] [법원명]   예: bash tools/prec_search.sh "소멸시효 등기 말소" 10 대법원
# korean-law MCP의 판례검색은 사건명 위주라 판시 본문에만 있는 법리를 못 찾는다.
# 여기서 사건번호를 얻은 뒤 korean-law MCP로 전문을 인출하는 용도.
set -euo pipefail
Q="${1:?검색어 필요}"
N="${2:-10}"
CURT="${3:-}"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
ARGS=(--data-urlencode "OC=jurisupport"
      --data-urlencode "target=prec"
      --data-urlencode "type=JSON"
      --data-urlencode "search=2"
      --data-urlencode "display=$N"
      --data-urlencode "query=$Q")
[ -n "$CURT" ] && ARGS+=(--data-urlencode "curt=$CURT")
curl -s -m 20 -G "https://www.law.go.kr/DRF/lawSearch.do" "${ARGS[@]}" > "$TMP"
python3 - "$TMP" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    print("검색 실패: 응답이 JSON이 아님 (네트워크/파라미터 확인)")
    sys.exit(0)
root = d.get("PrecSearch", {})
total = root.get("totalCnt", "0")
precs = root.get("prec", [])
if isinstance(precs, dict):
    precs = [precs]
print(f"총 {total}건 (판시내용 검색)")
for p in precs:
    print("- {} | {} {} | {} | 일련번호 {}".format(
        p.get("사건번호", "?"), p.get("법원명", "?"), p.get("선고일자", "?"),
        p.get("사건명", "?"), p.get("판례일련번호", "?")))
PY
