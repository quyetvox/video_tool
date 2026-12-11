import 'dart:ffi' show Abi;
import 'dart:io';

/// True only on Apple Silicon (arm64) Macs.
///
/// Intel Macs do not support MLX or Metal (MPS), so callers should fall back to
/// OpenAI Whisper and CPU-based AI packages there.
bool get isAppleSilicon {
  if (!Platform.isMacOS) return false;
  try {
    return Abi.current() == Abi.macosArm64;
  } catch (_) {
    return false;
  }
}
