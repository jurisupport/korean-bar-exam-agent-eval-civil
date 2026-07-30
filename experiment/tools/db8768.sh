#!/bin/bash
# 변호사시험 교재 DB(localhost:8770) 검색 래퍼. 사용: bash tools/db8768.sh "검색어" [top_k]
# 파일명의 8768은 프롬프트 조건 고정을 위해 유지 (실제 포트는 라이트런 전용 8770)
set -euo pipefail
Q="${1:?검색어 필요}"
K="${2:-8}"
curl -s -m 20 -X POST http://localhost:8770/search \
  -H "Content-Type: application/json" \
  -d "$(python3 -c 'import json,sys; print(json.dumps({"query": sys.argv[1], "top_k": int(sys.argv[2])}))' "$Q" "$K")"
