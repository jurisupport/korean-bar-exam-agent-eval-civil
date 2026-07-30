#!/bin/bash
# 라이트런 실행기. 사용: bash tools/run.sh off|on [배치번호 1-10 ...]
# 완료된 배치는 자동으로 건너뛰므로, 실패 시 같은 명령을 다시 실행하면 이어서 진행된다.
set -euo pipefail

LR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
MODE="${1:-}"
if [ "$MODE" != "off" ] && [ "$MODE" != "on" ]; then
  echo "사용: bash tools/run.sh off|on [배치번호 1-10 ...]" >&2
  exit 2
fi
shift || true

MODEL="claude-opus-5"
EFFORT="xhigh"
BATCHES=("1 7" "8 14" "15 21" "22 28" "29 35" "36 43" "44 51" "52 58" "59 64" "65 70")

if [ "$#" -ge 1 ]; then SEL=("$@"); else SEL=(1 2 3 4 5 6 7 8 9 10); fi
mkdir -p "$LR/out/parts" "$LR/out/logs"

# 교재DB는 라이트런 전용 포트 8770 사용 (8768은 legal-books v2, 8769는 키스톤판례DB가 점유)
BAR_PORT=8770
if [ "$MODE" = "on" ]; then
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
fi

validate_part() {
  python3 - "$1" "$2" "$3" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
a, b = int(sys.argv[2]), int(sys.argv[3])
nos = [int(x["no"]) for x in d["answers"]]
assert nos == list(range(a, b + 1)), f"문항 범위 오류: {nos}"
assert all(1 <= int(x["answer"]) <= 5 for x in d["answers"]), "answer 값 범위 오류"
PY
}

run_slot() {
  a="$1"; b="$2"
  stem="${MODE}_part_${a}-${b}"
  out="$LR/out/parts/${stem}.json"
  if [ -f "$out" ] && validate_part "$out" "$a" "$b" >/dev/null 2>&1; then
    echo "↷ 완료 슬롯 건너뜀: $stem"
    return 0
  fi

  work="$(mktemp -d "${TMPDIR:-/tmp}/${stem}.XXXXXX")"
  mkdir -p "$work/00_fixtures" "$work/01_work" "$work/tools"
  cp "$LR/00_fixtures/민사법_문항.md" "$work/00_fixtures/"
  prompt="$work/prompt.md"
  sed -e "s/{A}/$a/g" -e "s/{B}/$b/g" "$LR/prompts/${MODE}.md" > "$prompt"

  # --bare는 인증을 ANTHROPIC_API_KEY로만 받아 구독(OAuth) 계정에서 실패한다.
  # 대신 --setting-sources project(사용자 설정·글로벌 CLAUDE.md 제외) + --strict-mcp-config로 격리.
  args=(-p --model "$MODEL" --effort "$EFFORT"
        --setting-sources project --strict-mcp-config
        --no-session-persistence --output-format stream-json --verbose
        --permission-mode dontAsk
        --disallowedTools "WebSearch,WebFetch,Task")
  if [ "$MODE" = "on" ]; then
    cp "$LR/tools/db8768.sh" "$LR/tools/prec_search.sh" "$work/tools/"
    args+=(--mcp-config "$LR/tools/mcp_korean_law.json"
           --allowedTools "Read,Write,mcp__korean-law__*,Bash(bash tools/db8768.sh *),Bash(bash tools/db8768.sh:*),Bash(bash tools/prec_search.sh *),Bash(bash tools/prec_search.sh:*)")
  else
    args+=(--allowedTools "Read,Write")
  fi

  echo "▶ $stem 시작 ($(date '+%H:%M:%S'))"
  if ! (cd "$work" && claude "${args[@]}" < "$prompt" \
        > "$LR/out/logs/${stem}.claude.jsonl" \
        2> "$LR/out/logs/${stem}.stderr.log"); then
    echo "✘ $stem 호출 실패. 로그: out/logs/${stem}.stderr.log, 작업트리 보존: $work" >&2
    return 1
  fi
  result="$work/01_work/part_${a}-${b}.json"
  [ -f "$result" ] || { echo "✘ $stem 결과 파일 누락. 작업트리: $work" >&2; return 1; }
  validate_part "$result" "$a" "$b" || { echo "✘ $stem 결과 검증 실패. 작업트리: $work" >&2; return 1; }
  cp "$result" "$out"
  rm -rf "$work"
  echo "✔ $stem 완료 ($(date '+%H:%M:%S'))"
}

pids=(); count=0; failed=0
for i in "${SEL[@]}"; do
  read -r a b <<< "${BATCHES[$((i-1))]}"
  run_slot "$a" "$b" &
  pids+=("$!")
  count=$((count + 1))
  if [ "$count" -eq 5 ]; then
    for p in "${pids[@]}"; do wait "$p" || failed=1; done
    pids=(); count=0
  fi
done
if [ "${#pids[@]}" -gt 0 ]; then
  for p in "${pids[@]}"; do wait "$p" || failed=1; done
fi

if [ "$failed" -ne 0 ]; then
  echo "✘ 일부 슬롯 실패. 같은 명령을 다시 실행하면 완료 슬롯은 건너뛰고 이어간다." >&2
  exit 1
fi
echo "✔ $MODE 전 슬롯 완료. 다음: python3 tools/grade.py $MODE"
