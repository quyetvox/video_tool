# ==============================================================================
# Sub-Video AI: Windows AI Runtime Packager (PowerShell)
# Packages Torch CPU, Demucs, Whisper, etc. into SubVideo-AI-Runtime-Win64.zip
# ==============================================================================

param (
    [string]$OutputDir = ""
)

$ErrorActionPreference = "Stop"

$ROOT_DIR = (Resolve-Path "$PSScriptRoot\..\..").Path
if (-not $OutputDir) {
    $OutputDir = "$ROOT_DIR\releases\ai"
}
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$CACHE_DIR = "$ROOT_DIR\.cache_python_standalone_win"
$PYTHON_EXE = "$CACHE_DIR\python\python.exe"

# If standalone python is not cached in .cache_python_standalone_win\python, extract it
if (-not (Test-Path $PYTHON_EXE)) {
    $RELEASE_DIR_PY = "$ROOT_DIR\flutter_app\build\windows\x64\runner\Release\python\python.exe"
    if (Test-Path $RELEASE_DIR_PY) {
        $PYTHON_EXE = $RELEASE_DIR_PY
    } else {
        Write-Host "Preparing Standalone Python for staging..." -ForegroundColor Cyan
        & "$PSScriptRoot\bundle_embedded_python_windows.ps1" -TargetDir "$CACHE_DIR\python"
        $PYTHON_EXE = "$CACHE_DIR\python\python.exe"
    }
}

Write-Host "Using Python engine: $PYTHON_EXE" -ForegroundColor Cyan
$PY_VER = (& "$PYTHON_EXE" -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')").Trim()
if ($PY_VER -ne "3.11") {
    Write-Error "[ERROR] Target embedded runtime is Python 3.11, found $PY_VER at $PYTHON_EXE."
}

$STAGING_DIR = "$ROOT_DIR\dist\ai_runtime_win_staging"
$SITE_PACKAGES = "$STAGING_DIR\site-packages"

if (Test-Path $STAGING_DIR) {
    Remove-Item -Recurse -Force $STAGING_DIR
}
New-Item -ItemType Directory -Path $SITE_PACKAGES -Force | Out-Null

$REQ_AI = "$ROOT_DIR\py_engine\requirements-ai-windows.txt"
if (-not (Test-Path $REQ_AI)) {
    Write-Error "[ERROR] Missing Windows AI requirements file: $REQ_AI"
}
Write-Host "Installing AI runtime packages into staging ($SITE_PACKAGES)..." -ForegroundColor Yellow
& "$PYTHON_EXE" -m pip install --no-cache-dir --upgrade --target "$SITE_PACKAGES" -r "$REQ_AI"
Get-ChildItem -Path $SITE_PACKAGES -Recurse -Directory -Filter "__pycache__" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

# Write metadata (UTF-8 without BOM)
$MANIFEST = @{
    "version" = "1.0.0"
    "platform" = "windows-x64"
    "type" = "ai_runtime"
    "python_version" = "3.11"
    "packages" = @(
        "torch",
        "torchaudio",
        "demucs",
        "openai-whisper",
        "numpy",
        "soundfile",
        "scipy",
        "opencv-python-headless",
        "rapidocr-onnxruntime",
        "pillow",
        "playwright"
    )
    "required_imports" = @(
        "torch",
        "torchaudio",
        "demucs",
        "whisper",
        "numpy",
        "soundfile",
        "scipy",
        "cv2",
        "rapidocr_onnxruntime",
        "PIL",
        "playwright"
    )
} | ConvertTo-Json -Depth 3

$UTF8_NO_BOM = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText("$STAGING_DIR\runtime_info.json", $MANIFEST, $UTF8_NO_BOM)

# Compress to Zip
$ZIP_OUTPUT = "$OutputDir\SubVideo-AI-Runtime-Win64.zip"
if (Test-Path $ZIP_OUTPUT) {
    Remove-Item -Force $ZIP_OUTPUT
}

Write-Host "Compressing AI Runtime to: $ZIP_OUTPUT..." -ForegroundColor Yellow
Compress-Archive -Path "$STAGING_DIR\*" -DestinationPath $ZIP_OUTPUT -CompressionLevel Optimal

$FILE_INFO = Get-Item $ZIP_OUTPUT
$HASH = (Get-FileHash -Path $ZIP_OUTPUT -Algorithm SHA256).Hash.ToLower()

Write-Host "`n================================================================" -ForegroundColor Green
Write-Host " [SUCCESS] Windows AI Runtime Package created!" -ForegroundColor Green
Write-Host " Path: $ZIP_OUTPUT" -ForegroundColor Green
Write-Host " Size: $([math]::Round($FILE_INFO.Length / 1MB, 2)) MB" -ForegroundColor Green
Write-Host " SHA256: $HASH" -ForegroundColor Green
Write-Host "================================================================" -ForegroundColor Green
