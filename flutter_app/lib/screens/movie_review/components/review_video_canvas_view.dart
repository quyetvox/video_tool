import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../theme/app_theme.dart';
import '../../../../core/providers.dart';
import '../../../../widgets/video_player_widget.dart';
import '../../../../widgets/video_gizmo_toolbar.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

/// Khung hiển thị Video Canvas tương tác Gizmo 4 Lớp ở Cột Giữa
class ReviewVideoCanvasView extends ConsumerStatefulWidget {
  final MovieReviewState state;
  final MovieReviewController controller;
  final int activeSidebarTab;
  final VoidCallback? onBackToStoryboard;

  const ReviewVideoCanvasView({
    super.key,
    required this.state,
    required this.controller,
    this.activeSidebarTab = 0,
    this.onBackToStoryboard,
  });

  @override
  ConsumerState<ReviewVideoCanvasView> createState() => _ReviewVideoCanvasViewState();
}

class _ReviewVideoCanvasViewState extends ConsumerState<ReviewVideoCanvasView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(isGizmoActiveProvider.notifier).state = true;
      _syncGizmoLayerWithTab(widget.activeSidebarTab);
    });
  }

  @override
  void didUpdateWidget(covariant ReviewVideoCanvasView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeSidebarTab != oldWidget.activeSidebarTab) {
      _syncGizmoLayerWithTab(widget.activeSidebarTab);
    }
  }

  void _syncGizmoLayerWithTab(int tabIndex) {
    if (tabIndex == 1) {
      // Tab Kiểu Dáng Sub -> Kích hoạt Layer Sub Chính
      ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.primarySub;
    } else if (tabIndex == 2) {
      // Tab Xóa Sub & Logo -> Kích hoạt Layer Inpaint Sub Cũ
      ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.inpaint;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final state = widget.state;
    final videoPath = state.videoPath;
    final hasVideo = videoPath != null && videoPath.isNotEmpty;

    return Container(
      color: c.inset,
      child: Column(
        children: [
          // ── 1. TOP CANVAS ACTION & 4-LAYER SWITCHER BAR ──
          VideoGizmoToolbar(
            enabled: hasVideo,
            leading: widget.onBackToStoryboard != null
                ? InkWell(
                    onTap: widget.onBackToStoryboard,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                      decoration: BoxDecoration(
                        color: c.surfaceRaised,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_back_rounded, size: 14, color: c.textSecondary),
                          const SizedBox(width: AppSpace.xs),
                          Text(
                            'Xem Kịch Bản',
                            style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
                          ),
                        ],
                      ),
                    ),
                  )
                : null,
          ),

          // ── 2. VIDEO PLAYER BODY WITH 4-LAYER GIZMO OVERLAY HOẶC PLACEHOLDER ──
          Expanded(
            child: hasVideo
                ? VideoPlayerWidget(
                    key: ValueKey(state.streamUrl ?? videoPath),
                    videoPath: state.streamUrl ?? videoPath,
                    audioUrl: state.audioUrl,
                    httpHeaders: state.httpHeaders,
                    isFullscreen: false,
                    forcedAspectRatio: state.aspectRatio == '9:16' ? 9 / 16 : 16 / 9,
                  )
                : Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.movie_filter_outlined, size: 20, color: c.textMuted),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          'Dán link phim hoặc chọn phim từ danh sách bên trái để bắt đầu',
                          style: t.subtitle.copyWith(color: c.textSecondary, fontWeight: FontWeight.w400),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          'Hỗ trợ xem & review trực tiếp từ link Stream mà không cần tải full video về máy',
                          style: t.label.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
