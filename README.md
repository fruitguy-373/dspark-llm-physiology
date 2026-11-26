# D-SPARK: Comparison of three large language models on physiology questions

Analysis code and data for the manuscript *[title to be added]*.

Three LLMs (Gemini 3.1 Pro, Claude Sonnet 4.5, GPT-4o) answered 35 physiology questions (25 multiple-choice, 10 short-answer) in Korean.
Responses were rated by 3 physiology professors, 10 fourth-year medical students in a six-year medical program, and an LLM Judge (GPT-5.5 Thinking) using a 12-criterion rubric (6 domains, 5-point scale).
Each question was answered 10 times per model; the first run was rated, and all 10 runs were used to assess multiple-choice accuracy and response reproducibility.

> **Question texts and the multiple-choice answer key** are in Supplementary Table 1 of the article.
> **Not included:** model responses and the individual human ratings (professor and student raters).
> Files in `data/` refer to questions by ID (e.g., `MC01`, `SA01`); the question files used by the answer-generation app are in `app/`.

## How the data were produced

1. **Responses.** A local web application (`app/`; implemented by Chaeyoung Yi) sent each of the 35 questions to the three models through their official APIs
   (same system prompt, temperature 0.2, maximum 4,096 tokens) and exported the results.
   All 35 questions were run 10 times per model (`Run All 35 Questions` run 10 times; 1,050 responses).
   The first run (105 responses = 35 questions × 3 models) was used for rating, and all 10 runs were used
   for multiple-choice accuracy and response reproducibility.
   Gemini was called with the model ID `gemini-3-pro-preview`, which Google has pointed to `gemini-3.1-pro-preview` since 9 March 2026,
   so the Gemini responses (generated 8–14 May 2026) came from Gemini 3.1 Pro. The app and its exports label this model "Gemini 3 Pro".
2. **Ratings.** Professors, students, and the LLM Judge rated the 105 responses with model names masked (Model A/B/C).
   The LLM Judge ratings are in `llm_judge_tidy.csv`; the individual human ratings are not included.
3. **Multiple-choice grading.** The answer key (Supplementary Table 1) was confirmed by the research team against physiology textbooks.
   The selected option was extracted from each of the 10 repeated responses with a rule-based pattern matcher
   (`python/extract_mcq_choice.py`) and compared with the key → `mcq_graded_750.csv`.
4. **Reproducibility.** BGE-M3 cosine similarity of all response pairs (`python/bge_m3_reproducibility.ipynb`).

Step 1 can be repeated with the app in `app/` (own API keys required). Steps 2–4 require the model responses, which are not public.

## Contents

```
R/                     statistical analyses and figures (R)
  00_setup.R           shared settings (colors, order, theme, output)
  helpers_evaluator.R  shared functions for rater-group analyses
  results_numbers.R    all numbers reported in the Results → output/tables/
  fig_*.R              one script per figure → output/png, pdf, tiff
python/
  bge_m3_reproducibility.ipynb   BGE-M3 response similarity (Google Colab, GPU)
  extract_mcq_choice.py          rule used to extract multiple-choice answers
app/                   answer-generation web application (React/Vite; see app/README.md)
data/                  input data (see below; column definitions in CODEBOOK.md)
CODEBOOK.md            rubric and column definitions
CITATION.cff           how to cite
```

## Figures and tables in the manuscript

| Manuscript | Content | Script | Output name |
|---|---|---|---|
| Figure 2 | Domain scores by model | `fig_domain_by_model.R` | `domain_by_model` |
| Figure 3 | Mean scores by rater group and agreement between groups | `fig_evaluator_agreement.R` | `evaluator_agreement_ci` |
| S Figure 1 | Multiple-choice accuracy by organ system | `fig_accuracy_by_part.R` | `accuracy_by_part` |
| S Figure 2 | Overall score distribution by model: human evaluation vs LLM Judge | `fig_overall_scores.R` | `overall_scores_human_judge` |
| S Figure 3 | Score distribution by rater group | `fig_scores_by_evaluator.R` | `scores_by_evaluator_group` |
| S Figure 4 | LLM Judge − human score difference by domain | `fig_judge_vs_human.R` | `judge_vs_human_by_domain` |
| S Figure 5 | Reproducibility of 10 repeated responses (BGE-M3) | `fig_reproducibility.R` | `reproducibility_bge_m3` |
| S Table 5 | Scores and multiple-choice accuracy by model | `results_numbers.R` | `tables/table_model_summary.csv` |
| S Table 6 | Domain scores by model | `results_numbers.R` | `tables/results_numbers.csv` |
| Results text | All reported numbers | `results_numbers.R` | `tables/results_numbers.csv`, `tables/domain_lmm_posthoc.csv` |

Figure 1 (study flow) and the other supplementary tables (questions, model selection, prompts, response examples) were not made with code.

## How to reproduce

**R** (tested with R 4.6.0; packages ggplot2, patchwork, lme4, lmerTest, geepack; full session in `R/sessionInfo.txt`)

1. Open `dspark-llm-physiology.Rproj` in RStudio.
2. Install packages once: `install.packages(c("ggplot2", "patchwork", "lme4", "lmerTest", "geepack"))`
3. Source each `R/fig_*.R` for the figures and `R/results_numbers.R` for the reported numbers.

Because the individual human ratings are not included, only some scripts run with the files in `data/`:

| Script | Runs with `data/` | Manuscript |
|---|---|---|
| `fig_domain_by_model.R` | Yes (uses the summary file `domain_by_model.csv`) | Figure 2 |
| `fig_accuracy_by_part.R` | Yes | S Figure 1 |
| `fig_reproducibility.R` | Yes | S Figure 5 |
| `fig_evaluator_agreement.R`, `fig_overall_scores.R`, `fig_scores_by_evaluator.R`, `fig_judge_vs_human.R`, `results_numbers.R` | No (need the human ratings `tidy_human_eval.csv`) | Figure 3, S Figures 2, 3, 4, Results |

The code for these analyses is included so that the methods can be checked.

**Answer-generation app** — see `app/README.md` (Node.js; API keys for OpenAI, Google, and Anthropic are required).

**Python** — `python/bge_m3_reproducibility.ipynb` computes `data/bge_m3_reproducibility.csv` and
`data/bge_m3_all_pairwise_similarities.csv` from the repeated responses. It requires the response files,
which are not public; the run record is in `data/bge_m3_run_info.txt` and versions in `python/requirements.txt`.

## Data

| File | Description | Rows |
|---|---|---|
| `llm_judge_tidy.csv` | LLM Judge ratings of the 105 rated responses (12 criteria, 6 domain scores, overall score) | 105 |
| `mcq_graded_750.csv` | Multiple-choice answers from repeated runs (25 questions × 3 models × 10 runs): extracted choice and correctness | 750 |
| `mcq_accuracy_by_part.csv` | Multiple-choice accuracy by organ system and model | 6 |
| `domain_by_model.csv` | Mean domain scores by model from the human ratings (summary; used for Figure 2) | 6 |
| `bge_m3_reproducibility.csv` | Mean BGE-M3 cosine similarity of the 45 response pairs per question and model | 105 |
| `bge_m3_all_pairwise_similarities.csv` | Pairwise BGE-M3 cosine similarities | 4,725 |
| `bge_m3_run_info.txt` | Software versions and settings of the BGE-M3 run | – |

## Citation

[Add manuscript citation and DOI.]
