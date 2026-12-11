# ==============================================================================
# Sub-Video AI: Runtime Component Packager (PowerShell)
# Đóng gói các thành phần "cài lần đầu khi chạy app" (first-run download):
#   1. SubVideo-FFmpeg-Win64.zip   -> bin/ffmpeg.exe + bin/ffprobe.exe
#   2. SubVideo-PyCloud-Win64.zip  -> site-packages/ (google-genai, gcs, auth, yt-dlp)
#   3. runtime_manifest.json       -> sha256/size/url cho RuntimeComponentsService (Flutter)
# Các pack được upload lên release "components-v1" (rolling) bởi CI workflow.
#
# Env hỗ trợ: FFMPEG_COMPONENT_URL (ghi đè URL tải ffmpeg)
# ==============================================================================

$ErrorActionPreference = "Stop"

$ROOT_DIR = (Resolve-Path "$PSScriptRoot\..\..").Path
$RELEASE_DIR = "$ROOT_DIR\flutter_app\build\windows\x64\runner\Release"
$PY_EXE = "$RELEASE_DIR\python\python.exe"
$CACHE_FFMPEG = "$ROOT_DIR\.cache_ffmpeg_win"
$COMPONENTS_OUT = "$ROOT_DIR\releases\components"
$STAGING_ROOT = "$ROOT_DIR\dist\components_staging"
$CLOUD_REQUIREMENTS = "$ROOT_DIR\py_engine\requirements-cloud.txt"
$COMPONENTS_RELEASE_TAG = "components-v1"
$MANIFEST_URL_BASE = "https://github.com/quyetvox/video_tool/releases/download/$COMPONENTS_RELEASE_TAG"

$FFMPEG_URLS = @(
    $env:FFMPEG_COMPONENT_URL,
    "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip",
    "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip"
) | Where-Object { $_ }

if (-not (Test-Path $COMPONENTS_OUT)) {
    New-Item -ItemType Directory -Path $COMPONENTS_OUT -Force | Out-Null
}

function Get-FileSha256([string]$Path) {
    return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Add-DirectoryToZip([string]$ZipPath, [string]$SourceDir) {
    if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
    Compress-Archive -Path "$SourceDir\*" -DestinationPath $ZipPath -CompressionLevel Optimal -Force
}

Write-Host "================================================================" -ForegroundColor Cyan
Write-Host " [COMPONENTS] Packaging runtime component packs (first-run downloads)" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan

# ── 1. Ensure FFmpeg binaries are available (cache -> download) ──────────────
$FFMPEG_EXE = $null
$FFPROBE_EXE = $null

$FFMPEG_ZIP = "$CACHE_FFMPEG\ffmpeg-release-essentials.zip"
$FFMPEG_EXTRACTED = "$CACHE_FFMPEG\extracted"

if (-not ((Test-Path $FFMPEG_EXTRACTED) -and
    (Get-ChildItem $FFMPEG_EXTRACTED -Recurse -Filter "ffmpeg.exe" -ErrorAction SilentlyContinue | Select-Object -First 1))) {
    if (-not (Test-Path $CACHE_FFMPEG)) {
        New-Item -ItemType Directory -Path $CACHE_FFMPEG -Force | Out-Null
    }
    if (-not (Test-Path $FFMPEG_ZIP)) {
        $DOWNLOADED = $false
        foreach ($url in $FFMPEG_URLS) {
            for ($attempt = 1; $attempt -le 3 -and -not $DOWNLOADED; $attempt++) {
                try {
                    Write-Host "Downloading FFmpeg (attempt $attempt/3): $url" -ForegroundColor Yellow
                    Invoke-WebRequest -Uri $url -OutFile $FFMPEG_ZIP -UseBasicParsing -TimeoutSec 600
                    if ((Get-Item $FFMPEG_ZIP).Length -gt 10MB) { $DOWNLOADED = $true }
                    else { throw "Downloaded archive is unexpectedly small" }
                } catch {
                    Write-Warning "FFmpeg download failed: $($_.Exception.Message)"
                    if (Test-Path $FFMPEG_ZIP) { Remove-Item $FFMPEG_ZIP -Force -ErrorAction SilentlyContinue }
                    if ($attempt -lt 3) { Start-Sleep -Seconds (5 * $attempt) }
                }
            }
            if ($DOWNLOADED) { break }
        }
        if (-not $DOWNLOADED) {
            throw "Unable to download FFmpeg from all mirrors; cannot package the FFmpeg component pack."
        }
    }
    if (Test-Path $FFMPEG_EXTRACTED) { Remove-Item -Recurse -Force $FFMPEG_EXTRACTED }
    Expand-Archive -Path $FFMPEG_ZIP -DestinationPath $FFMPEG_EXTRACTED -Force
}

$FFMPEG_EXE = Get-ChildItem $FFMPEG_EXTRACTED -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1
$FFPROBE_EXE = Get-ChildItem $FFMPEG_EXTRACTED -Recurse -Filter "ffprobe.exe" | Select-Object -First 1
if (-not $FFMPEG_EXE -or -not $FFPROBE_EXE) {
    throw "ffmpeg.exe/ffprobe.exe not found in $FFMPEG_EXTRACTED after download/extract."
}

# ── 2. FFmpeg component pack ─────────────────────────────────────────────────
# Layout: zip root = <componentsDir>\ffmpeg\ (bin/ffmpeg.exe, bin/ffprobe.exe, runtime_info.json)
$FFMPEG_STAGING = "$STAGING_ROOT\ffmpeg"
if (Test-Path $FFMPEG_STAGING) { Remove-Item -Recurse -Force $FFMPEG_STAGING }
New-Item -ItemType Directory -Path "$FFMPEG_STAGING\bin" -Force | Out-Null
Copy-Item $FFMPEG_EXE.FullName "$FFMPEG_STAGING\bin\ffmpeg.exe" -Force
Copy-Item $FFPROBE_EXE.FullName "$FFMPEG_STAGING\bin\ffprobe.exe" -Force

@{
    type = "ffmpeg"
    platform = "win64"
    required_files = @("bin/ffmpeg.exe", "bin/ffprobe.exe")
} | ConvertTo-Json | Set-Content -Path "$FFMPEG_STAGING\runtime_info.json" -Encoding UTF8

$FFMPEG_PACK = "$COMPONENTS_OUT\SubVideo-FFmpeg-Win64.zip"
Write-Host "Compressing FFmpeg component pack..." -ForegroundColor Yellow
Add-DirectoryToZip -ZipPath $FFMPEG_PACK -SourceDir $FFMPEG_STAGING

# ── 3. Python cloud component pack (pip install --target) ────────────────────
if (-not (Test-Path $PY_EXE)) {
    throw "Embedded python not found at $PY_EXE; run bundle_embedded_python_windows.ps1 first."
}
if (-not (Test-Path $CLOUD_REQUIREMENTS)) {
    throw "Cloud requirements not found: $CLOUD_REQUIREMENTS"
}

$CLOUD_STAGING = "$STAGING_ROOT\py_cloud"
if (Test-Path $CLOUD_STAGING) { Remove-Item -Recurse -Force $CLOUD_STAGING }
New-Item -ItemType Directory -Path "$CLOUD_STAGING\site-packages" -Force | Out-Null

Write-Host "Installing cloud Python deps into component staging (--target)..." -ForegroundColor Yellow
& "$PY_EXE" -m pip install --no-cache-dir --disable-pip-version-check --target "$CLOUD_STAGING\site-packages" -r "$CLOUD_REQUIREMENTS"
if ($LASTEXITCODE -ne 0) {
    throw "pip install of cloud requirements failed with exit code $LASTEXITCODE."
}

@{
    type = "py_cloud"
    platform = "win64"
    required_dirs = @("yt_dlp", "google/genai", "google/cloud/storage", "google/oauth2")
} | ConvertTo-Json | Set-Content -Path "$CLOUD_STAGING\runtime_info.json" -Encoding UTF8

$CLOUD_PACK = "$COMPONENTS_OUT\SubVideo-PyCloud-Win64.zip"
Write-Host "Compressing Python cloud component pack..." -ForegroundColor Yellow
Add-DirectoryToZip -ZipPath $CLOUD_PACK -SourceDir $CLOUD_STAGING

# ── 4. Manifest ──────────────────────────────────────────────────────────────
$manifest = [ordered]@{
    version = "1.0.0"
    generated_at = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    release_tag = $COMPONENTS_RELEASE_TAG
    components = [ordered]@{
        ffmpeg_win64 = [ordered]@{
            filename = (Split-Path $FFMPEG_PACK -Leaf)
            url = "$MANIFEST_URL_BASE/$(Split-Path $FFMPEG_PACK -Leaf)"
            size = (Get-Item $FFMPEG_PACK).Length
            sha256 = Get-FileSha256 $FFMPEG_PACK
            install_subdir = "ffmpeg"
            description = "FFmpeg + FFprobe static builds for Windows x64 (video render, blur, thumbnails)"
        }
        py_cloud_win64 = [ordered]@{
            filename = (Split-Path $CLOUD_PACK -Leaf)
            url = "$MANIFEST_URL_BASE/$(Split-Path $CLOUD_PACK -Leaf)"
            size = (Get-Item $CLOUD_PACK).Length
            sha256 = Get-FileSha256 $CLOUD_PACK
            install_subdir = "py_cloud"
            description = "Google GenAI/Storage/Auth + yt-dlp (Movie Review, Vlog Story, GCS Sync, Media Downloader)"
        }
    }
}

$MANIFEST_OUT = "$COMPONENTS_OUT\runtime_manifest.json"
$manifest | ConvertTo-Json -Depth 5 | Set-Content -Path $MANIFEST_OUT -Encoding UTF8

Write-Host ""
Get-ChildItem $COMPONENTS_OUT | ForEach-Object {
    Write-Host ("  {0,10:N1} MB  {1}" -f ($_.Length / 1MB), $_.Name) -ForegroundColor Green
}
Write-Host "[SUCCESS] Runtime component packs ready in $COMPONENTS_OUT" -ForegroundColor Green
