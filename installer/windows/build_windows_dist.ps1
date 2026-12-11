# ==============================================================================
# Sub-Video AI: Complete Windows Distribution Builder (PowerShell)
# ==============================================================================

$ErrorActionPreference = "Stop"

$ROOT_DIR = (Resolve-Path "$PSScriptRoot\..\..").Path
$FLUTTER_APP_DIR = "$ROOT_DIR\flutter_app"
$RELEASE_DIR = "$FLUTTER_APP_DIR\build\windows\x64\runner\Release"
$RELEASES_WIN_DIR = "$ROOT_DIR\releases\win"
$DIST_DIR = "$ROOT_DIR\dist"

# Extract Version from pubspec.yaml
$APP_VERSION = "1.0.0"
$BUILD_NUM = "1"
$PUBSPEC_PATH = "$FLUTTER_APP_DIR\pubspec.yaml"
if (Test-Path $PUBSPEC_PATH) {
    $PUBSPEC_CONTENT = Get-Content $PUBSPEC_PATH -Raw
    if ($PUBSPEC_CONTENT -match 'version:\s*([0-9.]+)\+?([0-9]*)') {
        $APP_VERSION = $matches[1]
        if ($matches[2]) { $BUILD_NUM = $matches[2] }
    }
}

# Auto-sync AppConstants.appVersion in flutter_app/lib/core/app_constants.dart
$APP_CONSTANTS_FILE = "$FLUTTER_APP_DIR\lib\core\app_constants.dart"
if (Test-Path $APP_CONSTANTS_FILE) {
    $C = Get-Content $APP_CONSTANTS_FILE -Raw
    $C = $C -replace "appVersion = 'v?[0-9.]+'", "appVersion = 'v$APP_VERSION'"
    $C = $C -replace "buildNumber = '[0-9]+'", "buildNumber = '$BUILD_NUM'"
    Set-Content -Path $APP_CONSTANTS_FILE -Value $C -Encoding UTF8
    Write-Host " [SYNC] Synchronized AppConstants: v$APP_VERSION (Build $BUILD_NUM)" -ForegroundColor Cyan
}

Write-Host "================================================================" -ForegroundColor Cyan
Write-Host " [INFO] Starting Sub-Video AI Windows x64 Build (v$APP_VERSION)" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan

# 0. Kill existing running processes to prevent MSB3073 write-locking
Write-Host "`n[0/5] Checking and terminating running sub_video_desktop instances..." -ForegroundColor Yellow
Get-Process -Name "sub_video_desktop", "sub_video" -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 500

# 1. Build Flutter Desktop Windows Release
Write-Host "`n[1/5] Compiling Flutter Desktop Windows (Release)..." -ForegroundColor Yellow
Push-Location $FLUTTER_APP_DIR
try {
    flutter build windows --release
    $FLUTTER_EXIT = $LASTEXITCODE
} finally {
    Pop-Location
}

if ($FLUTTER_EXIT -ne 0) {
    Write-Error "[ERROR] 'flutter build windows --release' failed with exit code $FLUTTER_EXIT. See the compiler output above for details."
}

$FOUND_EXE = (Test-Path "$RELEASE_DIR\sub_video_desktop.exe") -or (Test-Path "$RELEASE_DIR\sub_video.exe")
if (-not $FOUND_EXE) {
    Write-Error "[ERROR] sub_video_desktop.exe not found at $RELEASE_DIR after build."
}

# 2. Copy py_engine into Release\py_engine
Write-Host "`n[2/5] Copying py_engine to application folder..." -ForegroundColor Yellow
$DEST_PY_ENGINE = "$RELEASE_DIR\py_engine"
if (Test-Path $DEST_PY_ENGINE) {
    Remove-Item -Recurse -Force $DEST_PY_ENGINE
}
New-Item -ItemType Directory -Path $DEST_PY_ENGINE -Force | Out-Null

$COMPILED_ENGINE = "$ROOT_DIR\dist\engine_patch\py_engine"
if (Test-Path $COMPILED_ENGINE) {
    robocopy "$COMPILED_ENGINE" "$DEST_PY_ENGINE" /E | Out-Null
} else {
    $EXCLUDE_DIRS = @("__pycache__", ".pytest_cache", "tests", ".git", "poc_tauri", "rust_core", "target")
    robocopy "$ROOT_DIR\py_engine" "$DEST_PY_ENGINE" /E /XD $EXCLUDE_DIRS /XF "*.DS_Store" "*.so" "*.dylib" | Out-Null
}

# 3. Prepare Standalone Python Runtime
# SKIP_CLOUD_DEPS=1: chỉ cài requirements-core (deps cloud nằm trong component pack tải lần đầu).
Write-Host "`n[3/5] Setting up Embedded Python Runtime in Release\python..." -ForegroundColor Yellow
$BUNDLE_REQ = "$ROOT_DIR\py_engine\requirements-base.txt"
if ($env:SKIP_CLOUD_DEPS -eq "1") {
    $BUNDLE_REQ = "$ROOT_DIR\py_engine\requirements-core.txt"
    Write-Host "[CORE] SKIP_CLOUD_DEPS=1 -> bundling requirements-core.txt only (cloud deps deferred to first-run download)." -ForegroundColor Yellow
}
& "$PSScriptRoot\bundle_embedded_python_windows.ps1" -TargetDir "$RELEASE_DIR\python" -ReqFile "$BUNDLE_REQ"

# Ensure bytecode compilation and strip .py sources
$PY_EXE = "$RELEASE_DIR\python\python.exe"
if (Test-Path $PY_EXE) {
    Write-Host "Compiling Python bytecode .pyc and concealing .py source..." -ForegroundColor Yellow
    & $PY_EXE -m compileall -b -q "$DEST_PY_ENGINE"
    Get-ChildItem -Path "$DEST_PY_ENGINE" -Recurse -Filter "*.py" | Remove-Item -Force -ErrorAction SilentlyContinue
}

# 3.05. Bundle VC++ Redistributable DLLs into the app root (sub_video_desktop.exe
# và sub_video_rust.pyd link VC runtime động; máy sạch không có redist sẽ lỗi
# "msvcp140.dll/vcruntime140.dll was not found"). DLL trong python/ đã có ở bước 3.
Write-Host "[3.05/5] Bundling VC++ Redistributable DLLs into app root..." -ForegroundColor Yellow
$VC_REDIST_DLLS = @("msvcp140.dll", "msvcp140_1.dll", "msvcp140_2.dll", "vcruntime140.dll", "vcruntime140_1.dll")
$SYSTEM32_DIR = [Environment]::SystemDirectory
$missingRootVc = @()
foreach ($dll in $VC_REDIST_DLLS) {
    $src = Join-Path $SYSTEM32_DIR $dll
    if (Test-Path $src) {
        Copy-Item $src (Join-Path $RELEASE_DIR $dll) -Force
    } else {
        $missingRootVc += $dll
    }
}
if ($missingRootVc.Count -gt 0) {
    Write-Warning "[WARN] VC++ runtime DLLs not found in $SYSTEM32_DIR : $($missingRootVc -join ', ')."
}

# 3.5. Build or bundle Rust PyO3 native extension (sub_video_rust.pyd)
Write-Host "`n[3.5/5] Bundling Rust PyO3 Native Extension (sub_video_rust.pyd)..." -ForegroundColor Yellow
$DEST_RUST_PYD = "$DEST_PY_ENGINE\sub_video_rust.pyd"
$PREBUILT_STAGED_PYD = "$ROOT_DIR\dist\rust_native\sub_video_rust.pyd"
$PREBUILT_FALLBACKS = @(
    "$ROOT_DIR\rust_core\target\x86_64-pc-windows-msvc\release\sub_video_rust.dll",
    "$ROOT_DIR\rust_core\target\release\sub_video_rust.dll",
    "$ROOT_DIR\py_engine\sub_video_rust.pyd"
)

$STAGED_RUST = $false
if (Test-Path $PREBUILT_STAGED_PYD) {
    Copy-Item -Path $PREBUILT_STAGED_PYD -Destination $DEST_RUST_PYD -Force
    Write-Host " [OK] Copied pre-built Rust extension from $PREBUILT_STAGED_PYD" -ForegroundColor Green
    $STAGED_RUST = $true
} elseif ((Test-Path "$ROOT_DIR\rust_core\Cargo.toml") -and (Get-Command cargo -ErrorAction SilentlyContinue)) {
    if (-not $env:PYO3_PYTHON) {
        $SYS_PY = Get-Command python -ErrorAction SilentlyContinue
        if ($SYS_PY) {
            $env:PYO3_PYTHON = $SYS_PY.Source
        } elseif (Test-Path $PY_EXE) {
            $env:PYO3_PYTHON = $PY_EXE
        }
    }
    Write-Host "Building rust_core for x86_64-pc-windows-msvc (PYO3_PYTHON=$env:PYO3_PYTHON)..." -ForegroundColor Yellow
    cargo build --manifest-path "$ROOT_DIR\rust_core\Cargo.toml" --release --target x86_64-pc-windows-msvc --features python-ext
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[ERROR] cargo build for sub_video_rust failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }
    $BUILT_DLL = "$ROOT_DIR\rust_core\target\x86_64-pc-windows-msvc\release\sub_video_rust.dll"
    if (-not (Test-Path $BUILT_DLL)) {
        $BUILT_DLL = "$ROOT_DIR\rust_core\target\release\sub_video_rust.dll"
    }
    if (Test-Path $BUILT_DLL) {
        Copy-Item -Path $BUILT_DLL -Destination $DEST_RUST_PYD -Force
        Write-Host " [OK] Built and staged $DEST_RUST_PYD" -ForegroundColor Green
        $STAGED_RUST = $true
    }
}

if (-not $STAGED_RUST) {
    foreach ($cand in $PREBUILT_FALLBACKS) {
        if (Test-Path $cand) {
            Copy-Item -Path $cand -Destination $DEST_RUST_PYD -Force
            Write-Host " [OK] Copied pre-built Rust extension from $cand" -ForegroundColor Green
            $STAGED_RUST = $true
            break
        }
    }
}

if (-not $STAGED_RUST) {
    Write-Warning "[WARN] sub_video_rust.pyd not found and cargo unavailable; pure-Python fallback will be used."
}

# Ensure rust_core/target and poc_tauri are excluded from the distribution bundle
foreach ($excl in @("$DEST_PY_ENGINE\poc_tauri", "$DEST_PY_ENGINE\rust_core", "$DEST_PY_ENGINE\target", "$RELEASE_DIR\poc_tauri", "$RELEASE_DIR\rust_core")) {
    if (Test-Path $excl) {
        Remove-Item -Recurse -Force $excl -ErrorAction SilentlyContinue
    }
}

# 4. Download and embed FFmpeg for Windows
# SKIP_FFMPEG=1: không nhúng ffmpeg vào bộ cài (mở app lần đầu sẽ tải component pack).
# Component pack (step 4.5) vẫn cần ffmpeg từ cache/download để đóng gói riêng.
Write-Host "`n[4/5] Preparing FFmpeg binaries for Windows..." -ForegroundColor Yellow
$DEST_BIN = "$RELEASE_DIR\bin"
if (-not (Test-Path $DEST_BIN)) {
    New-Item -ItemType Directory -Path $DEST_BIN -Force | Out-Null
}

$FFMPEG_EXE = "$DEST_BIN\ffmpeg.exe"
$FFPROBE_EXE = "$DEST_BIN\ffprobe.exe"

if ($env:SKIP_FFMPEG -eq "1") {
    Write-Host "[SKIP] SKIP_FFMPEG=1 -> not bundling ffmpeg/ffprobe into the installer (first-run download instead)." -ForegroundColor Yellow
} else {
if (-not (Test-Path $FFMPEG_EXE) -or -not (Test-Path $FFPROBE_EXE)) {
    $CACHE_FFMPEG = "$ROOT_DIR\.cache_ffmpeg_win"
    if (-not (Test-Path $CACHE_FFMPEG)) {
        New-Item -ItemType Directory -Path $CACHE_FFMPEG -Force | Out-Null
    }
    $FFMPEG_ZIP = "$CACHE_FFMPEG\ffmpeg-release-essentials.zip"
    $FFMPEG_EXTRACTED = "$CACHE_FFMPEG\extracted"
    # Primary mirror plus a GitHub-hosted fallback (gyan.dev is frequently rate-limited/503).
    $FFMPEG_URLS = @(
        "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip",
        "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip"
    )
    if ((Test-Path $FFMPEG_ZIP) -and ((Get-Item $FFMPEG_ZIP).Length -lt 10MB)) {
        Write-Warning "Cached FFmpeg archive looks truncated; deleting it."
        Remove-Item $FFMPEG_ZIP -Force
    }
    if (-not (Test-Path $FFMPEG_ZIP)) {
        $DOWNLOADED = $false
        foreach ($url in $FFMPEG_URLS) {
            for ($attempt = 1; $attempt -le 3 -and -not $DOWNLOADED; $attempt++) {
                try {
                    Write-Host "Downloading FFmpeg (attempt $attempt/3): $url" -ForegroundColor Yellow
                    Invoke-WebRequest -Uri $url -OutFile $FFMPEG_ZIP -UseBasicParsing -TimeoutSec 600
                    if ((Get-Item $FFMPEG_ZIP).Length -gt 10MB) {
                        $DOWNLOADED = $true
                    } else {
                        throw "Downloaded archive is unexpectedly small"
                    }
                } catch {
                    Write-Warning "FFmpeg download failed: $($_.Exception.Message)"
                    if (Test-Path $FFMPEG_ZIP) { Remove-Item $FFMPEG_ZIP -Force -ErrorAction SilentlyContinue }
                    if ($attempt -lt 3) { Start-Sleep -Seconds (5 * $attempt) }
                }
            }
            if ($DOWNLOADED) { break }
        }
        if (-not $DOWNLOADED) {
            throw "Unable to download FFmpeg from all mirrors; a Windows installer cannot be built without ffmpeg.exe/ffprobe.exe."
        }
    }
    Write-Host "Extracting ffmpeg.exe and ffprobe.exe..." -ForegroundColor Yellow
    if (Test-Path $FFMPEG_EXTRACTED) {
        Remove-Item $FFMPEG_EXTRACTED -Recurse -Force
    }
    try {
        Expand-Archive -Path $FFMPEG_ZIP -DestinationPath $FFMPEG_EXTRACTED -Force
    } catch {
        Remove-Item $FFMPEG_ZIP -Force -ErrorAction SilentlyContinue
        throw "Failed to extract the FFmpeg archive (corrupt download?); it was removed, rerun the build to download again. $($_.Exception.Message)"
    }
    $FOUND_FFMPEG = Get-ChildItem -Path $FFMPEG_EXTRACTED -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1
    $FOUND_FFPROBE = Get-ChildItem -Path $FFMPEG_EXTRACTED -Recurse -Filter "ffprobe.exe" | Select-Object -First 1
    if ($FOUND_FFMPEG -and $FOUND_FFPROBE) {
        Copy-Item -Path $FOUND_FFMPEG.FullName -Destination $FFMPEG_EXE -Force
        Copy-Item -Path $FOUND_FFPROBE.FullName -Destination $FFPROBE_EXE -Force
    }
}

    if (-not (Test-Path $FFMPEG_EXE) -or -not (Test-Path $FFPROBE_EXE)) {
        throw "FFmpeg binaries are missing from $DEST_BIN after download/extract; refusing to package a broken installer."
    }
}

# 4.5. Build runtime component packs (first-run downloads: ffmpeg + python cloud deps)
# Luôn chạy để CI publish release "components-v1" — kể cả khi bộ cài nhúng đầy đủ.
Write-Host "`n[4.5/5] Packaging Runtime Component Packs (ffmpeg + py-cloud)..." -ForegroundColor Yellow
& "$PSScriptRoot\package_runtime_components.ps1"
if ($LASTEXITCODE -ne 0) {
    Write-Error "[ERROR] Runtime component packaging failed with exit code $LASTEXITCODE."
    exit $LASTEXITCODE
}

# 4.6. Prune embedded Python runtime (safe set; AFTER all pip usage in steps 3 & 4.5)
# SKIP_PRUNE=1 để giữ nguyên runtime (debug).
if ($env:SKIP_PRUNE -ne "1") {
    Write-Host "`n[4.6/5] Pruning embedded Python runtime (test/idle/tcl/pip/debug symbols)..." -ForegroundColor Yellow
    $PY_ROOT = "$RELEASE_DIR\python"
    $pruneDirs = @(
        "Lib\test", "Lib\idlelib", "Lib\turtledemo", "Lib\lib2to3", "Lib\ensurepip",
        "Tools", "tcl", "include", "Scripts",
        "Lib\site-packages\pip", "Lib\site-packages\wheel"
    )
    foreach ($d in $pruneDirs) {
        $p = Join-Path $PY_ROOT $d
        if (Test-Path $p) { Remove-Item -Recurse -Force $p }
    }
    Get-ChildItem $PY_ROOT -Recurse -Include *.pdb,pyvenv.cfg -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Get-ChildItem "$PY_ROOT\DLLs" -Filter "_tkinter*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

    & "$PY_ROOT\python.exe" -c "import rich, yaml, requests, gtts, edge_tts, srt, psutil, json, ssl, sqlite3, ctypes, subprocess; print('PRUNE_OK')"
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[ERROR] Python runtime prune broke the engine (smoke test failed)."
        exit $LASTEXITCODE
    }
    Write-Host "[OK] Python runtime pruned and verified." -ForegroundColor Green
}

# 5. Compile Inno Setup Installer (.exe) & WiX Installer (.msi)
Write-Host "`n[5/5] Packaging Installers (.exe & .msi)..." -ForegroundColor Yellow
if (-not (Test-Path $RELEASES_WIN_DIR)) {
    New-Item -ItemType Directory -Path $RELEASES_WIN_DIR -Force | Out-Null
}

$ISCC_PATHS = @(
    "ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles}\Inno Setup 6\ISCC.exe"
)

$ISCC_FOUND = $null
foreach ($p in $ISCC_PATHS) {
    if (Get-Command $p -ErrorAction SilentlyContinue) {
        $ISCC_FOUND = $p
        break
    } elseif (Test-Path $p) {
        $ISCC_FOUND = $p
        break
    }
}

if ($ISCC_FOUND) {
    Write-Host "Compiling .exe installer with $ISCC_FOUND (v$APP_VERSION)..." -ForegroundColor Yellow
    & "$ISCC_FOUND" "/DMyAppVersion=$APP_VERSION" "$PSScriptRoot\setup.iss"
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[ERROR] Inno Setup Compiler failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }
    Write-Host "[SUCCESS] .exe installer created in releases/win/ folder." -ForegroundColor Green
} else {
    Write-Error "[ERROR] Inno Setup Compiler (ISCC.exe) not found. Required to build Windows .exe installer."
}

$WIX_CMD = Get-Command wix -ErrorAction SilentlyContinue
if (-not $WIX_CMD -and (Test-Path "$env:USERPROFILE\.dotnet\tools\wix.exe")) {
    $env:PATH = "$env:USERPROFILE\.dotnet\tools;$env:PATH"
    $WIX_CMD = Get-Command wix -ErrorAction SilentlyContinue
}

if ($env:SKIP_MSI -eq "1") {
    Write-Host "[SKIP] MSI build disabled via SKIP_MSI=1 (only .exe installer will be published)." -ForegroundColor Yellow
} elseif ($WIX_CMD) {
    $MSI_OUTPUT = "$RELEASES_WIN_DIR\SubVideo_AI_Windows_x64_v$APP_VERSION.msi"
    Write-Host "Compiling .msi installer with WiX ($($WIX_CMD.Source)) (v$APP_VERSION)..." -ForegroundColor Yellow
    & $WIX_CMD.Source build "$PSScriptRoot\setup.wxs" `
        -arch x64 `
        -d "AppVersion=$APP_VERSION" `
        -d "SourceReleaseDir=$RELEASE_DIR" `
        -d "IconPath=$FLUTTER_APP_DIR\windows\runner\resources\app_icon.ico" `
        -o "$MSI_OUTPUT"
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[ERROR] WiX MSI build failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }
    Write-Host "[SUCCESS] .msi installer created: $MSI_OUTPUT" -ForegroundColor Green
} else {
    Write-Error "[ERROR] WiX CLI (wix) not found. Install via: dotnet tool install --global wix --version 5.0.2 (hoặc bỏ qua bằng SKIP_MSI=1)"
}

Write-Host "`n================================================================" -ForegroundColor Green
Write-Host " [COMPLETED] Windows packaging finished successfully!" -ForegroundColor Green
Write-Host " Releases directory : $RELEASES_WIN_DIR" -ForegroundColor Green
Write-Host "================================================================" -ForegroundColor Green
