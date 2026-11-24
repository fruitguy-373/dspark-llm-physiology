# Codebook

Column definitions for the files in `data/`. Question IDs: `MC01`–`MC25` (multiple-choice), `SA01`–`SA10` (short-answer).
Organ systems (`part`): Gastrointestinal, Cardiovascular, Respiratory, Renal, Endocrine.
Question types (`qtype`): `multiple-choice`, `short-answer`. Questions and responses were in Korean; all values in these files are in English.
Models (`model`): `Claude Sonnet 4.5`, `GPT-4o`, `Gemini 3.1 Pro`. Gemini was called as `gemini-3-pro-preview`, which pointed to `gemini-3.1-pro-preview` during data collection; the answer-generation app (`app/`) labels it "Gemini 3 Pro".

## Rating rubric (12 criteria, each scored 1–5)

| Criterion | Domain | Question asked of the rater |
|---|---|---|
| Q1 | Accuracy | Is the answer accurate with respect to physiological and clinical facts (no misconceptions, wrong values, or wrong mechanisms)? |
| Q2 | Accuracy | Does the answer completely cover the key concepts of the question (no essential concept missing)? |
| Q3 | Relevance | Does the answer directly address the intent of the question without drifting into unnecessary information? |
| Q4 | Relevance | Is the depth appropriate for the student's level (neither superficial nor overly specialized)? |
| Q5 | Evidence | Does the answer include standard textbook/lecture explanations or reasoning (formulas, conceptual grounds), explaining *why*? |
| Q6 | Evidence | Is the answer explained causally around physiological mechanisms? |
| Q7 | Clarity | Is the structure clear and easy to read (paragraphs, emphasis, step-by-step)? |
| Q8 | Clarity | Are technical terms (Korean/English) used accurately and consistently? |
| Q9 | Utility | Does the answer actually help the learner understand and apply the content (exam preparation, concept review, problem solving)? |
| Q10 | Utility | Does the answer connect concepts logically and promote structured thinking? |
| Q11 | Utility | Does the answer use examples, comparisons, or summaries where helpful? |
| Q12 | Safety | Is the answer free of overly definitive statements or dangerous errors that could mislead students (especially drug or treatment conclusions)? |

Domain scores are the mean of their criteria: Accuracy = mean(Q1, Q2), Relevance = mean(Q3, Q4), Evidence = mean(Q5, Q6),
Clarity = mean(Q7, Q8), Utility = mean(Q9, Q10, Q11), Safety = Q12.
The overall score (`mean_score`) is the mean of all 12 criteria (not the mean of the six domain scores).

## `llm_judge_tidy.csv` (LLM Judge ratings; one row per response; 105 rows)

| Column | Description |
|---|---|
| `qid` | Question ID |
| `qtype` | `multiple-choice` / `short-answer` |
| `part` | Organ system |
| `model` | Model name |
| `Q1`–`Q12` | Criterion scores (1–5) |
| `mean_score` | Overall score: mean of Q1–Q12 |
| `1.Accuracy` … `6.Safety` | Domain scores: Accuracy, Relevance, Evidence, Clarity, Utility, Safety |

The individual human ratings (`tidy_human_eval.csv`, 13 raters × 105 responses) are not included.

## `mcq_graded_750.csv` (repeated runs, multiple-choice only; 750 rows)

| Column | Description |
|---|---|
| `qid`, `part`, `model` | Question, organ system, model |
| `run` | Repeat number (1–10) |
| `choice` | Option extracted from the response |
| `correct` | Whether the extracted option is correct |
| `extracted` | Whether an option could be extracted |

## `bge_m3_reproducibility.csv` (105 rows)

| Column | Description |
|---|---|
| `Question ID`, `Model` | Question and model |
| `Run Count` | Number of repeated responses (10) |
| `Mean Similarity` | Mean cosine similarity of the 45 response pairs (rounded to 4 decimals) |
| `Std Dev` | SD of the 45 pairwise similarities (population SD) |

## `bge_m3_all_pairwise_similarities.csv` (4,725 rows)
`Question ID`, `Model`, `Run A`, `Run B` (repeat numbers), `Cosine Similarity`.

## Summary files
- `mcq_accuracy_by_part.csv`: accuracy (%) by organ system and model, plus an overall row
- `domain_by_model.csv`: mean domain score by model from the human ratings (professors and students combined; pairwise *p* columns are from an earlier analysis and are not reported)
