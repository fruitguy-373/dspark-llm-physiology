# D-SPARK Research Setup Notes

## Step 1. Question And Prompt Sources

- Prompt source: `PROMPT.docx`
- Descriptive questions source: `Q&A.docx`
- Multiple-choice questions source: `Q&A.xlsx`
- Extracted prompt: `data/prompt_extracted.txt`
- Extracted question master:
  - `data/questions_master.csv`
  - `data/questions_master.json`

The current master file contains 35 questions:

- 10 descriptive questions
- 25 multiple-choice questions
- 5 physiology parts, 7 questions each

The part distribution is:

- 소화기: 7
- 순환기: 7
- 호흡기: 7
- 신장: 7
- 내분비: 7

## Step 2. Primary Model Conditions

Primary experiment models:

| Provider | Display name | API model |
| --- | --- | --- |
| OpenAI | GPT-4o | `gpt-4o` |
| Google | Gemini 3 Pro | `gemini-3-pro-preview` |
| Anthropic | Claude Sonnet 4.5 | `claude-sonnet-4-5-20250929` |

Recommended first-run settings:

- `temperature`: 0.2
- `max_output_tokens`: 4096
- `run_number`: 1
- Parallel model calls: yes

Environment variables needed:

- `OPENAI_API_KEY`
- `GEMINI_API_KEY`
- `ANTHROPIC_API_KEY`

Notes:

- The email mentions "Gemini 3.1 Pro"; official Gemini API docs currently list `gemini-3-pro-preview` for Gemini 3 Pro.
- The local model idea is optional and is not included in the first 35-question primary experiment.
