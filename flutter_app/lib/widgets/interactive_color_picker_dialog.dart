import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/color_parser_utils.dart';
import 'app_kit.dart';

class InteractiveColorPickerDialog extends StatefulWidget {
  final String initialColor;
  final String title;
  final bool preferAssFormat;

  const InteractiveColorPickerDialog({
    super.key,
    required this.initialColor,
    this.title = 'Bảng Chọn Màu Tương Tác',
    this.preferAssFormat = true,
  });

  static Future<String?> show(
    BuildContext context, {
    required String initialColor,
    String title = 'Bảng Chọn Màu Tương Tác',
    bool preferAssFormat = true,
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => InteractiveColorPickerDialog(
        initialColor: initialColor,
        title: title,
        preferAssFormat: preferAssFormat,
      ),
    );
  }

  @override
  State<InteractiveColorPickerDialog> createState() => _InteractiveColorPickerDialogState();
}

class _InteractiveColorPickerDialogState extends State<InteractiveColorPickerDialog> {
  late HSVColor _hsv;
  late double _alpha;
  late bool _useAssFormat;

  // Presets
  final List<Color> _swatches = const [
    Colors.white, // ui-exempt: color swatch
    Color(0xFFFFFF00), // ui-exempt: color swatch
    Color(0xFF00FFFF), // ui-exempt: color swatch
    Color(0xFFFF0000), // ui-exempt: color swatch
    Color(0xFF10B981), // ui-exempt: color swatch
    Color(0xFF3B82F6), // ui-exempt: color swatch
    Color(0xFF8B5CF6), // ui-exempt: color swatch
    Color(0xFFF97316), // ui-exempt: color swatch
    Color(0xFFEC4899), // ui-exempt: color swatch
    Color(0xFF94A3B8), // ui-exempt: color swatch
    Color(0xFF1E293B), // ui-exempt: color swatch
    Colors.black, // ui-exempt: color swatch
  ];

  @override
  void initState() {
    super.initState();
    final parsed = ColorParserUtils.parse(widget.initialColor);
    _hsv = HSVColor.fromColor(parsed);
    _alpha = parsed.opacity;
    _useAssFormat = widget.initialColor.startsWith('&H') ||
        widget.initialColor.startsWith('&h') ||
        widget.preferAssFormat;
  }

  Color get _currentColor => _hsv.toColor().withOpacity(_alpha);

  String get _formattedColorCode {
    if (_useAssFormat) {
      return ColorParserUtils.toAssString(_currentColor, includeAlpha: _alpha < 1.0);
    } else {
      return ColorParserUtils.toHexString(_currentColor, includeAlpha: _alpha < 1.0);
    }
  }

  void _updateSaturationValue(Offset localPos, double width, double height) {
    final saturation = (localPos.dx / width).clamp(0.0, 1.0);
    final value = (1.0 - (localPos.dy / height)).clamp(0.0, 1.0);
    setState(() => _hsv = _hsv.withSaturation(saturation).withValue(value));
  }

  void _updateHue(Offset localPos, double width) {
    final hue = ((localPos.dx / width) * 360.0).clamp(0.0, 360.0);
    setState(() => _hsv = _hsv.withHue(hue));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final initialParsed = ColorParserUtils.parse(widget.initialColor);

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      insetPadding: const EdgeInsets.all(AppSpace.lg),
      child: Container(
        width: 380,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.palette_outlined, size: 18, color: c.accentText),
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
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: GestureDetector(
                onPanDown: (d) => _updateSaturationValue(d.localPosition, 348, 160),
                onPanUpdate: (d) => _updateSaturationValue(d.localPosition, 348, 160),
                child: SizedBox(
                  width: 348,
                  height: 160,
                  child: CustomPaint(
                    painter: _SaturationValuePainter(hue: _hsv.hue),
                    child: Stack(
                      children: [
                        Positioned(
                          left: (_hsv.saturation * 348).clamp(0.0, 348.0) - 7,
                          top: ((1.0 - _hsv.value) * 160).clamp(0.0, 160.0) - 7,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _currentColor.withOpacity(1.0),
                              border: Border.all(color: Colors.white, width: 2), // ui-exempt: color picker reticle
                              boxShadow: const [
                                BoxShadow(color: Colors.black45, blurRadius: 4, spreadRadius: 1), // ui-exempt: color picker reticle
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              'Dải Sắc Độ (Hue):',
              style: t.label.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: AppSpace.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: GestureDetector(
                onPanDown: (d) => _updateHue(d.localPosition, 348),
                onPanUpdate: (d) => _updateHue(d.localPosition, 348),
                child: SizedBox(
                  width: 348,
                  height: 16,
                  child: CustomPaint(
                    painter: _HueTrackPainter(),
                    child: Stack(
                      children: [
                        Positioned(
                          left: ((_hsv.hue / 360.0) * 348).clamp(0.0, 348.0) - 5,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            width: 10,
                            decoration: BoxDecoration(
                              color: Colors.white, // ui-exempt: color picker reticle
                              borderRadius: BorderRadius.circular(AppRadius.chip),
                              border: Border.all(color: Colors.black54, width: 1.5), // ui-exempt: color picker reticle
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Độ Đậm / Trong Suốt (Opacity):',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
                Text(
                  '${(_alpha * 100).toInt()}%',
                  style: t.mono(size: 11, weight: FontWeight.w600, color: c.accentText),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                activeTrackColor: c.accent,
                inactiveTrackColor: c.surfaceRaised,
                thumbColor: c.accent,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: SliderComponentShape.noOverlay,
              ),
              child: Slider(
                value: _alpha,
                min: 0.0,
                max: 1.0,
                onChanged: (val) => setState(() => _alpha = val),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              'Màu Mẫu Nhanh:',
              style: t.label.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: AppSpace.xs),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: _swatches.map((swatch) {
                final isCurrent = (swatch.value == _currentColor.value);
                return InkWell(
                  onTap: () {
                    setState(() {
                      _hsv = HSVColor.fromColor(swatch);
                      _alpha = swatch.opacity;
                    });
                  },
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: swatch, // ui-exempt: color swatch
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: isCurrent ? c.accent : c.border,
                        width: isCurrent ? 2 : 1,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpace.md),
            const AppDivider(),
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Gốc ➔ Mới:', style: t.caption.copyWith(color: c.textMuted)),
                    const SizedBox(height: AppSpace.xxs),
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: initialParsed, // ui-exempt: color swatch
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(AppRadius.chip),
                            ),
                            border: Border.all(color: c.border, width: 1),
                          ),
                        ),
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: _currentColor, // ui-exempt: color swatch
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(AppRadius.chip),
                            ),
                            border: Border.all(color: c.border, width: 1),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Mã Màu Xuất Ra:', style: t.caption.copyWith(color: c.textMuted)),
                          InkWell(
                            onTap: () => setState(() => _useAssFormat = !_useAssFormat),
                            child: Text(
                              _useAssFormat ? 'Đổi sang #HEX' : 'Đổi sang ASS &H',
                              style: t.caption.copyWith(
                                color: c.accentText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.xxs),
                      Container(
                        height: AppSize.control,
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: c.inset,
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                          border: Border.all(color: c.border, width: 1),
                        ),
                        child: Text(
                          _formattedColorCode,
                          style: t.mono(
                            size: 11,
                            weight: FontWeight.w600,
                            color: c.accentText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AppButton.ghost(
                  label: 'Hủy',
                  height: AppSize.form,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.primary(
                  icon: Icons.check_rounded,
                  label: 'Chọn Màu Này',
                  height: AppSize.form,
                  onPressed: () {
                    Navigator.of(context).pop(_formattedColorCode);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SaturationValuePainter extends CustomPainter {
  final double hue;
  _SaturationValuePainter({required this.hue});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final gradient = LinearGradient(
      colors: [Colors.white, HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor()], // ui-exempt: HSV color space
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    );
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
    const vGradient = LinearGradient(
      colors: [Colors.transparent, Colors.black], // ui-exempt: HSV color space
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );
    canvas.drawRect(rect, Paint()..shader = vGradient.createShader(rect));
  }

  @override
  bool shouldRepaint(covariant _SaturationValuePainter oldDelegate) => oldDelegate.hue != hue;
}

class _HueTrackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    const gradient = LinearGradient(
      colors: [
        Color(0xFFFF0000), // ui-exempt: HSV color space
        Color(0xFFFFFF00), // ui-exempt: HSV color space
        Color(0xFF00FF00), // ui-exempt: HSV color space
        Color(0xFF00FFFF), // ui-exempt: HSV color space
        Color(0xFF0000FF), // ui-exempt: HSV color space
        Color(0xFFFF00FF), // ui-exempt: HSV color space
        Color(0xFFFF0000), // ui-exempt: HSV color space
      ],
    );
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
  }

  @override
  bool shouldRepaint(covariant _HueTrackPainter oldDelegate) => false;
}
