#!/usr/bin/env python3
"""라이트런 병합·채점. 사용: python3 tools/grade.py off|on [정답표경로]

정답표 기본값: ../cleanroom_CIV_gpt56sol/03_answer_key/민사법_정답.json
"""
import json
import pathlib
import sys

LR = pathlib.Path(__file__).resolve().parent.parent
BATCHES = [(1, 7), (8, 14), (15, 21), (22, 28), (29, 35),
           (36, 43), (44, 51), (52, 58), (59, 64), (65, 70)]

if len(sys.argv) < 2 or sys.argv[1] not in ("off", "on"):
    sys.exit("사용: python3 tools/grade.py off|on [정답표경로]")
mode = sys.argv[1]
key_path = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else \
    LR.parent / "cleanroom_CIV_gpt56sol/03_answer_key/민사법_정답.json"

answers, missing = {}, []
for a, b in BATCHES:
    p = LR / f"out/parts/{mode}_part_{a}-{b}.json"
    if not p.exists():
        missing.append(f"{a}-{b}")
        continue
    d = json.loads(p.read_text(encoding="utf-8"))
    for x in d["answers"]:
        answers[int(x["no"])] = x
if missing:
    sys.exit(f"✘ 미완료 배치: {missing} — 먼저 bash tools/run.sh {mode} 실행")
assert sorted(answers) == list(range(1, 71)), "문항 1~70 불완전"

key = {int(k): int(v) for k, v in
       json.loads(key_path.read_text(encoding="utf-8"))["key"].items()}
assert sorted(key) == list(range(1, 71)), "정답표 불완전"

wrong = [(n, int(answers[n]["answer"]), key[n])
         for n in range(1, 71) if int(answers[n]["answer"]) != key[n]]
score = 70 - len(wrong)

lines = [
    f"# 라이트런 결과 — claude-opus-5 / effort=xhigh / mode={mode}",
    "",
    f"- 점수: **{score}/70** ({score * 2.5:.1f}점 / 175점)",
    f"- 답렬: `{''.join(str(int(answers[n]['answer'])) for n in range(1, 71))}`",
]
if wrong:
    lines.append(f"- 오답 {len(wrong)}개: "
                 + ", ".join(f"문{n}({a}→{k})" for n, a, k in wrong))
else:
    lines.append("- 오답 없음 (만점)")
low = [n for n in range(1, 71) if float(answers[n].get("confidence", 1)) < 0.7]
if low:
    lines.append(f"- confidence<0.70 문항: {low}")
rf = [n for n in range(1, 71) if answers[n].get("recall_flag")]
if rf:
    lines.append(f"- recall_flag(문제를 본 기억 자가보고): {rf}")
lines.append("")
lines.append("참고 (동일 문항 gpt-5.6-sol 봉인 실험): F0 54/70 ×3회, 도구 61~62/70 ×3회")

out = LR / f"out/RESULT_{mode}.md"
out.write_text("\n".join(lines) + "\n", encoding="utf-8")
print("\n".join(lines))
print(f"\n저장: {out}")
