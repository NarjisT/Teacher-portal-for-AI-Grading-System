# Next-session brief

Treat this as the **single source of truth** when a fresh context starts.
Read this *first* before doing anything else.

---

## Repo state at handoff

- Branch: `main`
- Last commit: `07793fc` — "Add Save button to the teacher attendance editor"
- Working tree: clean, in sync with `origin/main`
- Tip URL: https://github.com/arpanS-973/miniproj-arpan/commit/07793fc

## Outstanding task (queued, **NOT YET STARTED**)

**Wire real attendance data from the source spreadsheet into the seed.**

The user wants attendance numbers to match the actual cohort dataset:

> Source file: `C:\Users\sarpa\Downloads\Student_Slot_Type_Wise_Matrix_2025_26_Odd_(Active)_DSCE_BE_AI_&_ML_(Institute_Program)_DSCE_ (1).xls`

Scope:
- Read the .xls and pull, per (student, subject), the dataset's `(totalClasses, attended)` numbers.
- 4 theory subjects: **IAI (22AI32), DBMS (22AI33), DSA (22AI34), COA (22AI362)**.
- RPA (22AIL381) is a **lab** — uses its own attendance block from the spreadsheet, treated identically.
- Lateral entries (rolls 61–68, USNs 1DS25AI400–407) won't be in the dataset → fall back to the **cohort median per subject**, not synthetic random.

Constraints already discussed and agreed:
1. **Expand the attendance window** from 30 days to **~6 months** so the dataset's totals actually fit. Current `ATTENDANCE_START` / `ATTENDANCE_END` are in `backend/prisma/seed.ts`.
2. **No frontend changes** — the week picker, timetable view, and reschedule system already handle the longer window correctly.
3. **One UX choice the user picked:** the donut/charts that say *"last 60 days"* on the student attendance page should switch to **"since semester start"** so the chart matches the dataset totals.

### Concrete steps to execute next session

1. **Inspect the .xls** — start a Python script (`scripts/ingest_real_data.py` already exists; add to it) using `xlrd` or `openpyxl`. Print one student's row per subject so the user can sanity-check the parsing **before** committing the data.
2. **Emit a new block** in `backend/prisma/realData.json`:
   ```json
   "attendanceCounts": {
     "22AI32": { "totalClasses": <N>, "perStudent": { "1DS24AI001": <attended>, ... } },
     "22AI33": { ... },
     "22AI34": { ... },
     "22AI362": { ... },
     "22AIL381": { ... }
   }
   ```
3. **Edit `backend/prisma/seed.ts` → `buildAttendanceForStudent`**:
   - Set `ATTENDANCE_START` to ~180 days before `ATTENDANCE_END` (or to actual semester start ~`2026-01-06`).
   - Replace the random `baseRatio = 0.72 + (seed % 23) / 100` path. Pull from `realData.json.attendanceCounts[subjectCode]`:
     - `total = attendanceCounts.totalClasses` (constrains session generation)
     - `attended = attendanceCounts.perStudent[usn] ?? medianForSubject`
     - `presentCount = attended`
     - `absentCount = total - attended`
   - If the natural session generation produces ≠ `total` sessions, trim / pad ±2 days to hit it exactly.
4. **Lateral entries** — compute `medianForSubject = median of all perStudent values in that subject`. Use that as fallback for any USN not present.
5. **Re-seed + verify**:
   ```bash
   npm run db:seed --workspace backend
   ```
   Then run the same per-subject roll-up script we used earlier to confirm distribution looks right.
6. **Frontend window swap** — find the `60` and `90` literals that drive *"last 60/90 days"* in:
   - `StudentAttendanceView` (`longWindow` useMemo, ~line 1380)
   - `StudentPerformanceView` (~line 2940)
   - Other places that pass `addDays(end, -60)` to `attendanceService.forStudent`.
   Replace with **the actual semester window** (start of seed window to today).

### Estimated effort

- Ingestion: 20 min (depends on .xls structure)
- Seed wiring: 30 min
- Frontend window updates: 15 min
- Verify + commit: 15 min
- **Total: ~80 min** of focused work.

---

## Project quick-context for the new session

If the model is brand-new and doesn't have prior conversation memory:

- **Stack:** npm workspaces — `shared/`, `backend/` (Express + Prisma + SQLite), `frontend/` (React + Vite + TS).
- **Boot:** `npm install && npm run db:setup && npm run dev` (FE 5173, BE 4000).
- **Schema:** `backend/prisma/schema.prisma`.
- **Seed:** `backend/prisma/seed.ts` reads `realData.json`. 66 students (regular 1-60 minus 16+54 dropouts, plus lateral 61-68), 5 teachers, 1 admin.
- **Demo logins:** all password `Password@123`. Users: `admin`, `teacher1..teacher5`, `student01..student66`. The "happy-path" student is `student05` (Arpan).
- **Roles:** `STUDENT`, `TEACHER`, `ADMIN`. (PARENT and PROCTOR exist in schema but not in login UI.)
- **AI chatbot:** Gemini via `@google/generative-ai`. Tools in `backend/src/services/agentTools.ts`, agent loop in `backend/src/services/agent.ts`. Requires `GEMINI_API_KEY` in `backend/.env`.
- **Notifications:** Bell icon in topbar polls `/api/messages/unread-count?kind=NOTIFICATION` every 30s. System mail (reschedules, broadcasts) is tagged `kind=NOTIFICATION`, personal mail stays `kind=PERSONAL`.

## Critical behaviour to NOT break

- **Marks are integers** (`Math.round`, no decimals) — see `synthesiseFromBaseline` + `softenFailingScore` in seed.ts. Don't reintroduce `Math.round(x*10)/10`.
- **DBMS gets a +15 boost** on CIA-1 transplant so the cohort isn't catastrophically failing.
- **All marks below 28% get lifted** to a 28–38% "thin fail" band via `softenFailingScore`.
- **/30 conversion** is everywhere — student marks card rows, card headers, teacher editor input chip. Formula is `Math.round(raw * 0.6)`.
- **LATE attendance is removed** from the seed and UI; **EXCUSED** displays as **"NA"**.
- **Notification bell popup** uses `.bot-drawer` styling via a React portal to `document.body`.
- Subject teachers come from the live timetable, not hardcoded. So `Silvia` teaches both IAI and RPA because two `Teacher` records share the same `fullName` ("Mrs. Ensteih Silvia") and admin is "Prof. Vindhya".

---

## How to use this file when context resets mid-task

1. Open this file *first*.
2. Run `git log --oneline -5` to confirm you're at `07793fc`.
3. Re-read the user's most recent message — only do what they explicitly asked for in the **most recent turn**, not what they discussed earlier.
4. If the user requested changes during the context that's now lost, **ask them to restate the request in one sentence** instead of guessing.
5. If a partial edit was applied before the reset, run `git diff` against `origin/main` and ask the user before continuing.
6. Don't attempt the full attendance-ingestion task if context is over 80% used — better to commit + push and pick up next session.
