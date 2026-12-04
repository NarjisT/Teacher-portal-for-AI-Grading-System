# GradePilot AI - Windows 11 local startup
# Checks Ollama and the configured model BEFORE starting the app.
# This script never downloads a model on its own; it prints the exact pull command.

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$model = if ($env:OLLAMA_MODEL) { $env:OLLAMA_MODEL } else { "qwen3:4b" }
$baseUrl = if ($env:OLLAMA_BASE_URL) { $env:OLLAMA_BASE_URL } else { "http://127.0.0.1:11434" }

Write-Host ""
Write-Host "GradePilot AI - local Ollama grading" -ForegroundColor Cyan
Write-Host "Model: $model" -ForegroundColor DarkGray

# 1. Is Ollama installed?
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) {
    Write-Host "Ollama is not installed or not on PATH." -ForegroundColor Red
    Write-Host "Install it from https://ollama.com/download/windows, then run this script again."
    exit 1
}

# 2. Is the Ollama server running?
$tags = $null
try {
    $tags = Invoke-RestMethod -Uri "$baseUrl/api/tags" -TimeoutSec 5
} catch {
    Write-Host "Ollama is not running at $baseUrl." -ForegroundColor Yellow
    Write-Host "Start it with:  ollama serve"
    Write-Host "(The Ollama desktop app also runs the server in the background.)"
    exit 1
}

# 3. Is the configured model installed?
$installed = @($tags.models | ForEach-Object { $_.name })
$hasModel = $installed | Where-Object {
    $_ -eq $model -or $_ -eq "${model}:latest" -or ($model -notmatch ":" -and $_ -like "${model}:*")
}
if (-not $hasModel) {
    Write-Host "Model '$model' is not installed." -ForegroundColor Yellow
    if ($installed.Count -gt 0) { Write-Host "Installed models: $($installed -join ', ')" }
    Write-Host ""
    Write-Host "Download it explicitly (qwen3:4b is about 2.5 GB):" -ForegroundColor Cyan
    Write-Host "    ollama pull $model"
    Write-Host ""
    Write-Host "Or point the app at a model you already have, for example:" -ForegroundColor Cyan
    Write-Host '    $env:OLLAMA_MODEL="qwen2.5:3b"; .\start-gradepilot.ps1'
    Write-Host "This script does not download models automatically."
    exit 1
}

# 4. Local environment file
$envFile = Join-Path $root "backend\.env"
if (-not (Test-Path $envFile)) {
    Copy-Item (Join-Path $root "backend\.env.example") $envFile
    Write-Host "Created backend\.env from .env.example. Replace JWT_SECRET before sharing this machine." -ForegroundColor Yellow
}

# 5. Dependencies and database
if (-not (Test-Path (Join-Path $root "node_modules"))) {
    Write-Host "Installing dependencies..." -ForegroundColor DarkGray
    npm install
}
if (-not (Test-Path (Join-Path $root "backend\prisma\dev.db"))) {
    Write-Host "Creating the SQLite database and seed data..." -ForegroundColor DarkGray
    npm run db:setup
}

# 6. Start backend + frontend
$env:AI_PROVIDER = "ollama"
$env:OLLAMA_BASE_URL = $baseUrl
$env:OLLAMA_MODEL = $model
if (-not $env:OLLAMA_TIMEOUT_MS) { $env:OLLAMA_TIMEOUT_MS = "180000" }
if (-not $env:PORT) { $env:PORT = "4000" }

Write-Host ""
Write-Host "Backend:  http://localhost:$($env:PORT)" -ForegroundColor Green
Write-Host "Health:   http://localhost:$($env:PORT)/api/grading/health" -ForegroundColor Green
Write-Host "Frontend: http://localhost:5173/grading (Vite prints the port it actually uses)" -ForegroundColor Green
Write-Host "Press Ctrl+C to stop both servers." -ForegroundColor DarkGray
Write-Host ""

npm run dev
