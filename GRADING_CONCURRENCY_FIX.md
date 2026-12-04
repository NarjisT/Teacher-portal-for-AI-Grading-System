# Grading concurrency and responsiveness fix

## What changed

- Removed the per-account single-in-flight rejection from `backend/src/middleware/gradingRateLimit.ts`. Legitimate requests from the same teacher are no longer rejected just because an earlier request is active; the rolling request budget remains in place.
- Kept the process-wide single Ollama model slot so CPU inference remains serialized.
- Added a bounded model queue (24 waiting calls) and a separate queue-wait timeout (10 minutes). Expired queued calls are skipped rather than starting later unexpectedly.
- Moved the Ollama inference timeout inside the model-slot task. Time spent waiting in the queue no longer consumes the model's inference timeout.

## Important performance note

This fixes avoidable blocking and timeout behavior; it does not make Qwen3 inference itself faster. The uploaded project is configured for CPU-only Ollama and its measured inference latency remains hardware/model dependent. Do not run parallel model calls on this CPU configuration.

## Apply and run on Windows

From the project root:

```powershell
cd backend
npm install
$env:PORT="4000"
$env:DATABASE_URL="file:./dev.db"
$env:JWT_SECRET="replace-with-a-local-secret"
$env:AI_PROVIDER="ollama"
$env:OLLAMA_BASE_URL="http://127.0.0.1:11434"
$env:OLLAMA_MODEL="qwen3:4b"
$env:OLLAMA_TIMEOUT_MS="240000"
npm run dev
```

In another PowerShell window:

```powershell
cd frontend
npm install
npm run dev
```

Ensure Ollama is running and `ollama list` shows `qwen3:4b` before grading.
