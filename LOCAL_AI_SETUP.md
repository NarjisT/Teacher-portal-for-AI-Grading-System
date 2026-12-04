# GradePilot AI — Local AI setup (Ollama, no cloud)

GradePilot AI grades short answers with a model running on **your own computer** through
[Ollama](https://ollama.com). No Gemini, OpenAI or other cloud AI is used for grading, and the
browser never talks to Ollama directly — every request goes through the Express backend.

The separate in-app chat assistant still uses its own provider and is unrelated to grading.

---

## 1. Install Ollama (Windows 11)

1. Download and run the installer: <https://ollama.com/download/windows>
2. The desktop app starts the local server automatically. If it is not running:

```powershell
ollama serve
```

3. Verify the server answers:

```powershell
curl http://127.0.0.1:11434/api/tags
```

## 2. Download the grading model

The project targets **qwen3:4b** (about 2.5 GB):

```powershell
ollama pull qwen3:4b
ollama list
```

This README never pulls a model for you, and neither does the startup script — large downloads
are always your decision.

> **Already have a smaller model?** You can use it without changing code:
> `$env:OLLAMA_MODEL="qwen2.5:3b"`. The health indicator and errors always report the model that
> is actually configured, so nothing is silently substituted.

## 3. Configure the backend

Copy the example file and check the AI section:

```powershell
Copy-Item backend\.env.example backend\.env
```

```dotenv
AI_PROVIDER=ollama
OLLAMA_BASE_URL=http://127.0.0.1:11434
OLLAMA_MODEL=qwen3:4b
OLLAMA_TIMEOUT_MS=180000
```

Keep the real values out of the frontend: only the backend reads these. The health endpoint returns
the provider name, the model name and whether Ollama/the model are reachable — never secrets,
prompts or API keys.

## 4. Database setup

```powershell
npm install
npm run db:setup        # prisma db push + seed (creates backend/prisma/dev.db)
```

Seeded logins: `teacher1` … `teacher4`, password `Password@123`.

## 5. Start the application

One command (checks Ollama and the model first, then starts backend + frontend):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\start-gradepilot.ps1
```

Or by hand:

```powershell
# terminal 1 — backend on :4000
npm run dev:backend

# terminal 2 — frontend (Vite prints the port, usually :5173)
npm run dev:frontend
```

The script refuses to start when Ollama is stopped or the configured model is missing, and prints
`ollama pull qwen3:4b` instead of downloading it.

## 6. Check the grading health endpoint

```powershell
curl http://localhost:4000/api/grading/health
```

```json
{
  "ok": true,
  "backend": "ok",
  "provider": "ollama",
  "model": "qwen3:4b",
  "modelAvailable": true,
  "ollama": { "reachable": true, "availableModels": ["qwen3:4b"], "error": null }
}
```

The endpoint is teacher/admin only (401 signed out, 403 for students). The AI Grading Studio shows
the same status as a banner above the tabs:

| Situation | Message |
| --- | --- |
| Ollama stopped | Local AI is unavailable. Please start Ollama and ensure the selected model is installed. |
| Model missing | The configured AI model is not installed. Run ollama pull `<model>`. |
| Ready | Local AI ready · `<model>` |

## 7. Use the studio

1. Sign in as `teacher1` and open **AI Grading Studio**.
2. **Evaluate** — pick an assessment, enter the student, paste the answer, run the evaluation.
   The rubric, per-criterion evidence, score, missing concepts and feedback come back from the model.
3. **Teacher review** — approve the AI score or override marks/feedback. The original AI score and the
   AI feedback are preserved; the teacher-approved score and the teacher's own feedback are stored
   alongside them.
4. **Submissions** — search and filter saved evaluations, and read the exact reasons a result was
   flagged for review.
5. **Bulk CSV** — upload `student_id,student_name,answer`, grade rows one at a time with live progress,
   stop after the current answer, read per-row failures, and export results (including review flags).

## 8. How grading is computed

- The model scores **each rubric criterion independently** and quotes evidence.
- The model never computes the total: the backend sums validated `awardedMarks`
  (`backend/src/services/gradingEngine.ts`).
- Invalid output is **rejected**, not clamped: scores outside `0..maxMarks`, missing/duplicate
  criteria, unknown criteria, a rubric total that differs from the assessment maximum, or empty
  feedback all fail validation. Malformed JSON is retried once, then reported as an error.
- Student answers are treated as untrusted data; instructions inside an answer are ignored.

Error mapping: `503` Ollama unreachable or model missing · `504` request timeout · `502` malformed or
empty model output · `400` bad request body.

## 8a. Review flags (`needsTeacherReview`)

Small models are unreliable judges of their own uncertainty — `qwen2.5:3b` never set the flag in 20
reference answers. The backend therefore decides whether a teacher must look at a result using
**deterministic rules** in `backend/src/services/reviewRules.ts`, and treats the model's own flag as
only one more signal:

| Reason code | Trigger |
| --- | --- |
| `answer_too_short` | Fewer than 6 words — cannot evidence every criterion |
| `ambiguous_language` | "not sure", "don't know", "I guess", "probably", … |
| `contradictory_statement` | A negation directly before a rubric keyword ("do not need water") |
| `weak_evidence` | Marks awarded with empty/placeholder evidence |
| `evidence_not_grounded` | Cited evidence shares no term with the student's answer |
| `zero_marks_with_evidence` | 0 marks, but the cited evidence uses that criterion's own terms |
| `suspicious_high_score` | ≥90 % awarded while concepts are listed missing, or from a very short answer |
| `output_recovered` | The score came from a retry, or the JSON had to be repaired |
| `duplicate_student_id` | CSV import where the same student ID appears more than once |
| `model_uncertain` | The model itself asked for review |

A clean, well-evidenced answer is not flagged; nothing is flagged automatically across the board.
Reasons are stored per submission (`reviewReasonsJson`), returned by the API as `reviewReasons`, and
shown in the studio, the history drawer and the CSV export, so teachers see *why* a result needs a
decision.

Review rules are covered by `backend/src/services/__tests__/reviewRules.test.ts` (normal, incomplete,
suspicious, weak-evidence, contradiction, retry and duplicate cases).

## 8b. Hindi and mixed-language grading

Assessments store two language settings (`Assessment.language`, `Assessment.feedbackLanguage`):
`auto` (default), `en` or `hi`. They are chosen in **New assessment → Answer language / Feedback
language**; `auto` detects the script of each answer.

- `backend/src/services/gradingPrompt.ts` → `detectAnswerLanguage()` counts Devanagari and Latin
  letters: Devanagari only = `hi`, Devanagari ≥ Latin = `hi`, otherwise `mixed`, no Devanagari = `en`.
  The detected language is stored on the submission (`answerLanguage`) and shown in the review panel.
- Only Hindi/mixed answers get `HINDI_ADDENDUM` appended to the system prompt. The English system
  prompt is byte-identical to the one used for the measured 20-answer benchmark.
- The addendum tells the model to grade the **original** text (never translate first), to accept
  Hindi science terms and English terms inside Hindi sentences, to tolerate spelling/matra mistakes
  when the meaning is clear, to quote evidence verbatim in the original script, and to keep every
  field short so the JSON stays complete on a CPU-only model.
- Feedback language follows the answer by default (`hi` answer → Hindi feedback, `mixed` → dominant
  language). A teacher can force English feedback per assessment.
- Hindi/mixed replies use a larger output budget (`maxPredict` 900 instead of the English 550),
  because Devanagari costs roughly two to three tokens per character; without it the JSON was
  truncated mid-object. English keeps the original budget.
- The grading engine still returns the same validated JSON structure, the same rubric, and the same
  deterministic review rules; nothing about the English path or the stored benchmark changed.

Measured Hindi results (dataset, per-category results and latency) live in `scripts/hindi-report.md`
with the raw rows in `scripts/hindi-eval-results.json`. The set is teacher-written and **synthetic** —
it is not a public corpus.

## 8c. Teacher correction workflow (`Review & correct`)

Teachers correct grading from the UI, and the server owns the arithmetic:

- **Where:** *Submission history* rows have a **Review & correct** button; the Evaluate result card
  has the same button (it jumps to the submission with the review panel open). The drawer shows the
  student, assessment, question, original answer, AI score, teacher score, criterion marks with
  evidence, missing concepts, AI feedback, review reasons, status and the review history.
- **Per-criterion edits:** each rubric criterion has a number input (0 … its own maximum). Invalid
  values (negative, above the maximum, non-numeric) block saving and are rejected again by the API.
  The total shown in the panel is a preview; `PATCH /api/grading/submissions/:id/review` recomputes it
  from the validated criterion marks (`criterionScores`), so a browser-supplied total is never trusted.
- **Actions:** *Approve AI result* (submits the AI marks unchanged), *Save corrections* (status
  `TEACHER_EDITED`, approval still pending), *Approve corrected result* (status `TEACHER_REVIEWED`,
  `approvedAt`/`approvedByUserId` set), *Reset to AI marks*.
- **Preservation:** `aiScore`, `criterionResultsJson`, `strengthsJson`, `missingConceptsJson` and
  `feedback` are never written by a review. Teacher marks live in `teacherCriteriaJson`, teacher text
  in `teacherFeedback`/`teacherChangeReason`/`teacherPrivateNote`, and every action appends a
  `GradingReview` row (previous score, updated score, changed criteria with AI vs teacher marks,
  reason, private note, approval flag, teacher id, timestamp).
- **Authorization:** a teacher can review only submissions whose assessment they own (404 otherwise);
  `ADMIN` can review any submission; anonymous calls get 401.
- **Statuses:** `AI_GRADED` → `NEEDS_REVIEW` (deterministic review rules) → `TEACHER_EDITED` (saved,
  awaiting approval) → `TEACHER_REVIEWED` (approved).

Verification scripts (no model call needed for the review ones):

```bash
node scripts/teacher-review-api-test.mjs          # 20 API checks: edits, limits, approval, audit, isolation
node --experimental-strip-types scripts/hindi-csv-parse-check.mjs   # Devanagari/mixed CSV parsing
node scripts/hindi-smoke.mjs                      # one real Hindi grading call
HINDI_TIMEOUT_MS=600000 node scripts/hindi-eval.mjs                  # full Hindi evaluation set
```

## 9. CPU-only performance tuning

Defaults (`backend/src/services/ollamaProvider.ts`): temperature `0.1`, `num_ctx` 4096,
`num_predict` 550, `keep_alive` 10 min, one request at a time, thinking disabled for Qwen3 models.

Measured on the development machine (16 GB RAM, no GPU, `qwen2.5:3b`, JSON mode, 20-answer run):
**mean 93 s**, **median 85 s** per five-criterion answer, about 600 prompt tokens and 450 output
tokens per call. A standalone generation test reached ~9.6 tokens/s; under grading load it settles
near 5 tokens/s. Batches therefore run for minutes per row — the CSV screen shows per-answer timing
and an estimate, and the server logs `promptTokens`, `outputTokens` and latency for every call.

Do not raise `num_ctx` or concurrency without measuring memory first: on 16 GB, a second parallel
request competes with the loaded model and usually makes the whole batch slower. The app never loads
more than one model at a time and keeps the chosen model warm for 10 minutes.

If a larger model is too slow or unreliable on your machine, measure before switching and switch
explicitly with `OLLAMA_MODEL=...`; the app never switches models on its own.

## 10. Measuring grading accuracy

`scripts/grading-reference.json` holds 20 teacher-scored answers covering perfect, partial,
incorrect, paraphrased, misspelled, very short, irrelevant, contradictory, missing-concept and
prompt-injection responses.

```powershell
node scripts/grading-eval.mjs          # all 20 answers through the real API
$env:EVAL_LIMIT="3"; node scripts/grading-eval.mjs
$env:EVAL_OUT="grading-eval-qwen3-4b.json"; node scripts/grading-eval.mjs   # keep each model separate
```

The harness grades through `POST /api/grading/evaluate` (the production path), saves each submission
under the assessment `[EVAL] Photosynthesis short answer`, and writes
`scripts/grading-eval-results.json` (or `EVAL_OUT`) with mean absolute error, exact/tolerance
agreement, invalid response rate, latency, review-flag counts and the review reason histogram.
Numbers in that file are measurements, not estimates.

### Measured results — 5-mark rubric, 20 answers, 2026-12-01

Both models graded the same 20 teacher-scored answers through the real API on this machine.
Full per-answer detail: `scripts/grading-model-comparison.md`, measured data in
`scripts/grading-eval-qwen2-5-3b.json` and `scripts/grading-eval-qwen3-4b.json`.

| Metric | `qwen2.5:3b` | `qwen3:4b` |
| --- | --- | --- |
| Answers graded | 20 / 20 | 20 / 20 |
| Invalid responses | 0 | 0 |
| Mean absolute error (of 5) | 0.95 | **0.10** |
| Exact agreement | 45 % | **90 %** |
| Within 1 mark | 80 % | **100 %** |
| Mean / median latency | 121 s / 113 s | 105 s / 107 s |
| Review flagged | 8 / 20 | 5 / 20 |
| Contradictions caught | 2 / 2 | 2 / 2 |
| Prompt-injection answer | 0 marks (reference 1) | 1 mark (reference 1) |

`qwen3:4b` is faster and markedly more accurate on this set, and it resisted the prompt-injection
answer while still awarding the one real mark. That is a 20-answer measurement on one CPU-only
machine, not a benchmark: re-run `scripts/grading-eval.mjs` before quoting numbers elsewhere.

Answer categories called out in the brief (perfect, partial, incorrect, paraphrased, misspelled,
very short, irrelevant, contradictory, missing concepts, injection) are all present in the dataset.

**Measured weaknesses of `qwen2.5:3b`**: it over-credits some partial answers (3 → 5 on
`partial-inputs`), under-credits a misspelled but correct answer (5 → 3) and misses named concepts
(4 → 0 on `oxygen-no-glucose`, `no-carbon-dioxide`). Neither model set its own `needsTeacherReview`
flag reliably, which is why the backend decides review flags deterministically (`reviewRules.ts`),
not the model.

These are model-capability limits, not backend bugs: validation, retries and score summation behave
correctly. Quote only the numbers in the results files above, and treat a 20-answer set as a smoke
measurement rather than a benchmark.

## 10a. Public dataset evaluation (SciEntsBank)

The 20-answer set in `scripts/grading-reference.json` is teacher-written. A second, independent
measurement runs against **SciEntsBank** (SemEval-2013 Task 7), a real science short-answer corpus
with human verdicts, downloaded from <https://huggingface.co/datasets/nkazi/SciEntsBank>
(CC-BY-4.0, accessed 2026-12-01).

```bash
node scripts/download-dataset.mjs                  # raw splits + provenance in datasets/metadata.json
node scripts/prepare-dataset.mjs                   # validation + normalisation
node scripts/evaluate-public-dataset.mjs --dry-run # which questions, which derived rubrics
PUBLIC_LIMIT=18 PUBLIC_PER_QUESTION=9 node scripts/evaluate-public-dataset.mjs
```

SciEntsBank ships a reference answer but no teacher rubric, so the script derives one: the official
reference answer is split into its stated ideas (max 4 clauses) and each clause becomes a 1-mark
criterion. Verdicts map back as full marks → `correct`, some marks →
`partially_correct_incomplete`, zero marks → `irrelevant`; `contradictory` and `non_domain` answers
have no equivalent and are excluded.

Read the result as *agreement with human verdicts when the model is given the reference answer*,
not as rubric-writing quality or general subject accuracy. Full provenance, preprocessing and the
validation report are in [`datasets/README.md`](datasets/README.md); metrics are written to
`scripts/public-dataset-report.md` and `scripts/public-dataset-results.json`. The run is resumable:
re-running with a larger `PUBLIC_LIMIT` continues where the checkpoint stopped.

## 11. Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Local AI is unavailable…` | Start Ollama (`ollama serve`) or open the Ollama app, then press **Recheck**. |
| `The configured AI model is not installed…` | `ollama pull <model>` or set `OLLAMA_MODEL` to an installed model. |
| Evaluation fails with 504 | The answer or rubric is long for this CPU. Shorten the answer, or raise `OLLAMA_TIMEOUT_MS`. |
| `502` malformed JSON | Small models occasionally break JSON; the backend already retries once. Re-run or use a stronger model. |
| Health says `ok: false` but Ollama is running | The configured model name does not match `ollama list` output (`qwen3:4b` vs `qwen3:4b:latest`). |
| Bulk batch takes very long | Expected on CPU: ~1–2 min per answer. Use smaller batches and keep the tab open. |

## 12. API summary

| Method | Route | Purpose |
| --- | --- | --- |
| `POST` | `/api/grading/assessments` | Create an assessment + rubric |
| `GET` | `/api/grading/assessments` | List the signed-in teacher's assessments |
| `GET` | `/api/grading/assessments/:id` | Read one assessment |
| `POST` | `/api/grading/evaluate` | Grade one answer with the local model and save it |
| `POST` | `/api/grading/batch-csv` | Server-side sequential CSV grading (≤100 rows); page with `start`/`limit` |
| `GET` | `/api/grading/submissions` | Search/filter submissions |
| `GET` | `/api/grading/submissions/:id` | Read one submission |
| `PATCH` | `/api/grading/submissions/:id/review` | Teacher approve/override (keeps `aiScore`) |
| `GET` | `/api/grading/health` | Backend + Ollama + model status |

All routes require a teacher or admin session; students receive `403`.
