# D-SPARK answer-generation app

The app can be run and its inputs checked from this folder alone.

## Folder contents

- `dashboard/`
  - React/Vite app that generates the LLM responses
  - run the app from here
- `data/`
  - extracted prompt, master list of the 35 items (CSV/JSON), model settings
- `scripts/`
  - script that re-creates `data/` from the original Word/Excel files
- `PROMPT.docx`
  - original prompt document, kept unchanged
- `extra_prompt.docx`
  - additional prompt used for the runs, which prohibits Markdown and LaTeX output
- `Q&A.docx`
- `Q&A.xlsx`
  - original item files

## How to run

```powershell
cd dashboard
npm install
npm run dev
```

Open `http://localhost:3000` in a browser.

## Notes

- `.env.local` contains the API keys; never share or upload it.
- Before running, place a `.env.local` file with real API keys in `dashboard/`.

```text
# In the actual run environment, put dashboard/.env.local here.
```

- `node_modules/` is created by installation and does not need to be shared.
- The app reads `../data/questions_master.csv` and `../data/prompt_extracted.txt`.
- Re-running `scripts/extract_research_inputs.py` re-creates `data/prompt_extracted.txt`, using `extra_prompt.docx` first if it exists.

## Main outputs

- `Export XLSX`: Excel file with all LLM responses
- `Export CSV`: long-format CSV backup
- `Word Blinded`: for student rating, models masked as Model A/B/C
- `Word Named`: for faculty and archiving, with actual model names

## Word output format

- Each item is printed as a 4-page set.
- Page 1: item and options
- Page 2: response of Model A (or the first actual model)
- Page 3: response of Model B (or the second actual model)
- Page 4: response of Model C (or the third actual model)
- The item and options are not repeated on the response pages.
- Margins, line spacing, and paragraph spacing are reduced so that each page fits on one sheet where possible.
