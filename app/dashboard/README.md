# D-SPARK Physiology Model Comparison Dashboard

This contains everything you need to run your app locally.

## Run Locally

**Prerequisites:**  Node.js


1. Install dependencies:
   `npm install`
2. Set API keys in `.env.local`:
   - `OPENAI_API_KEY`
   - `GEMINI_API_KEY`
   - `ANTHROPIC_API_KEY`

   ```text
   # 실행 전 실제 dashboard/.env.local 파일을 이 위치에 배치합니다.
   ```
3. Run the app:
   `npm run dev`

The app calls model providers through the local Vite `/api/model-response` proxy so API keys are not injected into the browser bundle.

## Research Workflow

1. Start the local app with `npm run dev`.
2. Open `http://localhost:3000`.
3. Confirm that the 35-question set is loaded from `../data/questions_master.csv`.
4. Use `Run Selected` for a single question test.
5. Use `Run All 35 Questions` for the full 35 questions x 3 models run.
6. If any model call fails, use `Retry Failed` to rerun only failed rows.
7. Export final outputs:
   - `Export XLSX`: real Excel workbook for answer collection
   - `Export CSV`: long-format CSV backup
   - `Word Blinded`: student evaluation Word file using Model A/B/C
   - `Word Named`: instructor/archive Word file using actual model names

Batch CSV columns:

```text
run_number, question_id, question_type, part, question, choices, model, blinded_model_code, answer, status, timestamp
```
