import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class RegionPickerDialog extends StatefulWidget {
  final String title;
  final List<double> initialRegion;

  const RegionPickerDialog({
    super.key,
    required this.title,
    required this.initialRegion,
  });

  static Future<List<double>?> show(
    BuildContext context, {
    required String title,
    List<double>? initialRegion,
  }) {
    return showDialog<List<double>>(
      context: context,
      builder: (context) => RegionPickerDialog(
        title: title,
        initialRegion: (initialRegion != null && initialRegion.length == 4)
            ? initialRegion
            : [0.75, 0.05, 0.95, 0.95],
      ),
    );
  }

  @override
  State<RegionPickerDialog> createState() => _RegionPickerDialogState();
}

class _RegionPickerDialogState extends State<RegionPickerDialog> {
  late double _top;
  late double _left;
  late double _bottom;
  late double _right;

  @override
  void initState() {
    super.initState();
    _top = widget.initialRegion[0].clamp(0.0, 1.0);
    _left = widget.initialRegion[1].clamp(0.0, 1.0);
    _bottom = widget.initialRegion[2].clamp(0.0, 1.0);
    _right = widget.initialRegion[3].clamp(0.0, 1.0);

    if (_bottom <= _top) _bottom = (_top + 0.1).clamp(0.0, 1.0);
    if (_right <= _left) _right = (_left + 0.1).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(Icons.crop_outlined, color: c.accentText, size: 18),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    widget.title,
                    style: t.title.copyWith(color: c.text),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                AppIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),

            // Visual Frame Box (9:16 representation)
            Center(
              child: Container(
                width: 180,
                height: 320,
                decoration: BoxDecoration(
                  color: c.canvasBg,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.borderStrong, width: 1),
                ),
                child: Stack(
                  children: [
                    // Grid guides
                    Positioned.fill(
                      child: Column(
                        children: List.generate(
                          3,
                          (i) => Expanded(
                            child: Container(
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: Colors.white10, width: 1), // ui-exempt: video frame grid
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Selected Region Box
                    Positioned(
                      top: _top * 320,
                      left: _left * 180,
                      width: ((_right - _left) * 180).clamp(10.0, 180.0),
                      height: ((_bottom - _top) * 320).clamp(10.0, 320.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.accent.tint(.25),
                          border: Border.all(color: c.accent, width: 1.5),
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                        child: Center(
                          child: Text(
                            'Vùng chọn',
                            style: t.caption.copyWith(
                              color: const Color(0xFFECEDEF), // ui-exempt: label over dark video canvas
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.lg),

            // Sliders for Top, Left, Bottom, Right
            _buildSlider(context, 'Top (Lề Trên):', _top, (val) {
              setState(() {
                _top = val;
                if (_bottom <= _top) _bottom = (_top + 0.05).clamp(0.0, 1.0);
              });
            }),
            _buildSlider(context, 'Bottom (Lề Dưới):', _bottom, (val) {
              setState(() {
                _bottom = val;
                if (_top >= _bottom) _top = (_bottom - 0.05).clamp(0.0, 1.0);
              });
            }),
            _buildSlider(context, 'Left (Lề Trái):', _left, (val) {
              setState(() {
                _left = val;
                if (_right <= _left) _right = (_left + 0.05).clamp(0.0, 1.0);
              });
            }),
            _buildSlider(context, 'Right (Lề Phải):', _right, (val) {
              setState(() {
                _right = val;
                if (_left >= _right) _left = (_right - 0.05).clamp(0.0, 1.0);
              });
            }),

            const SizedBox(height: AppSpace.lg),

            // Actions
            Row(
              children: [
                Text(
                  'Giá trị: [${_top.toStringAsFixed(2)}, ${_left.toStringAsFixed(2)}, ${_bottom.toStringAsFixed(2)}, ${_right.toStringAsFixed(2)}]',
                  style: t.mono(size: 11, color: c.textMuted),
                ),
                const Spacer(),
                AppButton.ghost(
                  label: 'Hủy',
                  height: AppSize.form,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.primary(
                  label: 'Áp dụng',
                  height: AppSize.form,
                  onPressed: () {
                    final res = [
                      double.parse(_top.toStringAsFixed(2)),
                      double.parse(_left.toStringAsFixed(2)),
                      double.parse(_bottom.toStringAsFixed(2)),
                      double.parse(_right.toStringAsFixed(2)),
                    ];
                    Navigator.of(context).pop(res);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlider(
    BuildContext context,
    String label,
    double value,
    ValueChanged<double> onChanged,
  ) {
    final c = context.colors;
    final t = context.text;
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: t.body.copyWith(color: c.textSecondary)),
        ),
        Expanded(
          child: Slider(
            value: value,
            min: 0.0,
            max: 1.0,
            divisions: 100,
            label: value.toStringAsFixed(2),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            value.toStringAsFixed(2),
            style: t.mono(color: c.text),
          ),
        ),
      ],
    );
  }
}
