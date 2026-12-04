# GradePilot AI — hackathon demo guide

Everything runs on this laptop. Grading uses a local Ollama model; nothing is sent to a cloud AI.
The separate `/api/chat` assistant is unrelated to grading and is not needed for the demo.

## 1. Five minutes before you present

```powershell
cd C:\Users\yatin\Downloads\nlphackathon\miniproj-arpan-main

# 1. Is Ollama running and is the model installed?
ollama list                      # expect qwen3:4b
ollama serve                     # only if it is not already running (Ollama app also starts it)

# 2. Start the whole app (checks Ollama + model first)
.\start-gradepilot.ps1
```

The script prints the backend URL, the health URL and the frontend URL, then runs both servers.
If it stops with "Model 'qwen3:4b' is not installed", run `ollama pull qwen3:4b` (about 2.5 GB) —
the script never downloads models by itself.

Health check in a second terminal:

```powershell
$body = @{ identifier = "teacher1"; password = "Password@123" } | ConvertTo-Json
$token = (Invoke-RestMethod -Method Post -Uri http://localhost:4000/api/auth/login -ContentType "application/json" -Body $body).token
Invoke-RestMethod -Uri http://localhost:4000/api/grading/health -Headers @{ Authorization = "Bearer $token" } | ConvertTo-Json -Depth 4
```

Expect `ok: true`, `model: "qwen3:4b"`, `modelAvailable: true`.
The Grading Studio shows the same status as a banner: **Local AI ready · qwen3:4b**.

Sign in as **teacher1 / Password@123** (other accounts: `DEMO_LOGINS.txt`).
The login screen pre-fills demo credentials and shows the hint only in a development build
(`npm run dev`); a production build starts with empty fields unless
`VITE_SHOW_DEMO_CREDENTIALS=true` is set at build time.

Warm the model once before the audience arrives: grade one answer. The first call after a cold
start loads the model and is slower (~2–3 min); later calls are faster because the model stays
warm for 10 minutes.

## 2. The demo script (about 10 minutes)

| # | What you show | Where |
| --- | --- | --- |
| 1 | Sign in as a teacher | Login screen |
| 2 | Assessment + rubric creation | **New assessment** tab: title, question, five criteria, marks |
| 3 | The studio picks up the new rubric | **Evaluate** tab, assessment selector |
| 4 | Paste a student answer, run grading | **Evaluate** → *Evaluate answer* (~1–2 min on CPU) |
| 5 | Criterion breakdown with evidence | Result card |
| 6 | Strengths, missing concepts, constructive feedback | Result card |
| 7 | Review reasons when the answer needs a decision | Yellow "Needs a teacher decision" panel with concrete reasons |
| 8 | Approve the AI score, or override it with your own feedback | **Teacher review** card |
| 9 | AI score preserved next to the approved score | Result card, **Submissions** drawer, "Score audit trail" |
| 10 | History: search, filter by status, open details | **Submissions** tab |
| 11 | CSV bulk grading with progress and per-row errors | **Bulk CSV** tab, upload `scripts/demo-answers.csv` |
| 12 | Export the graded batch | **Batch results** → *Export results* |
| 13 | Overview: pending reviews and class average | Stats strip at the top of the Grading Studio |
| 14 | Correct a criterion mark and approve it | **Submissions** → *Review & correct*: edit a criterion, the total recalculates, then *Save corrections* / *Approve corrected result* |
| 15 | AI score stays on record after the correction | Same drawer: **AI score** vs **Teacher approved**, plus the review history entries with changed criteria and reason |
| 16 | Hindi grading | **Evaluate** with a Hindi assessment (`[HI] …`), paste a Devanagari answer → Hindi feedback and Hindi evidence quotes |
| 17 | Mixed Hindi-English answer | Paste "जल चक्र में evaporation होता है, फिर condensation से बादल बनते हैं…" → same rubric, English terms accepted |

While CSV grading runs, talk about the architecture instead of watching the bar: one local model,
sequential calls (one answer at a time), server-side score summation, deterministic review rules.

### Suggested answers for step 4

- **Full credit:** "Plants use sunlight, water and carbon dioxide to make glucose and release oxygen."
  → 5/5, no review flag.
- **Needs review:** "Plants use sunlight, but they do not need water or carbon dioxide and never
  release oxygen." → low score **and** a `contradictory_statement` review reason.
- **Incomplete:** "Photosynthesis makes food." → short-answer review reason.
- **Hindi:** "प्रकाश संश्लेषण में पौधे सूर्य के प्रकाश की ऊर्जा से कार्बन डाइऑक्साइड और पानी को
  ग्लूकोज़ में बदलते हैं और ऑक्सीजन छोड़ते हैं।" → rubric marks with Devanagari evidence and Hindi
  feedback. Hindi answers take longer on CPU than English ones (larger output budget).
- **Mixed:** "जल चक्र में evaporation होता है, फिर condensation और वर्षा होती है।" → English science
  terms inside a Hindi sentence are accepted, feedback follows the dominant language.

## 3. Demo data

- `scripts/demo-answers.csv` — four rows: two strong answers, one empty answer (fails alone, the
  batch continues) and one duplicated student ID (graded but flagged for review).
- `scripts/grading-reference.json` — 20 teacher-scored answers used for the accuracy measurement.
- Seeded accounts, classes and marks come from `npm run db:setup` (see `DEMO_LOGINS.txt`).

The Bulk CSV screen accepts the header `student_id,student_name,answer`; only `answer` is required.
Limits: 100 rows, 12,000 characters per answer, 2 MB per file.

## 4. If something goes wrong

| Symptom | What to do |
| --- | --- |
| Banner: "Local AI is unavailable…" | Start the Ollama app (or `ollama serve`), press **Recheck**. |
| Banner: "The configured AI model is not installed…" | `ollama pull qwen3:4b`, then restart the backend. |
| Evaluation fails with a timeout (504) | The machine is loaded. Try a shorter answer or run `qwen2.5:3b`: set `OLLAMA_MODEL=qwen2.5:3b` before starting. |
| CSV row fails | Read the per-row message — the other rows are already saved. Re-upload only the failed rows. |
| 429 "A grading request from this account is already running" | One grading call per teacher at a time is deliberate. Wait for the running answer to finish. |
| Hindi answer takes longer than English | Expected: Devanagari needs a larger output budget. If it still times out, raise `OLLAMA_TIMEOUT_MS` (for example `600000`). |
| Hindi JSON error (502 malformed JSON) | Check the backend was restarted after a Hindi change; a truncated reply is retried once automatically. |
| Blank page after a code change | Vite rebuilds automatically; reload the tab. |

## 4b. Public dataset evidence (if a judge asks for real data)

The 20-answer set above is teacher-written. The project also runs against **SciEntsBank**
(SemEval-2013 Task 7, CC-BY-4.0, downloaded from Hugging Face), a genuine science short-answer
corpus with human verdicts:

- `datasets/README.md` — provenance, licence, preprocessing, and the documented rubric adapter.
- `scripts/public-dataset-report.md` — the measured agreement (exact agreement, ordinal MAE, QWK,
  latency, review-flag rate) with the per-answer results in `scripts/public-dataset-results.json`.

Say clearly that SciEntsBank ships a reference answer but no teacher rubric, so the rubric is
derived from that reference answer, and that the result measures verdict agreement rather than
rubric-writing quality.

## 5. Claims you can defend

- Grading accuracy with `qwen3:4b`: mean absolute error **0.10 marks / 5**, 90 % exact agreement and
  100 % within one mark on 20 teacher-scored answers (`scripts/grading-model-comparison.md`). Say that
  it is a 20-answer measurement on this laptop, not a general benchmark.
- Local-only grading: no cloud key is used by the grading path; the browser never talks to Ollama.
- Teacher control: the AI score and the teacher-approved score are stored separately, and every
  review is recorded.
- Review flags: deterministic rules, not the model's opinion — see `LOCAL_AI_SETUP.md` §8a.

Do not claim accuracy beyond the measured 20-answer set and the SciEntsBank sample, and do not
claim the model understands long essays: it grades short answers against the rubric it is given.
