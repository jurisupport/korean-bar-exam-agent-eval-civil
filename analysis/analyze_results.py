#!/usr/bin/env python3
"""저장된 답안을 공식 정답표와 대조해 점수·일치도·repass 효과를 재계산한다.

사용법: python3 analysis/analyze_results.py
외부 패키지·법률 DB 불필요. 저장소 루트 기준 상대경로로 동작한다.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RUNS = ROOT / "experiment" / "runs_pub"
KEY_PATH = ROOT / "experiment" / "03_answer_key" / "민사법_정답.json"

ROUNDS = ["off_p1", "on_p1", "off_p2", "on_p2", "off_p3", "on_p3"]  # 실행 순서(조건 교차)


def load_key():
    d = json.loads(KEY_PATH.read_text(encoding="utf-8"))
    key = {int(k): int(v) for k, v in d["key"].items()}
    assert sorted(key) == list(range(1, 71)), "정답표 불완전"
    return key


def load_round(name):
    ans = {}
    conf = {}
    for p in sorted((RUNS / name / "parts").glob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        for x in d["answers"]:
            ans[int(x["no"])] = int(x["answer"])
            conf[int(x["no"])] = float(x.get("confidence", 1.0))
    assert sorted(ans) == list(range(1, 71)), f"{name}: 문항 누락"
    return ans, conf


def answer_string(ans):
    return "".join(str(ans[i]) for i in range(1, 71))


def main():
    key = load_key()
    rounds = {}
    print("=== 회차별 점수 (문항당 2.5점, 보고 단위는 정답 수/70) ===")
    for name in ROUNDS:
        ans, conf = load_round(name)
        wrong = [i for i in range(1, 71) if ans[i] != key[i]]
        lowconf = [i for i in range(1, 71) if conf[i] < 0.70]
        rounds[name] = ans
        print(f"{name}: {70 - len(wrong)}/70  오답={wrong}  저신뢰(conf<0.70)={lowconf}")
        print(f"  답렬: {answer_string(ans)}")

    print("\n=== 답렬 일치도 (쌍별) ===")
    names = list(rounds)
    for i in range(len(names)):
        for j in range(i + 1, len(names)):
            a, b = rounds[names[i]], rounds[names[j]]
            diff = [q for q in range(1, 71) if a[q] != b[q]]
            print(f"{names[i]} vs {names[j]}: 일치 {70 - len(diff)}/70  상이={diff}")

    print("\n=== repass (진단용 2차 검증, on 회차 한정 — 1차 점수를 대체하지 않음) ===")
    for name in ["on_p1", "on_p2", "on_p3"]:
        rp = RUNS / name / "parts_repass" / "repass_on.json"
        if not rp.exists():
            print(f"{name}: repass 없음")
            continue
        d = json.loads(rp.read_text(encoding="utf-8"))
        for x in d.get("answers", d if isinstance(d, list) else []):
            no = int(x["no"])
            a2 = int(x["answer"])
            first = rounds[name][no]
            verdict = "유지" if a2 == first else f"변경 {first}→{a2}"
            correct2 = "정답" if a2 == key[no] else "오답"
            print(f"{name} 문{no}: 1차={first} 2차={a2} ({verdict}, 2차 {correct2}, conf={x.get('confidence')})")


if __name__ == "__main__":
    main()
