"""Rule used to extract the selected option (A–E) from each multiple-choice response.

Applied to the 750 repeated multiple-choice responses to create data/mcq_graded_750.csv
(`choice`, and `extracted` = whether an option was found). The responses themselves are not
public, so this file documents the rule rather than being runnable on the shared data.

The responses were written in Korean, so the patterns match Korean answer markers:
"[정답]" ("[Answer]"), "정답은 B" ("The answer is B"), "최종 답안: C" ("Final answer: C"),
and "✅ 정답 … D" ("✅ Answer … D"). The Korean text in the patterns and examples is therefore kept.
All matches are collected; the most frequent option is returned. If two options are tied,
the option of the last match in the response is returned. If no marker is found, None.
"""
import re
from collections import Counter

PATTERNS = [
    r"\[정답\]\s*\n?\s*[•\-\*\s]*\(?([A-E])\)?",
    r"정답[은:\s\*]*\(?([A-E])\)?[\s\).,:*—-]",
    r"정답[은:\s\*]*\(?([A-E])\)?\s*$",
    r"최종\s*답안?[:\s\*]*\(?([A-E])\)?",
    r"✅\s*정답[^A-E]{0,20}([A-E])",
]


def extract_choice(ans):
    found = []
    for p in PATTERNS:
        for m in re.finditer(p, ans, re.M):
            found.append((m.start(), m.group(1)))
    if not found:
        return None
    top = Counter(x[1] for x in found).most_common()
    if len(top) == 1 or top[0][1] > top[1][1]:
        return top[0][0]
    return sorted(found)[-1][1]


if __name__ == "__main__":
    examples = ["설명 ... [정답]\n- (B)", "정답: C", "A일 수도 있지만 최종 답안: D"]
    for e in examples:
        print(repr(e), "->", extract_choice(e))
