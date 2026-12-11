#!/usr/bin/env bash
set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_SRC="$PROJECT_ROOT/flutter_app/build/macos/Build/Products/Release/Sub-Video AI.app"
RELEASES_MAC_DIR="$PROJECT_ROOT/releases/macos"
DIST_DIR="$PROJECT_ROOT/dist"
STAGING_DIR="/tmp/sub_video_dmg_staging"

# Target architecture: arm64 (Apple Silicon) or x86_64 (Intel)
MACOS_ARCH="${MACOS_ARCH:-$(uname -m)}"
case "$MACOS_ARCH" in
  arm64|aarch64)
    MACOS_ARCH="arm64"
    RUST_TARGET="aarch64-apple-darwin"
    ;;
  x86_64|amd64)
    MACOS_ARCH="x86_64"
    RUST_TARGET="x86_64-apple-darwin"
    ;;
  *)
    echo "❌ Unsupported macOS architecture: $MACOS_ARCH (expected arm64 or x86_64)"
    exit 1
    ;;
esac
echo "🍎 Target architecture: $MACOS_ARCH ($RUST_TARGET)"

# Returns success only when the Mach-O file contains the target architecture.
binary_matches_arch() {
  local file="$1"
  [ -f "$file" ] || return 1
  local file_archs
  file_archs="$(lipo -archs "$file" 2>/dev/null || true)"
  [ -n "$file_archs" ] || return 0
  case "$MACOS_ARCH" in
    arm64) echo "$file_archs" | grep -qw "arm64" ;;
    x86_64) echo "$file_archs" | grep -qw "x86_64" ;;
    *) return 1 ;;
  esac
}

copy_if_arch_matches() {
  local src="$1"
  local dest="$2"
  if binary_matches_arch "$src"; then
    cp "$src" "$dest"
    return 0
  fi
  echo "⚠️ [SKIP] $src is not $MACOS_ARCH compatible"
  return 1
}


# Extract Version from pubspec.yaml (e.g. 1.0.0)
PUBSPEC_FILE="$PROJECT_ROOT/flutter_app/pubspec.yaml"
RAW_VERSION=$(grep '^version:' "$PUBSPEC_FILE" | head -n 1 | awk '{print $2}' | tr -d '[:space:]')
APP_VERSION=$(echo "$RAW_VERSION" | cut -d'+' -f1)
BUILD_NUM=$(echo "$RAW_VERSION" | cut -d'+' -f2)
if [ -z "$APP_VERSION" ]; then
  APP_VERSION="1.0.0"
fi
if [ -z "$BUILD_NUM" ] || [ "$BUILD_NUM" = "$APP_VERSION" ]; then
  BUILD_NUM="1"
fi

# Auto-sync AppConstants.appVersion in flutter_app/lib/core/app_constants.dart
CONSTANTS_FILE="$PROJECT_ROOT/flutter_app/lib/core/app_constants.dart"
if [ -f "$CONSTANTS_FILE" ]; then
  sed -i '' -E "s/appVersion = 'v?[0-9.]+'/appVersion = 'v${APP_VERSION}'/" "$CONSTANTS_FILE" || true
  sed -i '' -E "s/buildNumber = '[0-9]+'/buildNumber = '${BUILD_NUM}'/" "$CONSTANTS_FILE" || true
  echo "🔄 [SYNC] Synchronized AppConstants: v${APP_VERSION} (Build ${BUILD_NUM})"
fi

VERSIONED_DMG="$RELEASES_MAC_DIR/SubVideo-AI-macOS-${MACOS_ARCH}-v${APP_VERSION}.dmg"
LATEST_DMG="$RELEASES_MAC_DIR/SubVideo-AI-macOS-${MACOS_ARCH}.dmg"
LEGACY_DMG="$DIST_DIR/Sub-Video-AI-${MACOS_ARCH}.dmg"

echo "📦 [0/4] Tự động cập nhật và đóng gói Lõi Core mới nhất..."
bash "$PROJECT_ROOT/scripts/package_engine_patch.sh" "$(cat "$PROJECT_ROOT/py_engine/VERSION" | tr -d '[:space:]')"

echo "🔨 [1/4] Biên dịch Flutter Desktop App (Release)..."
# --split-debug-info: tách debug symbols (DWARF) khỏi bundle → app nhỏ hơn 10-30%.
# Symbols lưu ngoài (dist/symbols) — upload lên crash reporting service nếu cần.
(cd "$PROJECT_ROOT/flutter_app" && flutter build macos --release \
  --split-debug-info="$PROJECT_ROOT/dist/symbols/macos-$MACOS_ARCH")

echo "🐍 [2/4] Nhúng py_engine (.pyc), engine_manifest.json & Native Binaries vào Contents/Resources/..."
RESOURCES_DIR="$APP_SRC/Contents/Resources"
mkdir -p "$RESOURCES_DIR/py_engine"
rsync -av --delete "$PROJECT_ROOT/dist/engine_patch/py_engine/" "$RESOURCES_DIR/py_engine/"

# Build and bundle Rust PyO3 native extension (sub_video_rust) for macOS $MACOS_ARCH
if [ -f "$PROJECT_ROOT/rust_core/Cargo.toml" ] && command -v cargo >/dev/null 2>&1; then
  echo "🦀 [2.1/4] Kiểm thử và biên dịch Rust PyO3 Core (sub_video_rust) cho $MACOS_ARCH..."
  PYO3_PY="${PYO3_PYTHON:-}"
  if [ -z "$PYO3_PY" ] && [ -x "$PROJECT_ROOT/.venv/bin/python" ]; then
    PYO3_PY="$PROJECT_ROOT/.venv/bin/python"
  elif [ -z "$PYO3_PY" ] && command -v python3.11 >/dev/null 2>&1; then
    PYO3_PY="$(command -v python3.11)"
  elif [ -z "$PYO3_PY" ] && command -v python3 >/dev/null 2>&1; then
    PYO3_PY="$(command -v python3)"
  fi

  if [ -n "$PYO3_PY" ]; then
    export PYO3_PYTHON="$PYO3_PY"
  fi

  cargo test --manifest-path "$PROJECT_ROOT/rust_core/Cargo.toml" --target "$RUST_TARGET"
  RUSTFLAGS="-C link-arg=-undefined -C link-arg=dynamic_lookup" \
    cargo build --manifest-path "$PROJECT_ROOT/rust_core/Cargo.toml" --release --target "$RUST_TARGET" --features python-ext

  RUST_DYLIB="$PROJECT_ROOT/rust_core/target/$RUST_TARGET/release/libsub_video_rust.dylib"
  if [ ! -f "$RUST_DYLIB" ] && [ -f "$PROJECT_ROOT/rust_core/target/release/libsub_video_rust.dylib" ]; then
    RUST_DYLIB="$PROJECT_ROOT/rust_core/target/release/libsub_video_rust.dylib"
  fi

  if [ -f "$RUST_DYLIB" ] && binary_matches_arch "$RUST_DYLIB"; then
    cp "$RUST_DYLIB" "$RESOURCES_DIR/py_engine/sub_video_rust.cpython-311-darwin.so"
    ln -sf "sub_video_rust.cpython-311-darwin.so" "$RESOURCES_DIR/py_engine/sub_video_rust.so"
    cp "$RUST_DYLIB" "$PROJECT_ROOT/py_engine/sub_video_rust.cpython-311-darwin.so"
    echo "✅ Bundled Rust native extension: $RESOURCES_DIR/py_engine/sub_video_rust.cpython-311-darwin.so"
  else
    echo "⚠️ [WARN] libsub_video_rust.dylib ($MACOS_ARCH) not found after cargo build."
  fi
elif [ -f "$PROJECT_ROOT/rust_core/target/release/libsub_video_rust.dylib" ]; then
  if copy_if_arch_matches "$PROJECT_ROOT/rust_core/target/release/libsub_video_rust.dylib" "$RESOURCES_DIR/py_engine/sub_video_rust.cpython-311-darwin.so"; then
    ln -sf "sub_video_rust.cpython-311-darwin.so" "$RESOURCES_DIR/py_engine/sub_video_rust.so"
    echo "✅ Bundled pre-built Rust native extension into Resources/py_engine/"
  fi
fi

# Ensure rust_core/target and poc_tauri are never left inside .app Resources
rm -rf "$RESOURCES_DIR/poc_tauri" "$RESOURCES_DIR/rust_core" "$RESOURCES_DIR/py_engine/poc_tauri" "$RESOURCES_DIR/py_engine/rust_core" "$RESOURCES_DIR/py_engine/target"

if [ -f "$PROJECT_ROOT/releases/core/engine_manifest.json" ]; then
  cp "$PROJECT_ROOT/releases/core/engine_manifest.json" "$RESOURCES_DIR/engine_manifest.json"
elif [ -f "$PROJECT_ROOT/dist/engine_patch/engine_manifest.json" ]; then
  cp "$PROJECT_ROOT/dist/engine_patch/engine_manifest.json" "$RESOURCES_DIR/engine_manifest.json"
fi

if [ -f "$PROJECT_ROOT/config.yaml" ]; then
  cp "$PROJECT_ROOT/config.yaml" "$RESOURCES_DIR/config.yaml"
fi

if [ -f "$PROJECT_ROOT/rust_native/target/release/sub_video_vision_ocr" ]; then
  if copy_if_arch_matches "$PROJECT_ROOT/rust_native/target/release/sub_video_vision_ocr" "$RESOURCES_DIR/sub_video_vision_ocr"; then
    chmod +x "$RESOURCES_DIR/sub_video_vision_ocr"
  fi
elif [ -f "$PROJECT_ROOT/flutter_app/macos/Runner/sub_video_vision_ocr" ]; then
  if copy_if_arch_matches "$PROJECT_ROOT/flutter_app/macos/Runner/sub_video_vision_ocr" "$RESOURCES_DIR/sub_video_vision_ocr"; then
    chmod +x "$RESOURCES_DIR/sub_video_vision_ocr"
  fi
fi

if [ -f "$PROJECT_ROOT/rust_native/target/release/sub_video_inpaint" ]; then
  if copy_if_arch_matches "$PROJECT_ROOT/rust_native/target/release/sub_video_inpaint" "$RESOURCES_DIR/sub_video_inpaint"; then
    chmod +x "$RESOURCES_DIR/sub_video_inpaint"
  fi
fi

if [ -f "$PROJECT_ROOT/rust_native/target/release/libsub_video_audio_dsp.dylib" ]; then
  copy_if_arch_matches "$PROJECT_ROOT/rust_native/target/release/libsub_video_audio_dsp.dylib" "$RESOURCES_DIR/libsub_video_audio_dsp.dylib" || true
elif [ -f "$PROJECT_ROOT/flutter_app/macos/Runner/libsub_video_audio_dsp.dylib" ]; then
  copy_if_arch_matches "$PROJECT_ROOT/flutter_app/macos/Runner/libsub_video_audio_dsp.dylib" "$RESOURCES_DIR/libsub_video_audio_dsp.dylib" || true
fi

echo "📂 [3/4] Sao chép Sub-Video AI.app và tạo liên kết /Applications..."
mkdir -p "$RELEASES_MAC_DIR"
mkdir -p "$DIST_DIR"
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR"
cp -R "$APP_SRC" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

echo "💿 [4/4] Tạo file DMG nén bằng hdiutil..."
# ULMO (LZMA): nhỏ hơn UDZO 15-25%, yêu cầu macOS 10.15+.
# DMG_FORMAT=UDZO để giữ tương thích Catalina cũ khi cần.
DMG_FORMAT="${DMG_FORMAT:-ULMO}"
rm -f "$VERSIONED_DMG" "$LATEST_DMG" "$LEGACY_DMG"
hdiutil create -volname "Sub-Video AI" \
  -srcfolder "$STAGING_DIR" \
  -ov -format "$DMG_FORMAT" \
  "$VERSIONED_DMG"

cp "$VERSIONED_DMG" "$LATEST_DMG"
cp "$VERSIONED_DMG" "$LEGACY_DMG"

rm -rf "$STAGING_DIR"

if [ -d "/Applications" ] && [ -w "/Applications" ]; then
  echo "💻 [SYNC] Đồng bộ bản mới nhất vào /Applications/Sub-Video AI.app..."
  rm -rf "/Applications/Sub-Video AI.app"
  cp -R "$APP_SRC" /Applications/
  xattr -cr "/Applications/Sub-Video AI.app" 2>/dev/null || true
fi

echo ""
echo "=============================================================================="
echo "🎉 TẠO FILE CÀI ĐẶT DMG THÀNH CÔNG!"
echo "🍎 Kiến trúc            : $MACOS_ARCH"
echo "📁 Thư mục phát hành Mac : $RELEASES_MAC_DIR"
echo "📦 DMG theo phiên bản    : $VERSIONED_DMG ($(ls -lh "$VERSIONED_DMG" | awk '{print $5}'))"
echo "📦 DMG mới nhất          : $LATEST_DMG"
echo "=============================================================================="
