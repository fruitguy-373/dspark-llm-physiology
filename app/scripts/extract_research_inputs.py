from __future__ import annotations

import csv
import json
import re
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"
NS = {
    "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    "a": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
}


def repair_mojibake(value: str) -> str:
    if not value:
        return value
    try:
        repaired = value.encode("cp949").decode("utf-8")
    except UnicodeError:
        return value
    return repaired if hangul_score(repaired) >= hangul_score(value) else value


def hangul_score(value: str) -> int:
    return sum(1 for ch in value if "\uac00" <= ch <= "\ud7a3")


def text_from_docx(path: Path) -> str:
    with zipfile.ZipFile(path) as zf:
        xml = zf.read("word/document.xml")
    root = ET.fromstring(xml)
    paragraphs: list[str] = []

    for paragraph in root.findall(".//w:p", NS):
        chunks: list[str] = []
        for node in paragraph.iter():
            if node.tag == f"{{{NS['w']}}}t" and node.text:
                chunks.append(node.text)
            elif node.tag == f"{{{NS['w']}}}tab":
                chunks.append("\t")
            elif node.tag == f"{{{NS['w']}}}br":
                chunks.append("\n")
        line = repair_mojibake("".join(chunks).strip())
        if line:
            paragraphs.append(line)

    return "\n".join(paragraphs)


def col_index(cell_ref: str) -> int:
    letters = "".join(ch for ch in cell_ref if ch.isalpha())
    value = 0
    for ch in letters:
        value = value * 26 + ord(ch.upper()) - ord("A") + 1
    return value - 1


def shared_strings(zf: zipfile.ZipFile) -> list[str]:
    try:
        xml = zf.read("xl/sharedStrings.xml")
    except KeyError:
        return []
    root = ET.fromstring(xml)
    values: list[str] = []
    for item in root.findall(".//a:si", NS):
        texts = [node.text or "" for node in item.findall(".//a:t", NS)]
        values.append("".join(texts))
    return values


def workbook_sheets(zf: zipfile.ZipFile) -> list[tuple[str, str]]:
    workbook = ET.fromstring(zf.read("xl/workbook.xml"))
    rels = ET.fromstring(zf.read("xl/_rels/workbook.xml.rels"))
    rel_map = {
        rel.attrib["Id"]: rel.attrib["Target"]
        for rel in rels
    }
    sheets: list[tuple[str, str]] = []
    for sheet in workbook.findall(".//a:sheet", NS):
        name = sheet.attrib["name"]
        rel_id = sheet.attrib[f"{{{NS['r']}}}id"]
        target = rel_map[rel_id].lstrip("/")
        if not target.startswith("xl/"):
            target = f"xl/{target}"
        sheets.append((name, target))
    return sheets


def rows_from_xlsx(path: Path) -> dict[str, list[list[str]]]:
    with zipfile.ZipFile(path) as zf:
        strings = shared_strings(zf)
        sheets = workbook_sheets(zf)
        workbook_rows: dict[str, list[list[str]]] = {}

        for sheet_name, sheet_path in sheets:
            root = ET.fromstring(zf.read(sheet_path))
            rows: list[list[str]] = []
            for row in root.findall(".//a:row", NS):
                cells: dict[int, str] = {}
                for cell in row.findall("a:c", NS):
                    ref = cell.attrib.get("r", "")
                    idx = col_index(ref) if ref else len(cells)
                    value_node = cell.find("a:v", NS)
                    inline_node = cell.find("a:is/a:t", NS)
                    value = ""
                    if inline_node is not None and inline_node.text:
                        value = inline_node.text
                    elif value_node is not None and value_node.text is not None:
                        raw = value_node.text
                        if cell.attrib.get("t") == "s":
                            value = strings[int(raw)]
                        else:
                            value = raw
                    cells[idx] = repair_mojibake(value.strip())

                if cells:
                    max_idx = max(cells)
                    rows.append([cells.get(i, "") for i in range(max_idx + 1)])
            workbook_rows[sheet_name] = rows

    return workbook_rows


def split_descriptive_questions(text: str) -> list[str]:
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    korean_lines: list[str] = []
    in_korean_section = False
    for line in lines:
        if "한글버전" in line:
            in_korean_section = True
            continue
        if "영문버전" in line:
            break
        if in_korean_section:
            korean_lines.append(line)

    if korean_lines:
        lines = korean_lines

    questions: list[str] = []
    current: list[str] = []
    question_start = re.compile(r"^(?:\d+[\).]|Q\d+|문항\s*\d+|문제\s*\d+)", re.IGNORECASE)

    for line in lines:
        if question_start.match(line) and current:
            questions.append("\n".join(current).strip())
            current = [line]
        else:
            current.append(line)
    if current:
        questions.append("\n".join(current).strip())

    return questions


def build_multiple_choice_records(xlsx_rows: dict[str, list[list[str]]]) -> list[dict[str, str]]:
    records: list[dict[str, str]] = []
    mc_idx = 1

    for sheet_name, rows in xlsx_rows.items():
        current_part = ""
        current_question = ""
        current_options: list[str] = []
        current_source_values: list[str] = []

        def flush() -> None:
            nonlocal mc_idx, current_question, current_options, current_source_values
            if not current_question:
                return
            records.append({
                "question_id": f"MC{mc_idx:02d}",
                "question_type": "객관식",
                "part": current_part,
                "question": current_question,
                "choices": "\n".join(
                    f"{chr(65 + idx)}. {choice}" for idx, choice in enumerate(current_options)
                ),
                "source_file": f"Q&A.xlsx:{sheet_name}",
                "source_values": "; ".join(value for value in current_source_values if value),
            })
            mc_idx += 1
            current_options = []
            current_source_values = []

        for row in rows:
            values = row + ["", "", ""]
            first, question, option = values[0].strip(), values[1].strip(), values[2].strip()
            if first == "분야" and question == "문제":
                continue
            if not question or not option:
                continue

            starts_new_question = question != current_question
            if starts_new_question:
                flush()
                current_question = question
                current_options = []
                current_source_values = []
                if first and not first.isdigit():
                    current_part = first

            current_options.append(option)
            if first.isdigit():
                current_source_values.append(first)

        flush()

    return records


def build_question_master(docx_text: str, xlsx_rows: dict[str, list[list[str]]]) -> list[dict[str, str]]:
    records: list[dict[str, str]] = []
    parts = ["소화기", "순환기", "호흡기", "신장", "내분비"]

    descriptive = split_descriptive_questions(docx_text)[:10]
    for idx, question in enumerate(descriptive, start=1):
        part = parts[(idx - 1) // 2] if idx <= 10 else ""
        records.append({
            "question_id": f"SA{idx:02d}",
            "question_type": "서술형",
            "part": part,
            "question": question,
            "choices": "",
            "source_file": "Q&A.docx",
            "source_values": "",
        })

    records.extend(build_multiple_choice_records(xlsx_rows))

    return records


def write_csv(path: Path, rows: list[dict[str, str]]) -> None:
    fieldnames = [
        "question_id",
        "question_type",
        "part",
        "question",
        "choices",
        "source_file",
        "source_values",
    ]
    with path.open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def build_prompt_text() -> str:
    original_prompt = ROOT.parent / f"{ROOT.name}_backup" / "data" / "prompt_extracted.txt"
    if original_prompt.exists():
        base_text = original_prompt.read_text(encoding="utf-8-sig")
    else:
        base_text = text_from_docx(ROOT / "PROMPT.docx")
    base_text = re.sub(r"\*\*(.*?)\*\*", r"\1", base_text)

    additional_rules = """FORMAT CLEANUP RULES
Keep the original answer structure, section order, and helpful section icons from the student prompt.
Emoji section markers are allowed when they improve readability, but do not use Markdown syntax.
Do not use Markdown heading marks, double asterisks for bold text, backticks, fenced code blocks, Markdown tables, block quotes, or Markdown links.
Keep section labels readable in plain text. Examples: 🧠 핵심 요약, 🔎 단계적 추론, ✅ 선택지 분석, 🎯 최종 답안, 🔁 자기 검증, 💡 시험 팁.
Avoid long bullet-heavy formatting. Prefer short paragraphs or simple line breaks.

SYMBOL AND FORMULA READABILITY RULES
Write medical symbols, ions, and formulas in plain readable text for Word export.
Use Ca2+, HCO3-, Na+, K+, Cl-, CO2, O2, pH, GFR, PaO2, PaCO2.
Do not use LaTeX, dollar-delimited math, caret/braces notation, or subscript markup.
Avoid forms such as $Ca^{2+}$, Ca^{2+}, HCO_3^-, or O_2.
For arrows and causal flow, simple arrows are allowed: receptor → signal → effector → outcome.
If a formula is complex, explain it in words first and then provide a simple plain-text expression.

WORD EXPORT LENGTH RULE
Keep the answer concise enough that one model answer can fit on one printed evaluation page when possible.
Do not remove essential mechanisms or scoring points only to make the answer shorter."""

    return "\n\n".join([
        "ORIGINAL STUDENT PROMPT",
        base_text.strip(),
        "ADDITIONAL OUTPUT RULES",
        additional_rules.strip(),
    ])


def main() -> None:
    DATA_DIR.mkdir(exist_ok=True)

    prompt_text = build_prompt_text()
    qa_docx_text = text_from_docx(ROOT / "Q&A.docx")
    qa_xlsx_rows = rows_from_xlsx(ROOT / "Q&A.xlsx")
    question_master = build_question_master(qa_docx_text, qa_xlsx_rows)

    (DATA_DIR / "prompt_extracted.txt").write_text(prompt_text, encoding="utf-8")
    (DATA_DIR / "qa_docx_extracted.txt").write_text(qa_docx_text, encoding="utf-8")
    (DATA_DIR / "qa_xlsx_extracted.json").write_text(
        json.dumps(qa_xlsx_rows, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    (DATA_DIR / "questions_master.json").write_text(
        json.dumps(question_master, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    write_csv(DATA_DIR / "questions_master.csv", question_master)

    print(f"prompt_chars={len(prompt_text)}")
    print(f"docx_question_blocks={len(split_descriptive_questions(qa_docx_text))}")
    print(f"xlsx_sheets={', '.join(qa_xlsx_rows)}")
    print(f"master_records={len(question_master)}")
    print(f"output_dir={DATA_DIR}")


if __name__ == "__main__":
    main()
