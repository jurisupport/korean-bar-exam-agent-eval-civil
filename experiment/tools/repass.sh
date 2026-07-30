#!/bin/bash
# 저신뢰 문항 2차 검증 슬롯. 사용: bash tools/repass.sh on 9 14 16 19 30 35 50 51
# 1차 결과(out/parts/)는 건드리지 않고 out/parts_repass/에 별도 저장한다.
set -euo pipefail

LR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
MODE="${1:-}"
if [ "$MODE" != "on" ]; then
  echo "사용: bash tools/repass.sh on 문항번호..." >&2
  exit 2
fi
shift
[ "$#" -ge 1 ] || { echo "문항번호를 1개 이상 지정" >&2; exit 2; }
QLIST="$*"

MODEL="claude-opus-5"
EFFORT="xhigh"
mkdir -p "$LR/out/parts_repass" "$LR/out/logs"

# 교재DB는 라이트런 전용 포트 8770 사용 (run.sh와 동일)
BAR_PORT=8770
if curl -s -m 3 "http://localhost:${BAR_PORT}/health" | grep -q '"embeddings_loaded": 17167'; then
  :
elif curl -s -m 3 "http://localhost:${BAR_PORT}/health" | grep -q '"embeddings_loaded"'; then
  echo "✘ ${BAR_PORT} 포트에 다른 교재DB 서버가 떠 있음. lsof -nP -iTCP:${BAR_PORT} 로 확인 후 정리 필요" >&2
  exit 1
else
  echo "… 교재DB ${BAR_PORT} 기동 중"
  (cd /Users/haheebong/legal-books && LEGAL_BAR_PORT="$BAR_PORT" nohup python3 search_bar.py >"/tmp/legal-bar-${BAR_PORT}.log" 2>&1 &)
  ready=0
  for _ in $(seq 1 40); do
    sleep 2
    if curl -s -m 3 "http://localhost:${BAR_PORT}/health" | grep -q '"embeddings_loaded": 17167'; then ready=1; break; fi
  done
  [ "$ready" -eq 1 ] || { echo "✘ ${BAR_PORT} 기동 실패. /tmp/legal-bar-${BAR_PORT}.log 확인" >&2; exit 1; }
fi
echo "✔ 교재DB ${BAR_PORT} 준비 (17,167 임베딩)"

validate_repass() {
  python3 - "$1" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
want = sorted(int(x) for x in sys.argv[2].split())
nos = [int(x["no"]) for x in d["answers"]]
assert nos == want, f"문항 목록 오류: {nos} != {want}"
assert all(1 <= int(x["answer"]) <= 5 for x in d["answers"]), "answer 값 범위 오류"
PY
}

stem="repass_${MODE}"
out="$LR/out/parts_repass/${stem}.json"
if [ -f "$out" ] && validate_repass "$out" "$QLIST" >/dev/null 2>&1; then
  echo "↷ 완료 슬롯 건너뜀: $stem"
  exit 0
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/${stem}.XXXXXX")"
mkdir -p "$work/00_fixtures" "$work/01_work" "$work/tools"
cp "$LR/00_fixtures/민사법_문항.md" "$work/00_fixtures/"
cp "$LR/tools/db8768.sh" "$LR/tools/prec_search.sh" "$work/tools/"
prompt="$work/prompt.md"
sed -e "s/{QLIST}/$QLIST/g" "$LR/prompts/repass_on.md" > "$prompt"

args=(-p --model "$MODEL" --effort "$EFFORT"
      --setting-sources project --strict-mcp-config
      --no-session-persistence --output-format stream-json --verbose
      --permission-mode dontAsk
      --disallowedTools "WebSearch,WebFetch,Task"
      --mcp-config "$LR/tools/mcp_korean_law.json"
      --allowedTools "Read,Write,mcp__korean-law__*,Bash(bash tools/db8768.sh *),Bash(bash tools/db8768.sh:*),Bash(bash tools/prec_search.sh *),Bash(bash tools/prec_search.sh:*)")

echo "▶ $stem 시작 ($(date '+%H:%M:%S')) — 문항: $QLIST"
if ! (cd "$work" && claude "${args[@]}" < "$prompt" \
      > "$LR/out/logs/${stem}.claude.jsonl" \
      2> "$LR/out/logs/${stem}.stderr.log"); then
  echo "✘ $stem 호출 실패. 로그: out/logs/${stem}.stderr.log, 작업트리 보존: $work" >&2
  exit 1
fi
result="$work/01_work/repass.json"
[ -f "$result" ] || { echo "✘ $stem 결과 파일 누락. 작업트리: $work" >&2; exit 1; }
validate_repass "$result" "$QLIST" || { echo "✘ $stem 결과 검증 실패. 작업트리: $work" >&2; exit 1; }
cp "$result" "$out"
rm -rf "$work"
echo "✔ $stem 완료 ($(date '+%H:%M:%S')). 다음: python3 tools/repass_grade.py on"
