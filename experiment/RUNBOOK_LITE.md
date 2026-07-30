# RUNBOOK — 민사법 선택형 라이트런 (claude-opus-5, effort=xhigh)

무결성 장치(프리레그·봉인·격리 복제) 없이 **성능만 빠르게 확인**하는 러너.
제15회 변호사시험 민사법 선택형 70문항을 10개 배치로 나눠 `claude -p` 헤드리스 슬롯으로 풀고 즉시 채점한다.

- 모델: `claude-opus-5`, effort `xhigh`, thinking 기본(adaptive)
- 조건 2종: `off`(순수지식, Read/Write만) / `on`(korean-law MCP + 교재DB(8770) + 법제처 판례 본문검색 `tools/prec_search.sh`)
  - 2회차부터 on 프롬프트에 검색 요령·판정 규율 추가 (1회차 오답 분석 반영 — r1과 조건 동일 아님에 유의)
- 슬롯 격리: `--setting-sources project`(사용자 설정·글로벌 CLAUDE.md 미로딩) + `--strict-mcp-config`(타 MCP 차단) + `--permission-mode dontAsk` 화이트리스트 + 임시 작업트리
  - `--bare`가 더 강한 격리지만 인증을 `ANTHROPIC_API_KEY`로만 받아 구독(OAuth) 계정에서는 못 쓴다 (2.1.220 스모크 테스트로 확인)
- 배치: 1-7 / 8-14 / 15-21 / 22-28 / 29-35 (민법), 36-43 / 44-51 (민소법), 52-58 / 59-64 / 65-70 (상법) — 동시 5개씩 2 wave

## 사전 준비물

1. `claude` CLI 2.1.220 이상 (`--bare`, `--effort` 플래그 필요)
2. `on` 모드: korean-law MCP 바이너리(`/opt/homebrew/bin/korean-law-mcp`)와 교재DB 서버(`~/legal-books/search_bar.py`, run.sh가 라이트런 전용 포트 8770으로 자동 기동 — 8768은 legal-books v2, 8769는 키스톤판례DB가 점유)
3. `on` 모드: 판례 본문검색(`tools/prec_search.sh`)이 law.go.kr에 접속하므로 네트워크 필요
4. 정답표: `../cleanroom_CIV_gpt56sol/03_answer_key/민사법_정답.json` (grade.py 기본 경로)

## 실행

```bash
cd literun_CIV15_opus5

# 도구 조건 (또는 off)
bash tools/run.sh on          # 전체 10배치. 실패 시 같은 명령 재실행 → 완료분 자동 스킵
bash tools/run.sh on 3 7      # 특정 배치만 재실행 (배치번호 1~10)

# 채점 (10배치 완료 후)
python3 tools/grade.py on     # 점수·답렬·오답·저신뢰 문항 → out/RESULT_on.md

# (선택) 저신뢰 문항 2차 검증 — grade.py가 보고한 confidence<0.70 문항을 넘긴다
bash tools/repass.sh on 9 14 16 ...
python3 tools/repass_grade.py on   # 회수/퇴보·가정점수 → out/RESULT_repass_on.md (1차 점수를 대체하지 않음)
```

- **회차 아카이브**: `out/parts/`에 결과가 남아 있으면 다음 실행에서 완료 슬롯로 스킵된다. 새 회차 시작 전 `out/` 내용물을 `runs/rN/`으로 옮길 것. (r1 = claude-opus-5 1회차, 이동 완료)

- xhigh라 슬롯당 수 분~십수 분 걸릴 수 있다. 전체는 2 wave 기준 30분 이상 예상.
- 슬롯 로그: `out/logs/*.claude.jsonl`(대화 전체), `*.stderr.log`(오류)
- 결과 조각: `out/parts/{mode}_part_A-B.json`

## 주의

- `prompts/`, `tools/` 파일은 실행 중 수정하지 않는다 (조건 일관성).
- 오케스트레이터(이 runbook을 읽는 세션)는 정답표 내용을 직접 열어 읽지 않는다 — 채점은 grade.py에 맡긴다. (라이트런이라도 세션 컨텍스트에 정답이 들어가면 재실행·디버깅 시 오염 시비가 생긴다.)
- off와 on을 모두 돌릴 경우 off를 먼저 돌릴 필요는 없다(슬롯이 서로 독립).

## 새 세션에 붙여넣을 프롬프트 (3회차: 2회차와 동일 조건 재현 — 70/70 재현성 확인)

> `_exam/literun_CIV15_opus5/RUNBOOK_LITE.md`를 읽고 라이트런 3회차를 진행해. 목적은 2회차(개선된 on 프롬프트, 70/70)의 재현성 확인이므로 `prompts/`·`tools/`는 그대로 쓴다.
> 시작 전 `out/parts/`가 비어 있는지 확인해 (이전 회차 결과가 남아 있으면 `runs/rN/`으로 옮긴 뒤 시작. r2는 이동 완료).
> `cd literun_CIV15_opus5` 후 `bash tools/run.sh on`을 백그라운드로 실행하고 완료를 기다려.
> **채점 타이밍 주의: part 파일 10개가 다 보여도 바로 채점하지 마라.** 슬롯이 part를 먼저 저장한 뒤 자체검증으로 다시 쓰는 경우가 있다 (2회차에서 조기 채점으로 69/70 오보 → 최종 70/70). 반드시 `run.sh` 프로세스의 종료(exit 0)를 확인한 뒤 `python3 tools/grade.py on`으로 채점해.
> 슬롯이 실패하면 stderr 로그와 `out/logs/*.claude.jsonl` 끝부분을 확인해. `api_error_status: 429`(session limit)이면 표시된 리셋 시각까지 기다렸다가 같은 명령으로 재실행해 (완료분은 자동 스킵됨).
> 채점 결과에 confidence<0.70 문항이 있으면 `bash tools/repass.sh on <문항번호들>`로 2차 검증 슬롯을 돌리고, repass.sh 종료 후 `python3 tools/repass_grade.py on`으로 대조해. repass는 진단용이며 1차 점수를 대체하지 않는다.
> 이어서 `bash tools/run.sh off`를 백그라운드로 실행하고, 프로세스 종료 확인 후 `python3 tools/grade.py off`로 채점해.
> 최종 보고: on/off 점수·오답·저신뢰 문항, repass 회수/퇴보, 그리고 아래 기준선(r1·r2, gpt-5.6-sol)과 비교. 특히 r2와 답렬이 어디서 갈리는지 문항 단위로 짚어줘.
> `prompts/`와 `tools/`의 파일은 수정하지 말고, 정답표 파일 내용은 직접 열어 읽지 마. 교재DB 포트는 8770 전용이다 (8768·8769는 다른 서버 자리 — 건드리지 말 것).

## 참고 기준선

- claude-opus-5 r1 (`runs/r1/`, 판례 본문검색·검색요령 추가 전 on 조건): **67/70**, 오답 [9, 19, 37], 저신뢰 [9, 14, 16, 19, 30, 35, 50, 51], repass 순효과 0 (문9 회수, 문51 퇴보)
  - 오답 원인: 문9 최신판례(2024다232523) 검색 실패, 문19 무근거 긍정 추론(판례 공식 한정열거 미적용), 문37 소송물 다른 판례 오적용 — 셋 다 "판례 본문검색 부재"가 공통 병목 → 2회차 개선의 근거
- claude-opus-5 r2 (`runs/r2/`, 개선된 on 프롬프트 — 검색 요령·판정 규율·판례 본문검색 추가): **70/70 (만점)**, 오답 없음, 저신뢰 [35, 48, 50]
  - 답렬: `3555113532442143124152241235522134422431554422531135435342211552134534`
  - repass·off는 미실시 (구독 세션 한도 429로 중단, 다음 회차에서 off 병행)
  - 운영 교훈: part 파일 존재 ≠ 슬롯 완료. 36-43 슬롯이 part 저장 후 자체검증으로 문37 답을 3→2로 수정(18:12 조기 채점 69/70 → 18:23 최종 70/70). 채점은 run.sh 종료 후에만.
- claude-opus-5 r3 (`runs/r3/`, r2와 동일 조건 재현): on **70/70 (만점)**, 답렬 r2와 완전 일치, 저신뢰 [30, 35, 48] — repass 3문항 모두 유지(정답). off(대조군) **66/70**, 오답 [19, 26, 43, 48], 저신뢰 [26, 27, 30, 41, 43, 48, 50, 51, 66] (repass는 on 전용이라 미실시)
  - on/off 답렬은 정확히 off의 오답 4문항에서만 갈림 → 도구 효과 +4점 (off가 틀린 문항을 도구가 전부 교정)
  - 운영 사고: 회차 시작 시 비워 둔 `out/parts/`에 OneDrive 동기화가 r2 파일 5개를 되살려 wave 2가 "완료 슬롯"으로 스킵됨 → md5 대조로 r2 산출물 확정, 삭제 후 해당 배치 재실행으로 복구. 새 회차 시작 시 "완료 슬롯 건너뜀" 출력 여부와 part 타임스탬프를 반드시 확인할 것
- gpt-5.6-sol 봉인 실험 (동일 문항): F0(순수지식) 54/70 ×3회 / 도구 조건 61~62/70 ×3회, 상시오답 [17, 19, 23, 24, 35]
