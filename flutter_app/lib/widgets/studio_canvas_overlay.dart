import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../core/studio_state_notifier.dart';
import '../models/studio_state.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'studio_visual_gizmo_overlay.dart';

class StudioCanvasOverlay extends ConsumerStatefulWidget {
  final double currentSeconds;
  final double aspectRatio;
  final bool isPlaying;

  static Size lastCanvasSize = const Size(640, 360);

  const StudioCanvasOverlay({
    super.key,
    required this.currentSeconds,
    this.aspectRatio = 16 / 9,
    this.isPlaying = false,
  });

  @override
  ConsumerState<StudioCanvasOverlay> createState() => _StudioCanvasOverlayState();
}

class _StudioCanvasOverlayState extends ConsumerState<StudioCanvasOverlay> {
  bool _isSubSelected = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final toolMode = ref.watch(studioToolModeProvider);
    // Only render multi-track overlay graphics and subtitles in composite mode
    if (toolMode != StudioToolMode.composite) {
      return const SizedBox.shrink();
    }

    final studioState = ref.watch(studioStateProvider);
    final studioNotifier = ref.read(studioStateProvider.notifier);
    final activeGizmoLayer = ref.watch(activeStudioGizmoLayerProvider);

    // Filter overlay clips active at current time
    final activeClips = studioState.overlayClips.where((c) {
      return widget.currentSeconds >= c.start && widget.currentSeconds <= c.end;
    }).toList();

    // Find active subtitle at current time, fallback to first sub or sample dummy when editing style
    final isEditingSub = activeGizmoLayer == StudioGizmoLayer.primarySub ||
        activeGizmoLayer == StudioGizmoLayer.secondarySub;

    final activeSub = studioState.subtitles.where((s) {
      return widget.currentSeconds >= s.start && widget.currentSeconds <= s.end;
    }).firstOrNull ??
        (_isSubSelected ? studioState.subtitles.firstOrNull : null) ??
        (isEditingSub
            ? SubtitleClip(
                id: 'sample_preview',
                start: 0.0,
                end: 9999.0,
                textOrig: 'Sample Secondary Subtitle Preview',
                textTrans: 'Phụ đề tiếng Việt mẫu trực quan',
                textSecondary: 'Sample Secondary Subtitle Preview',
              )
            : null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final canvasW = constraints.maxWidth;
        final canvasH = constraints.maxHeight;
        StudioCanvasOverlay.lastCanvasSize = Size(canvasW, canvasH);

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            // 1. Render Overlay Clips (Images & Inpaint Blur Boxes)
            ...activeClips.map((clip) {
              final isSelected = studioState.selectedClipId == clip.id;
              final isInpaint = clip.isInpaint;
              final accentColor = isInpaint ? c.info : c.ai;
              final leftPx = (clip.x / 100.0) * canvasW;
              final topPx = (clip.y / 100.0) * canvasH;
              final widthPx = ((clip.width / 100.0) * canvasW).clamp(24.0, canvasW);
              final heightPx = ((clip.height / 100.0) * canvasH).clamp(24.0, canvasH);

              return Positioned(
                left: leftPx,
                top: topPx,
                width: widthPx,
                height: heightPx,
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    // Body - Move Drag
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        setState(() => _isSubSelected = false);
                        studioNotifier.selectClip(clip.id);
                      },
                      onPanUpdate: (details) {
                        final dxPct = (details.delta.dx / canvasW) * 100.0;
                        final dyPct = (details.delta.dy / canvasH) * 100.0;
                        studioNotifier.updateOverlayClipGeometry(
                          clip.id,
                          x: (clip.x + dxPct).clamp(0.0, 95.0),
                          y: (clip.y + dyPct).clamp(0.0, 95.0),
                        );
                      },
                      child: isInpaint
                          ? _buildInpaintClipVisual(clip)
                          : Opacity(
                              opacity: clip.opacity,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(clip.borderRadius), // ui-exempt: user clip borderRadius
                                child: File(clip.imagePath).existsSync()
                                    ? Image.file(
                                        File(clip.imagePath),
                                        fit: BoxFit.fill,
                                        errorBuilder: (ctx, err, stack) => _buildPlaceholder(),
                                      )
                                    : _buildPlaceholder(),
                              ),
                            ),
                    ),

                    // Selection Border & External Tag (Hidden during playback for true WYSIWYG parity)
                    if (isSelected && !widget.isPlaying) ...[
                      IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: accentColor, width: 1.5),
                            borderRadius: BorderRadius.circular(clip.borderRadius), // ui-exempt: user clip borderRadius
                          ),
                        ),
                      ),
                      // Compact external label above top edge so inside is 100% visible
                      Positioned(
                        top: -20,
                        left: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                          ),
                          child: Text(
                            isInpaint
                                ? (clip.inpaintEngine == 'apple_vision_inpaint'
                                    ? '🤖 AI Inpaint'
                                    : (clip.inpaintEngine == 'box_color'
                                        ? '🔲 Hộp Che'
                                        : '🧹 Che Mờ'))
                                : (clip.name.isNotEmpty ? clip.name : 'Lớp phủ'),
                            style: t.caption.copyWith(
                              color: Colors.white, // ui-exempt: video canvas gizmo tag text
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ] else if (!widget.isPlaying && isInpaint) ...[
                      // Subtle hairline guide when unselected in editor so user can locate and tap it
                      IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: accentColor.tint(0.28),
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(clip.borderRadius), // ui-exempt: user clip borderRadius
                          ),
                        ),
                      ),
                    ],

                    // 4 Corner Resize Handles (Independent Hit Targets - Hidden during playback)
                    if (isSelected && !widget.isPlaying) ...[
                      // Top-Left Handle
                      _buildHandle(
                        left: -6,
                        top: -6,
                        color: accentColor,
                        cursor: SystemMouseCursors.resizeUpLeft,
                        onDrag: (delta) {
                          final dxPct = (delta.dx / canvasW) * 100.0;
                          final dyPct = (delta.dy / canvasH) * 100.0;
                          final newX = (clip.x + dxPct).clamp(0.0, clip.x + clip.width - 5.0);
                          final newY = (clip.y + dyPct).clamp(0.0, clip.y + clip.height - 5.0);
                          final newW = (clip.width - (newX - clip.x)).clamp(5.0, 100.0);
                          final newH = (clip.height - (newY - clip.y)).clamp(5.0, 100.0);
                          studioNotifier.updateOverlayClipGeometry(clip.id, x: newX, y: newY, width: newW, height: newH);
                        },
                      ),

                      // Top-Right Handle
                      _buildHandle(
                        right: -6,
                        top: -6,
                        color: accentColor,
                        cursor: SystemMouseCursors.resizeUpRight,
                        onDrag: (delta) {
                          final dxPct = (delta.dx / canvasW) * 100.0;
                          final dyPct = (delta.dy / canvasH) * 100.0;
                          final newY = (clip.y + dyPct).clamp(0.0, clip.y + clip.height - 5.0);
                          final newW = (clip.width + dxPct).clamp(5.0, 100.0);
                          final newH = (clip.height - (newY - clip.y)).clamp(5.0, 100.0);
                          studioNotifier.updateOverlayClipGeometry(clip.id, y: newY, width: newW, height: newH);
                        },
                      ),

                      // Bottom-Left Handle
                      _buildHandle(
                        left: -6,
                        bottom: -6,
                        color: accentColor,
                        cursor: SystemMouseCursors.resizeDownLeft,
                        onDrag: (delta) {
                          final dxPct = (delta.dx / canvasW) * 100.0;
                          final dyPct = (delta.dy / canvasH) * 100.0;
                          final newX = (clip.x + dxPct).clamp(0.0, clip.x + clip.width - 5.0);
                          final newW = (clip.width - (newX - clip.x)).clamp(5.0, 100.0);
                          final newH = (clip.height + dyPct).clamp(5.0, 100.0);
                          studioNotifier.updateOverlayClipGeometry(clip.id, x: newX, width: newW, height: newH);
                        },
                      ),

                      // Bottom-Right Handle
                      _buildHandle(
                        right: -6,
                        bottom: -6,
                        color: accentColor,
                        cursor: SystemMouseCursors.resizeDownRight,
                        onDrag: (delta) {
                          final dxPct = (delta.dx / canvasW) * 100.0;
                          final dyPct = (delta.dy / canvasH) * 100.0;
                          final newW = (clip.width + dxPct).clamp(5.0, 100.0);
                          final newH = (clip.height + dyPct).clamp(5.0, 100.0);
                          studioNotifier.updateOverlayClipGeometry(clip.id, width: newW, height: newH);
                        },
                      ),
                    ],
                  ],
                ),
              );
            }),

            // 1.5. Realtime Inpaint Box Preview
            if (studioState.inpaintConfig.enabled)
              _buildInpaintGizmo(context, studioState.inpaintConfig, canvasW, canvasH, studioNotifier),

            // 1.8. Realtime Watermark Preview
            if (studioState.inpaintConfig.watermarkEnabled)
              _buildWatermarkGizmo(context, studioState.inpaintConfig, canvasW, canvasH, studioNotifier),


            // 2. Realtime Subtitle Preview & Interactive Drag/Resize
            if (activeSub != null) ...[
              _buildSubtitleGizmo(context, activeSub, studioState.subStyle, canvasW, canvasH, studioNotifier),
              if (studioState.subStyle.separateSecPos &&
                  studioState.subStyle.showSubSub &&
                  activeSub.displayText.isNotEmpty)
                _buildIndependentSecSubtitleGizmo(context, activeSub, studioState.subStyle, canvasW, canvasH, studioNotifier),
            ],

            // 3. Unified WYSIWYG Gizmo Handles & Floating Toolbar (Only shown when paused)
            if (!widget.isPlaying)
              StudioVisualGizmoOverlay(
                canvasSize: Size(canvasW, canvasH),
                studioState: studioState,
                studioNotifier: studioNotifier,
              ),
          ],
        );
      },
    );
  }

  Widget _buildInpaintClipVisual(OverlayClip clip) {
    final effectiveRadius = clip.borderRadius > 0 ? clip.borderRadius : AppRadius.control;
    final borderRadius = BorderRadius.circular(effectiveRadius); // ui-exempt: user clip borderRadius

    if (clip.inpaintEngine == 'box_color') {
      final effectiveOpacity = (clip.boxOpacity * clip.opacity).clamp(0.0, 1.0);
      final bgColor = _parseColor(clip.boxColor).withOpacity(effectiveOpacity);
      final borderColor = clip.borderWidth > 0 ? _parseColor(clip.borderColor) : Colors.transparent;
      return Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: borderRadius,
          border: clip.borderWidth > 0 ? Border.all(color: borderColor, width: clip.borderWidth.toDouble()) : null,
        ),
      );
    }

    // Default blur engines: 'ffmpeg_blur', 'apple_vision_inpaint', 'opencv'
    // Đồng bộ công thức làm mờ 100% khớp với export py_engine/composite_render.py:
    // sigma = (blurRadius * 0.45), không ám màu đỏ/hồng/đen giả tạo, nền trong suốt thuần khiết
    final isAi = clip.inpaintEngine == 'apple_vision_inpaint' || clip.inpaintEngine == 'opencv';
    final rawRadius = isAi
        ? (clip.blurRadius < 25 ? 25 : clip.blurRadius)
        : clip.blurRadius;
    final sigma = (rawRadius * 0.45).clamp(2.0, 35.0);

    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: borderRadius,
          ),
        ),
      ),
    );
  }

  Color _parseColor(String hex, {Color fallback = Colors.white}) { // ui-exempt: user subtitle/box hex color parser fallback
    try {
      var str = hex.replaceAll('#', '').replaceAll('rgba(', '').replaceAll(')', '').trim();
      if (str.startsWith('0x')) str = str.substring(2);
      if (str.length == 6) {
        return Color(int.parse('FF$str', radix: 16));
      } else if (str.length == 8) {
        return Color(int.parse(str, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  Widget _buildInpaintGizmo(
    BuildContext context,
    StudioInpaintConfig inpaint,
    double canvasW,
    double canvasH,
    StudioStateNotifier studioNotifier,
  ) {
    if (!inpaint.enabled || inpaint.region.length < 4) return const SizedBox.shrink();
    final ymin = inpaint.region[0].clamp(0.0, 1.0);
    final xmin = inpaint.region[1].clamp(0.0, 1.0);
    final ymax = inpaint.region[2].clamp(ymin + 0.01, 1.0);
    final xmax = inpaint.region[3].clamp(xmin + 0.01, 1.0);

    final leftPx = xmin * canvasW;
    final topPx = ymin * canvasH;
    final widthPx = (xmax - xmin) * canvasW;
    final heightPx = (ymax - ymin) * canvasH;

    final c = context.colors;
    final t = context.text;
    final isBoxColor = inpaint.engine == 'box_color';
    final boxColor = _parseColor(inpaint.color).withOpacity(inpaint.opacity.clamp(0.0, 1.0));
    final borderColor = isBoxColor && inpaint.borderWidth > 0
        ? _parseColor(inpaint.borderColor)
        : (widget.isPlaying ? Colors.transparent : c.info.tint(0.5));
    final borderWidth = isBoxColor && inpaint.borderWidth > 0
        ? inpaint.borderWidth.toDouble()
        : (widget.isPlaying ? 0.0 : 1.0);
    final borderRadius = isBoxColor
        ? inpaint.borderRadius.toDouble()
        : 6.0;

    if (!isBoxColor) {
      final isAi = inpaint.engine == 'apple_vision_inpaint' || inpaint.engine == 'opencv';
      final rawRadius = isAi
          ? (inpaint.blurRadius < 25 ? 25 : inpaint.blurRadius)
          : inpaint.blurRadius;
      final sigma = (rawRadius * 0.45).clamp(2.0, 35.0);

      return Positioned(
        left: leftPx,
        top: topPx,
        width: widthPx,
        height: heightPx,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            ref.read(isGizmoActiveProvider.notifier).state = true;
            ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.inpaint;
            ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.inpaint;
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(borderRadius), // ui-exempt: user inpaint borderRadius
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        border: borderWidth > 0 ? Border.all(color: borderColor, width: borderWidth) : null,
                        borderRadius: BorderRadius.circular(borderRadius), // ui-exempt: user inpaint borderRadius
                      ),
                    ),
                  ),
                ),
              ),
              if (!widget.isPlaying)
                Positioned(
                  top: -18,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1),
                    decoration: BoxDecoration(
                      color: c.info,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Text(
                      '🧹 Inpaint Box',
                      style: t.caption.copyWith(
                        color: Colors.white, // ui-exempt: video canvas gizmo tag text
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Positioned(
      left: leftPx,
      top: topPx,
      width: widthPx,
      height: heightPx,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ref.read(isGizmoActiveProvider.notifier).state = true;
          ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.inpaint;
          ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.inpaint;
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: boxColor,
                  border: borderWidth > 0 ? Border.all(color: borderColor, width: borderWidth) : null,
                  borderRadius: BorderRadius.circular(borderRadius), // ui-exempt: user inpaint borderRadius
                ),
              ),
            ),
            if (!widget.isPlaying)
              Positioned(
                top: -18,
                left: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1),
                  decoration: BoxDecoration(
                    color: c.info,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Text(
                    '🧹 Inpaint Box',
                    style: t.caption.copyWith(
                      color: Colors.white, // ui-exempt: video canvas gizmo tag text
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWatermarkGizmo(
    BuildContext context,
    StudioInpaintConfig inpaint,
    double canvasW,
    double canvasH,
    StudioStateNotifier studioNotifier,
  ) {
    if (!inpaint.watermarkEnabled || inpaint.watermarkRegion.length < 4) return const SizedBox.shrink();
    final ymin = inpaint.watermarkRegion[0].clamp(0.0, 1.0);
    final xmin = inpaint.watermarkRegion[1].clamp(0.0, 1.0);
    final ymax = inpaint.watermarkRegion[2].clamp(ymin + 0.01, 1.0);
    final xmax = inpaint.watermarkRegion[3].clamp(xmin + 0.01, 1.0);

    final leftPx = xmin * canvasW;
    final topPx = ymin * canvasH;
    final widthPx = ((xmax - xmin) * canvasW).clamp(24.0, canvasW);
    final heightPx = ((ymax - ymin) * canvasH).clamp(16.0, canvasH);

    final hasImage = inpaint.watermarkImagePath.isNotEmpty &&
        File(inpaint.watermarkImagePath).existsSync();

    return Positioned(
      left: leftPx,
      top: topPx,
      width: widthPx,
      height: heightPx,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ref.read(isGizmoActiveProvider.notifier).state = true;
          ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.watermark;
          ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.watermark;
        },
        child: Opacity(
          opacity: inpaint.watermarkOpacity.clamp(0.1, 1.0),
          child: Container(
            decoration: BoxDecoration(
              border: widget.isPlaying ? null : Border.all(color: context.colors.success.tint(0.7), width: 1.0),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              color: widget.isPlaying ? Colors.transparent : context.colors.canvasBg.tint(0.25),
            ),
            child: hasImage
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    child: Image.file(
                      File(inpaint.watermarkImagePath),
                      fit: BoxFit.contain,
                    ),
                  )
                : Center(
                    child: Text(
                      '🏷️ LOGO',
                      style: TextStyle(
                        fontSize: (heightPx * 0.45).clamp(8.0, 14.0), // ui-exempt: WYSIWYG watermark preview
                        fontWeight: FontWeight.w600,
                        color: Colors.white70, // ui-exempt: video canvas watermark placeholder
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubtitleGizmo(
    BuildContext context,
    SubtitleClip activeSub,
    SubStyle subStyle,
    double canvasW,
    double canvasH,
    StudioStateNotifier studioNotifier,
  ) {
    final double subW;
    final double leftPx;
    final double topYPx;

    if (subStyle.subtitleRegion != null) {
      final effR = subStyle.effectiveSubtitleRegion;
      topYPx = effR[0] * canvasH;
      leftPx = effR[1] * canvasW;
      subW = ((effR[3] - effR[1]) * canvasW).clamp(60.0, canvasW);
    } else {
      subW = ((subStyle.boxWidthPct / 100.0) * canvasW).clamp(60.0, canvasW);
      final centerXPx = (subStyle.posX / 100.0) * canvasW;
      topYPx = (subStyle.posY / 100.0) * canvasH;
      leftPx = (centerXPx - subW / 2).clamp(0.0, canvasW - subW);
    }

    final mainTextColor = _parseColor(subStyle.fontColor, fallback: const Color(0xFFFACC15)); // ui-exempt: user subtitle fallback color
    final subTextColor = _parseColor(subStyle.origColor, fallback: Colors.white); // ui-exempt: user subtitle fallback color
    final boxColor = subStyle.showSubBox
        ? _parseColor(subStyle.boxBgColor).withOpacity(subStyle.boxOpacity.clamp(0.0, 1.0))
        : Colors.transparent;
    final borderDecoration = subStyle.boxBorderWidth > 0
        ? Border.all(color: _parseColor(subStyle.boxBorderColor), width: subStyle.boxBorderWidth)
        : null;
    final boxPadding = EdgeInsets.symmetric(horizontal: subStyle.boxPaddingX, vertical: subStyle.boxPaddingY);
    final boxRadius = BorderRadius.circular(subStyle.boxBorderRadius); // ui-exempt: user subtitle box borderRadius

    final showMain = subStyle.showMainSub && activeSub.textTrans.isNotEmpty;
    final showSec = (!subStyle.separateSecPos) && subStyle.showSubSub && activeSub.textOrig.isNotEmpty;

    return Positioned(
      left: leftPx,
      top: topYPx,
      width: subW,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Subtitle Body - Drag to Move
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() => _isSubSelected = true);
              studioNotifier.selectClip(activeSub.id);
              ref.read(isGizmoActiveProvider.notifier).state = true;
              ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.primarySub;
              ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.primarySub;
            },
            onPanUpdate: (details) {
              if (subStyle.subtitleRegion != null) {
                final dyNorm = details.delta.dy / canvasH;
                final dxNorm = details.delta.dx / canvasW;
                final r = subStyle.subtitleRegion!;
                final h = r[2] - r[0];
                final w = r[3] - r[1];
                final newTop = (r[0] + dyNorm).clamp(0.0, 1.0 - h);
                final newLeft = (r[1] + dxNorm).clamp(0.0, 1.0 - w);
                studioNotifier.updateSubtitleRegion([newTop, newLeft, newTop + h, newLeft + w]);
              } else {
                final dxPct = (details.delta.dx / canvasW) * 100.0;
                final dyPct = (details.delta.dy / canvasH) * 100.0;
                studioNotifier.updateSubStyle(
                  subStyle.copyWith(
                    posX: (subStyle.posX + dxPct).clamp(5.0, 95.0),
                    posY: (subStyle.posY + dyPct).clamp(5.0, 95.0),
                  ),
                );
              }
            },
            child: (subStyle.boxSplit && showMain && showSec)
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Box 1: Sub chính
                      Container(
                        width: subW,
                        padding: boxPadding,
                        decoration: BoxDecoration(
                          color: boxColor,
                          borderRadius: boxRadius,
                          border: borderDecoration,
                        ),
                        child: Text(
                          activeSub.textTrans,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: subStyle.fontFamily,
                            fontSize: subStyle.fontSize.toDouble(), // ui-exempt: WYSIWYG subtitle preview
                            height: 1.25,
                            fontWeight: subStyle.isBold ? FontWeight.bold : FontWeight.normal, // ui-exempt: user subtitle bold toggle
                            fontStyle: subStyle.isItalic ? FontStyle.italic : FontStyle.normal,
                            color: mainTextColor,
                            shadows: subStyle.hasDropShadow
                                ? const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1))] // ui-exempt: video subtitle drop shadow
                                : null,
                          ),
                        ),
                      ),
                      SizedBox(height: subStyle.boxGap),
                      // Box 2: Sub phụ
                      Container(
                        width: subW,
                        padding: boxPadding,
                        decoration: BoxDecoration(
                          color: boxColor,
                          borderRadius: boxRadius,
                          border: borderDecoration,
                        ),
                        child: Text(
                          activeSub.textOrig,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: subStyle.fontFamily,
                            fontSize: (subStyle.fontSize - 4).clamp(10.0, 60.0).toDouble(), // ui-exempt: WYSIWYG subtitle preview
                            height: 1.25,
                            fontWeight: FontWeight.w500,
                            color: subTextColor.withOpacity(0.9),
                            shadows: subStyle.hasDropShadow
                                ? const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1))] // ui-exempt: video subtitle drop shadow
                                : null,
                          ),
                        ),
                      ),
                    ],
                  )
                : Container(
                    padding: boxPadding,
                    decoration: BoxDecoration(
                      color: boxColor,
                      borderRadius: boxRadius,
                      border: borderDecoration,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showMain)
                          Text(
                            activeSub.textTrans,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: subStyle.fontFamily,
                              fontSize: subStyle.fontSize.toDouble(), // ui-exempt: WYSIWYG subtitle preview
                              height: 1.25,
                              fontWeight: subStyle.isBold ? FontWeight.bold : FontWeight.normal, // ui-exempt: user subtitle bold toggle
                              fontStyle: subStyle.isItalic ? FontStyle.italic : FontStyle.normal,
                              color: mainTextColor,
                              shadows: subStyle.hasDropShadow
                                  ? const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1))] // ui-exempt: video subtitle drop shadow
                                  : null,
                            ),
                          ),
                        if (showMain && showSec)
                          SizedBox(height: subStyle.boxGap),
                        if (showSec)
                          Text(
                            activeSub.textOrig,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: subStyle.fontFamily,
                              fontSize: (subStyle.fontSize - 4).clamp(10.0, 60.0).toDouble(), // ui-exempt: WYSIWYG subtitle preview
                              height: 1.25,
                              fontWeight: FontWeight.w500,
                              color: subTextColor.withOpacity(0.9),
                              shadows: subStyle.hasDropShadow
                                  ? const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1))] // ui-exempt: video subtitle drop shadow
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndependentSecSubtitleGizmo(
    BuildContext context,
    SubtitleClip activeSub,
    SubStyle subStyle,
    double canvasW,
    double canvasH,
    StudioStateNotifier studioNotifier,
  ) {
    final double subW;
    final double leftPx;
    final double topYPx;

    if (subStyle.subtitleSecondaryRegion != null) {
      final effSecR = subStyle.effectiveSubtitleSecondaryRegion;
      topYPx = effSecR[0] * canvasH;
      leftPx = effSecR[1] * canvasW;
      subW = ((effSecR[3] - effSecR[1]) * canvasW).clamp(60.0, canvasW);
    } else {
      subW = ((subStyle.secBoxWidthPct / 100.0) * canvasW).clamp(60.0, canvasW);
      final centerXPx = (subStyle.secPosX / 100.0) * canvasW;
      topYPx = (subStyle.secPosY / 100.0) * canvasH;
      leftPx = (centerXPx - subW / 2).clamp(0.0, canvasW - subW);
    }

    final subTextColor = _parseColor(subStyle.origColor, fallback: Colors.white); // ui-exempt: user subtitle fallback color
    final boxColor = subStyle.showSubBox
        ? _parseColor(subStyle.boxBgColor).withOpacity(subStyle.boxOpacity.clamp(0.0, 1.0))
        : Colors.transparent;
    final boxPadding = EdgeInsets.symmetric(horizontal: subStyle.boxPaddingX, vertical: subStyle.boxPaddingY);
    final boxRadius = BorderRadius.circular(subStyle.boxBorderRadius); // ui-exempt: user subtitle box borderRadius
    final borderDecoration = subStyle.boxBorderWidth > 0
        ? Border.all(color: _parseColor(subStyle.boxBorderColor), width: subStyle.boxBorderWidth)
        : null;

    return Positioned(
      left: leftPx,
      top: topYPx,
      width: subW,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ref.read(isGizmoActiveProvider.notifier).state = true;
          ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.secondarySub;
          ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.secondarySub;
        },
        onPanUpdate: (details) {
          if (subStyle.subtitleSecondaryRegion != null) {
            final dyNorm = details.delta.dy / canvasH;
            final dxNorm = details.delta.dx / canvasW;
            final r = subStyle.subtitleSecondaryRegion!;
            final h = r[2] - r[0];
            final w = r[3] - r[1];
            final newTop = (r[0] + dyNorm).clamp(0.0, 1.0 - h);
            final newLeft = (r[1] + dxNorm).clamp(0.0, 1.0 - w);
            studioNotifier.updateSubtitleSecondaryRegion([newTop, newLeft, newTop + h, newLeft + w]);
          } else {
            final dxPct = (details.delta.dx / canvasW) * 100.0;
            final dyPct = (details.delta.dy / canvasH) * 100.0;
            studioNotifier.updateSubStyle(
              subStyle.copyWith(
                secPosX: (subStyle.secPosX + dxPct).clamp(5.0, 95.0),
                secPosY: (subStyle.secPosY + dyPct).clamp(5.0, 95.0),
              ),
            );
          }
        },
        child: Container(
          padding: boxPadding,
          decoration: BoxDecoration(
            color: boxColor,
            borderRadius: boxRadius,
            border: borderDecoration,
          ),
          child: Text(
            activeSub.textOrig,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: subStyle.fontFamily,
              fontSize: (subStyle.fontSize - 4).clamp(10.0, 60.0).toDouble(), // ui-exempt: WYSIWYG subtitle preview
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: subTextColor.withOpacity(0.9),
              shadows: subStyle.hasDropShadow
                  ? const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1))] // ui-exempt: video subtitle drop shadow
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHandle({
    double? left,
    double? top,
    double? right,
    double? bottom,
    required MouseCursor cursor,
    required ValueChanged<Offset> onDrag,
    required Color color,
  }) {
    return Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => onDrag(details.delta),
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5), // ui-exempt: video gizmo drag handle
              boxShadow: const [
                BoxShadow(color: Colors.black45, blurRadius: 4), // ui-exempt: video gizmo drag handle shadow
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: context.colors.info.tint(0.35),
      child: const Center(child: Icon(Icons.image_outlined, color: Colors.white, size: 18)), // ui-exempt: video canvas placeholder icon
    );
  }
}
