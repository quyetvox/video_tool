import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import 'app_kit.dart';

class InteractiveTimelineWidget extends StatefulWidget {
  final double duration;
  final double currentTime;
  final double startTime;
  final double endTime;
  final Function(double start, double end) onRangeChange;
  final Function(double timeSec) onSeek;
  final VoidCallback onCutTrim;
  final bool isAccurateCut;
  final Function(bool accurate) onToggleAccurateCut;
  final bool isProcessing;

  const InteractiveTimelineWidget({
    super.key,
    required this.duration,
    required this.currentTime,
    required this.startTime,
    required this.endTime,
    required this.onRangeChange,
    required this.onSeek,
    required this.onCutTrim,
    required this.isAccurateCut,
    required this.onToggleAccurateCut,
    this.isProcessing = false,
  });

  @override
  State<InteractiveTimelineWidget> createState() => _InteractiveTimelineWidgetState();
}

class _InteractiveTimelineWidgetState extends State<InteractiveTimelineWidget> {
  double _zoomLevel = 1.0;
  String? _draggingHandle; // 'start' | 'end' | 'playhead'
  late TextEditingController _startCtrl;
  late TextEditingController _endCtrl;

  @override
  void initState() {
    super.initState();
    _startCtrl = TextEditingController(text: TimeFormatUtils.formatSubtitleTime(widget.startTime));
    _endCtrl = TextEditingController(text: TimeFormatUtils.formatSubtitleTime(widget.endTime));
  }

  @override
  void didUpdateWidget(covariant InteractiveTimelineWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startTime != widget.startTime && !_startCtrl.text.startsWith(TimeFormatUtils.formatSubtitleTime(widget.startTime))) {
      _startCtrl.text = TimeFormatUtils.formatSubtitleTime(widget.startTime);
    }
    if (oldWidget.endTime != widget.endTime && !_endCtrl.text.startsWith(TimeFormatUtils.formatSubtitleTime(widget.endTime))) {
      _endCtrl.text = TimeFormatUtils.formatSubtitleTime(widget.endTime);
    }
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  void _handleStartSubmit(String val) {
    final sec = TimeFormatUtils.parseTimecodeToSeconds(val);
    if (sec < widget.endTime) {
      widget.onRangeChange(sec, widget.endTime);
    }
  }

  void _handleEndSubmit(String val) {
    final sec = TimeFormatUtils.parseTimecodeToSeconds(val);
    if (sec > widget.startTime) {
      widget.onRangeChange(widget.startTime, sec);
    }
  }

  void _select10sAtPlayhead() {
    final start = widget.currentTime;
    final end = (widget.currentTime + 10.0).clamp(0.0, widget.duration > 0 ? widget.duration : 100.0);
    widget.onRangeChange(start, end);
  }

  void _selectFirst10s() {
    final end = 10.0.clamp(0.0, widget.duration > 0 ? widget.duration : 100.0);
    widget.onRangeChange(0.0, end);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = widget.duration > 0 ? widget.duration : 100.0;
    final startRatio = (widget.startTime / effectiveDuration).clamp(0.0, 1.0);
    final c = context.colors;
    final t = context.text;
    final endRatio = (widget.endTime / effectiveDuration).clamp(0.0, 1.0);
    final playheadRatio = (widget.currentTime / effectiveDuration).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          top: BorderSide(color: c.border),
          bottom: BorderSide(color: c.border),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── TOOLBAR: Trimmer Tag, Speed switch, Millisecond inputs, Shortcuts, Action button ──
          Row(
            children: [
              // 1. Trimmer Tag Label
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                decoration: BoxDecoration(
                  color: c.accent.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.accent.tint(0.28)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.content_cut_outlined, size: 14, color: c.accentText),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      'Trimmer',
                      style: t.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.accentText,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: AppSpace.sm),

              // 2. Speed Toggle: Siêu Tốc vs Chuẩn Frame
              Container(
                decoration: BoxDecoration(
                  color: c.inset,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => widget.onToggleAccurateCut(false),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                        decoration: BoxDecoration(
                          color: !widget.isAccurateCut ? c.success.tint() : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                        ),
                        child: Text(
                          '⚡ Siêu Tốc (~0.3s)',
                          style: t.label.copyWith(
                            fontWeight: FontWeight.w600,
                            color: !widget.isAccurateCut ? c.success : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => widget.onToggleAccurateCut(true),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                        decoration: BoxDecoration(
                          color: widget.isAccurateCut ? c.accent.tint() : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                        ),
                        child: Text(
                          '🎯 Chuẩn Frame (~1s)',
                          style: t.label.copyWith(
                            fontWeight: FontWeight.w600,
                            color: widget.isAccurateCut ? c.accentText : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: AppSpace.sm),

              // 3. Millisecond Precision Inputs
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: c.inset,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Từ: ', style: t.label.copyWith(color: c.textMuted)),
                    SizedBox(
                      width: 80,
                      height: AppSize.compact,
                      child: TextField( // ui-exempt: custom inline timecode input inside hairline bar
                        controller: _startCtrl,
                        style: t.mono(size: 11, color: c.text),
                        strutStyle: const StrutStyle(fontSize: 11, forceStrutHeight: true),
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: AppSpace.xs),
                          border: InputBorder.none,
                        ),
                        onSubmitted: _handleStartSubmit,
                      ),
                    ),
                    Text('— ', style: t.label.copyWith(color: c.textMuted)),
                    Text('Đến: ', style: t.label.copyWith(color: c.textMuted)),
                    SizedBox(
                      width: 80,
                      height: AppSize.compact,
                      child: TextField( // ui-exempt: custom inline timecode input inside hairline bar
                        controller: _endCtrl,
                        style: t.mono(size: 11, color: c.text),
                        strutStyle: const StrutStyle(fontSize: 11, forceStrutHeight: true),
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: AppSpace.xs),
                          border: InputBorder.none,
                        ),
                        onSubmitted: _handleEndSubmit,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: AppSpace.sm),

              // 4. Quick 10s Shortcuts
              InkWell(
                onTap: _select10sAtPlayhead,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.border),
                  ),
                  child: Text('⏱️ 10s tại Playhead', style: t.caption.copyWith(color: c.textSecondary)),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              InkWell(
                onTap: _selectFirst10s,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.border),
                  ),
                  child: Text('⚡ 10s Đầu', style: t.caption.copyWith(color: c.accentText)),
                ),
              ),

              const Spacer(),

              // 5. Direct Action Cut Button (Màu vàng chủ đạo)
              AppButton.primary(
                icon: Icons.content_cut_outlined,
                label: '✂️ Cắt Video',
                isLoading: widget.isProcessing,
                height: AppSize.control,
                onPressed: widget.isProcessing ? null : widget.onCutTrim,
              ),

              const SizedBox(width: AppSpace.sm),

              // 6. Zoom Slider
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.zoom_out_outlined, size: 14, color: c.textMuted),
                  SizedBox(
                    width: 70,
                    child: SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                        activeTrackColor: c.accent,
                        inactiveTrackColor: c.border,
                        thumbColor: c.accent,
                      ),
                      child: Slider(
                        value: _zoomLevel,
                        min: 1.0,
                        max: 3.0,
                        onChanged: (v) => setState(() => _zoomLevel = v),
                      ),
                    ),
                  ),
                  Icon(Icons.zoom_in_outlined, size: 14, color: c.textMuted),
                ],
              ),
            ],
          ),

          const SizedBox(height: AppSpace.xs),

          // ── VISUAL FILMSTRIP TIMELINE CANVAS ──
          LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth;

              void seekToX(double localX) {
                final ratio = (localX / totalWidth).clamp(0.0, 1.0);
                final timeSec = ratio * effectiveDuration;
                widget.onSeek(timeSec);
              }

              void updateRangeFromX(double localX) {
                final ratio = (localX / totalWidth).clamp(0.0, 1.0);
                final targetSec = ratio * effectiveDuration;

                if (_draggingHandle == 'start') {
                  final newStart = targetSec.clamp(0.0, widget.endTime - 0.05);
                  widget.onRangeChange(newStart, widget.endTime);
                } else if (_draggingHandle == 'end') {
                  final newEnd = targetSec.clamp(widget.startTime + 0.05, effectiveDuration);
                  widget.onRangeChange(widget.startTime, newEnd);
                } else if (_draggingHandle == 'playhead') {
                  widget.onSeek(targetSec);
                }
              }

              final boxLeft = startRatio * totalWidth;
              final boxWidth = ((endRatio - startRatio) * totalWidth).clamp(10.0, totalWidth);
              final playheadX = playheadRatio * totalWidth;

              return GestureDetector(
                onTapDown: (details) => seekToX(details.localPosition.dx),
                onPanStart: (details) {
                  final x = details.localPosition.dx;
                  if ((x - boxLeft).abs() < 12) {
                    _draggingHandle = 'start';
                  } else if ((x - (boxLeft + boxWidth)).abs() < 12) {
                    _draggingHandle = 'end';
                  } else if ((x - playheadX).abs() < 10) {
                    _draggingHandle = 'playhead';
                  } else {
                    _draggingHandle = 'playhead';
                    seekToX(x);
                  }
                },
                onPanUpdate: (details) => updateRangeFromX(details.localPosition.dx),
                onPanEnd: (_) => _draggingHandle = null,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: c.inset,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.border),
                  ),
                  child: Stack(
                    children: [
                      // Filmstrip background pattern
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TimelineRulerPainter(
                            duration: effectiveDuration,
                            stepSec: effectiveDuration > 300 ? 60 : (effectiveDuration > 60 ? 15 : 5),
                            borderColor: c.border,
                            textStyle: t.mono(size: 10, color: c.textMuted),
                          ),
                        ),
                      ),

                      // Selection Range Box (Vàng Hổ Phách sang trọng)
                      Positioned(
                        left: boxLeft,
                        width: boxWidth,
                        top: 2,
                        bottom: 2,
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.accent.tint(0.2),
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                            border: Border.all(
                              color: c.accent,
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              '✂️ ĐOẠN ĐƯỢC CHỌN',
                              style: t.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: c.accentText,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Left Handle
                      Positioned(
                        left: boxLeft - 4,
                        top: 0,
                        bottom: 0,
                        width: 8,
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                          ),
                          child: Center(
                            child: Icon(Icons.drag_handle, size: 8, color: c.onAccent),
                          ),
                        ),
                      ),

                      // Right Handle
                      Positioned(
                        left: boxLeft + boxWidth - 4,
                        top: 0,
                        bottom: 0,
                        width: 8,
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                          ),
                          child: Center(
                            child: Icon(Icons.drag_handle, size: 8, color: c.onAccent),
                          ),
                        ),
                      ),

                      // Playhead Line
                      Positioned(
                        left: playheadX - 1,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 2,
                          color: c.text,
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Container(
                              width: 8,
                              height: 6,
                              decoration: BoxDecoration(
                                color: c.text,
                                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.chip)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TimelineRulerPainter extends CustomPainter {
  final double duration;
  final double stepSec;
  final Color borderColor;
  final TextStyle textStyle;

  _TimelineRulerPainter({
    required this.duration,
    required this.stepSec,
    required this.borderColor,
    required this.textStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final tickPaint = Paint()
      ..color = borderColor
      ..strokeWidth = 1;

    final totalTicks = (duration / stepSec).ceil();
    for (int i = 0; i <= totalTicks; i++) {
      final s = i * stepSec;
      if (s > duration) break;
      final x = (s / duration) * size.width;

      // Draw tick line
      canvas.drawLine(Offset(x, 0), Offset(x, 8), tickPaint);

      // Draw label
      final textSpan = TextSpan(text: TimeFormatUtils.formatDuration(s), style: textStyle);
      final tp = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
      tp.layout();
      tp.paint(canvas, Offset(x + 2, 2));
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineRulerPainter oldDelegate) {
    return oldDelegate.duration != duration || oldDelegate.stepSec != stepSec;
  }
}
