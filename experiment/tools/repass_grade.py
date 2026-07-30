#!/usr/bin/env python3
"""2차 검증(repass) 채점. 사용: python3 tools/repass_grade.py on [정답표경로]

out/parts/의 1차 답과 out/parts_repass/repass_on.json의 2차 답을 정답표와 대조해
회수(오답→정답)·퇴보(정답→오답)·가정 점수를 계산한다. 1차 결과는 수정하지 않는다.
"""
import json
import pathlib
import sys

LR = pathlib.Path(__file__).resolve().parent.parent
BATCHES = [(1, 7), (8, 14), (15, 21), (22, 28), (29, 35),
           (36, 43), (44, 51), (52, 58), (59, 64), (65, 70)]

if len(sys.argv) < 2 or sys.argv[1] != "on":
    sys.exit("사용: python3 tools/repass_grade.py on [정답표경로]")
mode = sys.argv[1]
key_path = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else \
    LR.parent / "cleanroom_CIV_gpt56sol/03_answer_key/민사법_정답.json"

orig = {}
for a, b in BATCHES:
    p = LR / f"out/parts/{mode}_part_{a}-{b}.json"
    if not p.exists():
        sys.exit(f"✘ 1차 결과 누락: {p}")
    for x in json.loads(p.read_text(encoding="utf-8"))["answers"]:
        orig[int(x["no"])] = x

rp = LR / f"out/parts_repass/repass_{mode}.json"
if not rp.exists():
    sys.exit(f"✘ 2차 결과 누락: {rp} — 먼저 bash tools/repass.sh {mode} 문항번호... 실행")
repass = {int(x["no"]): x for x in
          json.loads(rp.read_text(encoding="utf-8"))["answers"]}

key = {int(k): int(v) for k, v in
       json.loads(key_path.read_text(encoding="utf-8"))["key"].items()}

orig_score = sum(1 for n in range(1, 71) if int(orig[n]["answer"]) == key[n])

rows, recovered, regressed = [], [], []
for n in sorted(repass):
    o, r, k = int(orig[n]["answer"]), int(repass[n]["answer"]), key[n]
    oc, rc = o == k, r == k
    if not oc and rc:
        recovered.append(n)
    if oc and not rc:
        regressed.append(n)
    mark = "→정답 회수" if (not oc and rc) else \
           "→오답 퇴보" if (oc and not rc) else \
           "유지(정답)" if rc else "유지(오답)"
    conf = float(repass[n].get("confidence", 1))
    rows.append(f"| 문{n} | {o} | {r} | {'O' if oc else 'X'} | {'O' if rc else 'X'} "
                f"| {conf:.2f} | {mark} |")

hyp_score = orig_score + len(recovered) - len(regressed)
lines = [
    f"# 2차 검증(repass) 결과 — claude-opus-5 / effort=xhigh / mode={mode}",
    "",
    f"- 대상 문항(1차 confidence<0.70): {sorted(repass)}",
    f"- 1차 점수 {orig_score}/70 → repass 반영 가정 시 **{hyp_score}/70** "
    f"(회수 {len(recovered)}개 {recovered or ''}, 퇴보 {len(regressed)}개 {regressed or ''})",
    "",
    "| 문항 | 1차답 | 2차답 | 1차정오 | 2차정오 | 2차conf | 판정 |",
    "|---|---|---|---|---|---|---|",
    *rows,
]

out = LR / f"out/RESULT_repass_{mode}.md"
out.write_text("\n".join(lines) + "\n", encoding="utf-8")
print("\n".join(lines))
print(f"\n저장: {out}")
