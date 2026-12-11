#!/usr/bin/env bash
# ==============================================================================
# Sub-Video AI: macOS AI Runtime Packager (Apple Silicon + Intel)
# Packages Demucs, Whisper, PyTorch into SubVideo-AI-Runtime-macOS-<arch>.zip
#   MACOS_ARCH=arm64  -> MLX-Whisper + PyTorch (Apple Silicon)
#   MACOS_ARCH=x86_64 -> OpenAI Whisper + PyTorch 2.2.2 (Intel)
# ==============================================================================
set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_DIR="${1:-$PROJECT_ROOT/releases/ai}"
mkdir -p "$OUTPUT_DIR"

MACOS_ARCH="${MACOS_ARCH:-$(uname -m)}"
case "$MACOS_ARCH" in
  arm64|aarch64)
    MACOS_ARCH="arm64"
    PLATFORM_KEY="macos-arm64"
    ZIP_SUFFIX="macOS-arm64"
    REQ_FILE="$PROJECT_ROOT/py_engine/requirements-ai-macos.txt"
    ASR_PACKAGE="mlx-whisper"
    ASR_MODULE="mlx_whisper"
    ;;
  x86_64|amd64)
    MACOS_ARCH="x86_64"
    PLATFORM_KEY="macos-x64"
    ZIP_SUFFIX="macOS-x64"
    REQ_FILE="$PROJECT_ROOT/py_engine/requirements-ai-macos-x64.txt"
    ASR_PACKAGE="openai-whisper"
    ASR_MODULE="whisper"
    ;;
  *)
    echo "❌ Unsupported macOS architecture: $MACOS_ARCH (expected arm64 or x86_64)"
    exit 1
    ;;
esac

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

PY_ARCH="$("$PYTHON_BIN" -c "import platform; print(platform.machine())")"
if [ "$PY_ARCH" != "$MACOS_ARCH" ]; then
  echo "❌ Python binary architecture ($PY_ARCH) does not match MACOS_ARCH=$MACOS_ARCH."
  echo "   Use a $MACOS_ARCH Python 3.11 interpreter for this runtime (e.g. run on an Intel Mac or via arch -x86_64)."
  exit 1
fi

if [ ! -f "$REQ_FILE" ]; then
  echo "❌ Missing requirements file: $REQ_FILE"
  exit 1
fi

echo "📦 Installing macOS $MACOS_ARCH AI packages to staging ($SITE_PACKAGES)..."
"$PYTHON_BIN" -m pip install --no-cache-dir --upgrade --target "$SITE_PACKAGES" -r "$REQ_FILE"
find "$SITE_PACKAGES" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true

cat <<EOF > "$STAGING_DIR/runtime_info.json"
{
  "version": "1.0.0",
  "platform": "$PLATFORM_KEY",
  "type": "ai_runtime",
  "python_version": "3.11",
  "packages": [
    "$ASR_PACKAGE",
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
    "$ASR_MODULE",
    "numpy",
    "soundfile",
    "scipy",
    "cv2",
    "PIL",
    "playwright"
  ]
}
EOF

ZIP_OUTPUT="$OUTPUT_DIR/SubVideo-AI-Runtime-$ZIP_SUFFIX.zip"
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
