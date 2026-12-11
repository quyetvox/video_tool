# ==============================================================================
# Sub-Video AI: Windows Standalone Python Bundler (PowerShell)
# Sets up standalone Python 3.11 environment for Windows x64
# ==============================================================================

param (
    [string]$TargetDir = "",
    [string]$ReqFile = ""
)

$ErrorActionPreference = "Stop"

$ROOT_DIR = (Resolve-Path "$PSScriptRoot\..\..").Path
if (-not $TargetDir) {
    $TargetDir = "$ROOT_DIR\flutter_app\build\windows\x64\runner\Release\python"
}

$PYTHON_VERSION = "3.11.8"
$RELEASE_TAG = "20240224"
$TAR_NAME = "cpython-${PYTHON_VERSION}+${RELEASE_TAG}-x86_64-pc-windows-msvc-shared-install_only.tar.gz"
$DOWNLOAD_URL = "https://github.com/astral-sh/python-build-standalone/releases/download/${RELEASE_TAG}/${TAR_NAME}"

$CACHE_DIR = "$ROOT_DIR\.cache_python_standalone_win"

Write-Host "[1/4] Preparing Standalone Python for Windows x64..." -ForegroundColor Cyan

if (-not (Test-Path $CACHE_DIR)) {
    New-Item -ItemType Directory -Path $CACHE_DIR -Force | Out-Null
}

$TAR_PATH = "$CACHE_DIR\$TAR_NAME"
if (-not (Test-Path $TAR_PATH)) {
    Write-Host "[2/4] Downloading Python Standalone Windows package ($TAR_NAME)..." -ForegroundColor Yellow
    Invoke-WebRequest -Uri $DOWNLOAD_URL -OutFile $TAR_PATH
}

Write-Host "[3/4] Extracting Python to: $TargetDir" -ForegroundColor Yellow
if (Test-Path $TargetDir) {
    Remove-Item -Recurse -Force $TargetDir
}
New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null

tar -xzf $TAR_PATH -C $TargetDir --strip-components=1

$PYTHON_EXE = "$TargetDir\python.exe"
if (-not (Test-Path $PYTHON_EXE)) {
    Write-Error "[ERROR] python.exe not found in $TargetDir after extraction."
}

$PY_VER = (& "$PYTHON_EXE" -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')").Trim()
if ($PY_VER -ne "3.11") {
    Write-Error "[ERROR] Expected Python 3.11 in $TargetDir, found $PY_VER."
}

Write-Host "[4/4] Installing base Python requirements into runtime..." -ForegroundColor Yellow
if (-not $ReqFile) {
    $ReqFile = "$ROOT_DIR\py_engine\requirements-base.txt"
}
if (-not (Test-Path $ReqFile)) {
    Write-Error "[ERROR] Base requirements file not found: $ReqFile"
}
Write-Host "Using requirements file: $ReqFile" -ForegroundColor Cyan
& "$PYTHON_EXE" -m pip install --no-cache-dir --upgrade pip
& "$PYTHON_EXE" -m pip install --no-cache-dir -r "$ReqFile"
& "$PYTHON_EXE" -m pip cache purge -q -ErrorAction SilentlyContinue

# [4.1/4] Bundle VC++ Redistributable runtime DLLs.
# python-build-standalone chỉ có sẵn vcruntime140.dll/140_1.dll, KHÔNG có msvcp140.dll:
# trên máy người dùng chưa cài VC++ Redistributable, python.exe sẽ lỗi
# "MSVCP140.dll was not found" khi khởi động (máy CI luôn có sẵn nên build không lộ).
Write-Host "[4.1/4] Bundling VC++ Redistributable runtime DLLs into python runtime..." -ForegroundColor Yellow
$VC_DLLS = @("msvcp140.dll", "msvcp140_1.dll", "msvcp140_2.dll", "vcruntime140.dll", "vcruntime140_1.dll")
$SYSTEM32_DIR = [Environment]::SystemDirectory
$missingVcDlls = @()
foreach ($dll in $VC_DLLS) {
    $src = Join-Path $SYSTEM32_DIR $dll
    if (Test-Path $src) {
        Copy-Item $src (Join-Path $TargetDir $dll) -Force
    } else {
        $missingVcDlls += $dll
    }
}
if ($missingVcDlls.Count -gt 0) {
    Write-Warning "[WARN] VC++ runtime DLLs not found in $SYSTEM32_DIR : $($missingVcDlls -join ', '). End-user machines without VC++ Redistributable will fail to start python.exe."
}

Write-Host "[SUCCESS] Standalone Python bundle ready at: $TargetDir" -ForegroundColor Green
