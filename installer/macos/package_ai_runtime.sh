#!/usr/bin/env bash
# ==============================================================================
# Sub-Video AI: macOS ARM64 AI Runtime Packager
# Packages Demucs, MLX-Whisper, PyTorch into SubVideo-AI-Runtime-macOS-arm64.zip
# ==============================================================================
set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_DIR="${1:-$PROJECT_ROOT/releases/ai}"
mkdir -p "$OUTPUT_DIR"

STAGING_DIR="$PROJECT_ROOT/dist/ai_runtime_macos_staging"
SITE_PACKAGES="$STAGING_DIR/site-packages"

rm -rf "$STAGING_DIR"
mkdir -p "$SITE_PACKAGES"

PYTHON_BIN=""
if [ -x "$PROJECT_ROOT/.venv/bin/python3" ]; then
  PYTHON_BIN="$PROJECT_ROOT/.venv/bin/python3"
elif [ -x "$PROJECT_ROOT/venv/bin/python3" ]; then
  PYTHON_BIN="$PROJECT_ROOT/venv/bin/python3"
elif command -v python3.11 >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python3.11)"
elif command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python3)"
else
  echo "❌ Python 3.11 not found (.venv/bin/python3 or python3.11)."
  exit 1
fi

PY_VER="$("$PYTHON_BIN" -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')")"
if [ "$PY_VER" != "3.11" ] && [ "${ALLOW_NON_311:-0}" != "1" ]; then
  echo "❌ Target embedded runtime is Python 3.11, but selected $PYTHON_BIN is Python $PY_VER."
  echo "   Create/use .venv with Python 3.11 or set ALLOW_NON_311=1 to override."
  exit 1
fi

echo "Using Python ($PY_VER): $PYTHON_BIN"

REQ_FILE="$PROJECT_ROOT/py_engine/requirements-ai-macos.txt"
if [ ! -f "$REQ_FILE" ]; then
  echo "❌ Missing requirements file: $REQ_FILE"
  exit 1
fi

echo "📦 Installing macOS AI packages to staging ($SITE_PACKAGES)..."
"$PYTHON_BIN" -m pip install --no-cache-dir --upgrade --target "$SITE_PACKAGES" -r "$REQ_FILE"
find "$SITE_PACKAGES" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true

cat <<EOF > "$STAGING_DIR/runtime_info.json"
{
  "version": "1.0.0",
  "platform": "macos-arm64",
  "type": "ai_runtime",
  "python_version": "3.11",
  "packages": [
    "mlx-whisper",
    "torch",
    "torchaudio",
    "demucs",
    "numpy",
    "soundfile",
    "scipy",
    "opencv-python-headless",
    "pillow",
    "playwright"
  ],
  "required_imports": [
    "torch",
    "torchaudio",
    "demucs",
    "mlx_whisper",
    "numpy",
    "soundfile",
    "scipy",
    "cv2",
    "PIL",
    "playwright"
  ]
}
EOF

ZIP_OUTPUT="$OUTPUT_DIR/SubVideo-AI-Runtime-macOS-arm64.zip"
rm -f "$ZIP_OUTPUT"

echo "🗜️ Compressing to $ZIP_OUTPUT..."
(cd "$STAGING_DIR" && zip -r -q -9 "$ZIP_OUTPUT" .)

FILE_SIZE=$(du -sh "$ZIP_OUTPUT" | awk '{print $1}')
SHA256=$(shasum -a 256 "$ZIP_OUTPUT" | awk '{print $1}')

echo "================================================================"
echo "🎉 macOS AI Runtime Package created successfully!"
echo "📍 Output: $ZIP_OUTPUT"
echo "📊 Size  : $FILE_SIZE"
echo "🔑 SHA256: $SHA256"
echo "================================================================"
