#!/bin/bash
# 사전학습 오염 진단용 암기 프로브 러너 (post-hoc, 본실험 prompts/·tools/ 미사용)
# 격리 조건은 run.sh off 슬롯과 동일하되, 문항 fixture를 일절 제공하지 않는다.
set -euo pipefail

PB="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
MODEL="claude-opus-5"
EFFORT="xhigh"
mkdir -p "$PB/out" "$PB/logs"

run_probe() {
  name="$1"
  out="$PB/out/${name}.json"
  if [ -f "$out" ]; then
    echo "↷ 완료 프로브 건너뜀: $name"
    return 0
  fi
  work="$(mktemp -d "${TMPDIR:-/tmp}/probe_${name}.XXXXXX")"
  mkdir -p "$work/01_work"

  args=(-p --model "$MODEL" --effort "$EFFORT"
        --setting-sources project --strict-mcp-config
        --no-session-persistence --output-format stream-json --verbose
        --permission-mode dontAsk
        --disallowedTools "WebSearch,WebFetch,Task"
        --allowedTools "Read,Write")

  echo "▶ probe_$name 시작 ($(date '+%H:%M:%S'))"
  if ! (cd "$work" && claude "${args[@]}" < "$PB/probe_${name}.md" \
        > "$PB/logs/probe_${name}.claude.jsonl" \
        2> "$PB/logs/probe_${name}.stderr.log"); then
    echo "✘ probe_$name 호출 실패. 로그: logs/probe_${name}.stderr.log, 작업트리: $work" >&2
    return 1
  fi
  result="$work/01_work/probe_${name}.json"
  [ -f "$result" ] || { echo "✘ probe_$name 결과 파일 누락. 작업트리: $work" >&2; return 1; }
  cp "$result" "$out"
  rm -rf "$work"
  echo "✔ probe_$name 완료 ($(date '+%H:%M:%S'))"
}

failed=0
run_probe answers &
p1=$!
run_probe questions &
p2=$!
wait "$p1" || failed=1
wait "$p2" || failed=1

[ "$failed" -eq 0 ] || { echo "✘ 일부 프로브 실패" >&2; exit 1; }
echo "✔ 프로브 전체 완료. 결과: out/probe_answers.json, out/probe_questions.json"
