# miniproject

Student Performance Tracker — a web app with a React + Vite + TypeScript frontend and a
Node + Express + TypeScript backend (Prisma + SQLite to be added in the next track).

## How to run

- Node.js >= 18.18
- npm >= 9 (required for npm workspaces)

### Setup

```bash
npm install
cp backend/.env.example backend/.env
cp frontend/.env.example frontend/.env
npm run db:setup    # create SQLite DB and seed the real DSCE cohort data
```

### Run commands

From the repo root:

```bash
npm run dev              # run frontend (5173) and backend (4000) in parallel
npm run dev:frontend     # frontend only — Vite dev server on http://localhost:5173
npm run dev:backend      # backend only — Express on http://localhost:4000
npm run typecheck        # typecheck shared, backend, frontend
npm run build            # production frontend build (vite build)
npm run start:backend    # run backend with tsx (production-style)
```

The Vite dev server proxies `/api/*` to the backend (`VITE_API_PROXY_TARGET`,
default `http://localhost:4000`). Verify the backend is up by visiting
`http://localhost:4000/api/health`.

## Workspace layout

```
backend/    Express API (TypeScript, run via tsx)
frontend/   React + Vite app (TypeScript)
shared/     Shared TypeScript types (@miniproj/shared)
```

## Environment variables

Backend (`backend/.env`):

| Var            | Default                       | Purpose                              |
| -------------- | ----------------------------- | ------------------------------------ |
| `PORT`         | `4000`                        | Express listen port                  |
| `CORS_ORIGIN`  | `http://localhost:5173`       | Allowed origin for CORS              |
| `DATABASE_URL` | `file:./prisma/dev.db`        | Prisma SQLite database (next track)  |

Frontend (`frontend/.env`):

| Var                       | Default                  | Purpose                              |
| ------------------------- | ------------------------ | ------------------------------------ |
| `VITE_API_BASE_URL`       | `/api`                   | Base path used by the API client     |
| `VITE_API_PROXY_TARGET`   | `http://localhost:4000`  | Vite dev-server proxy upstream       |
| `VITE_SHOW_DEMO_CREDENTIALS` | unset                 | Set to `true` to keep the demo-credential hint in a production build |

## AI grading studio (PS-09)

Rubric-based short-answer grading with a local Ollama model, teacher approval/override and a
searchable submission history.

- [`DEMO_GUIDE.md`](DEMO_GUIDE.md) — five-minute setup, demo script, failure playbook.
- Hindi (Devanagari) and mixed Hindi-English answers are graded by the same local model and the same
  rubric. Language is detected per answer or chosen on the assessment (`auto` / `en` / `hi`), and
  feedback follows the student's language unless the teacher forces English.
  See [`LOCAL_AI_SETUP.md`](LOCAL_AI_SETUP.md) §8b and the measured `scripts/hindi-report.md`.
- Teachers correct AI grading from **Submissions → Review & correct** (or the button on an evaluation
  result): per-criterion marks with limit checks, a server-recomputed total, editable feedback,
  approval, and a preserved audit trail. See [`LOCAL_AI_SETUP.md`](LOCAL_AI_SETUP.md) §8c.
- [`LOCAL_AI_SETUP.md`](LOCAL_AI_SETUP.md) — model configuration, measured accuracy, review rules.
- [`datasets/README.md`](datasets/README.md) — SciEntsBank download, licence, preprocessing and the
  documented rubric adapter used for the public-dataset evaluation.
- Backend grading env: `AI_PROVIDER=ollama`, `OLLAMA_BASE_URL`, `OLLAMA_MODEL`, `OLLAMA_TIMEOUT_MS`.
  Grading never calls a cloud AI service.
- Security checks: `node scripts/security-check.mjs` (auth, role, ownership, upload limits).
  Automated end-to-end runs can use an isolated database: `npm run e2e:db` in `backend/`, then start
  the API with `DATABASE_URL="file:./e2e.db"`.

## Agent Mistake Log

- 2026-04-30: Initial worktree merge left frontend without a complete `src/main.tsx`, causing Vite build failure. Fixed by wiring a proper app entry with routing/auth shell and re-running `npm run typecheck && npm run build`.
