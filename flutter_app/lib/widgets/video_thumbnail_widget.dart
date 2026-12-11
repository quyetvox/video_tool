import 'dart:io';
import 'package:flutter/material.dart';
import '../core/thumbnail_service.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';

class VideoThumbnailWidget extends StatelessWidget {
  final String videoPath;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final Color? badgeColor;
  final String? badgeText;
  final String? durationText;
  final bool showDuration;

  const VideoThumbnailWidget({
    super.key,
    required this.videoPath,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.control)),
    this.badgeColor,
    this.badgeText,
    this.durationText,
    this.showDuration = false,
  });

  @override
  Widget build(BuildContext context) {
    if (videoPath.isEmpty) {
      return _buildContainer(context, null, null);
    }

    final thumbNotifier = ThumbnailService.instance.getThumbnailNotifier(videoPath);
    final durationNotifier = (showDuration && (durationText == null || durationText!.isEmpty))
        ? ThumbnailService.instance.getDurationNotifier(videoPath)
        : null;

    return ValueListenableBuilder<String?>(
      valueListenable: thumbNotifier,
      builder: (context, thumbPath, _) {
        if (durationNotifier != null) {
          return ValueListenableBuilder<double?>(
            valueListenable: durationNotifier,
            builder: (context, durationSec, _) {
              final durStr = ThumbnailService.formatDuration(durationSec);
              return _buildContainer(context, thumbPath, durStr != '--:--' ? durStr : null);
            },
          );
        }
        return _buildContainer(context, thumbPath, durationText);
      },
    );
  }

  Widget _buildContainer(BuildContext context, String? thumbPath, String? displayDuration) {
    final c = context.colors;
    final t = context.text;
    final hasValidThumb = thumbPath != null && File(thumbPath).existsSync();

    return ClipRRect(
      borderRadius: borderRadius,
      child: Container(
        width: width,
        height: height,
        color: c.canvasBg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Thumbnail Image or Fallback Placeholder
            if (hasValidThumb)
              Image.file(
                File(thumbPath),
                fit: BoxFit.cover,
                cacheWidth: 320,
                errorBuilder: (ctx, err, stack) => _buildPlaceholder(c),
              )
            else
              _buildPlaceholder(c),

            // Subtle Gradient Overlay for badge contrast
            if (hasValidThumb)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      c.canvasBg.tint(0.65),
                    ],
                  ),
                ),
              ),

            // Top Badge if provided
            if (badgeText != null && badgeColor != null)
              Positioned(
                top: AppSpace.xs,
                left: AppSpace.xs,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: badgeColor!.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Text(
                    badgeText!,
                    style: t.caption.copyWith(
                      color: Colors.white, // ui-exempt: video thumbnail overlay text
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

            // Bottom Duration Badge if provided or auto-probed
            if (displayDuration != null && displayDuration.isNotEmpty)
              Positioned(
                bottom: AppSpace.xs,
                right: AppSpace.xs,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1),
                  decoration: BoxDecoration(
                    color: c.canvasBg.tint(0.8),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.borderStrong, width: 1),
                  ),
                  child: Text(
                    displayDuration,
                    style: t.mono(
                      size: 10,
                      weight: FontWeight.w600,
                      color: Colors.white, // ui-exempt: video thumbnail overlay text
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(AppThemeColors c) {
    return Center(
      child: Icon(
        Icons.movie_outlined,
        size: (height != null && height! < 32) ? 14 : 20,
        color: c.textMuted.tint(0.6),
      ),
    );
  }
}
