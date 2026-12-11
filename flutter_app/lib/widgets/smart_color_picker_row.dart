import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/color_parser_utils.dart';
import 'app_kit.dart';
import 'interactive_color_picker_dialog.dart';

class SmartColorPickerRow extends StatefulWidget {
  final String label;
  final String currentColor;
  final List<ColorPreset> presets;
  final ValueChanged<String> onChanged;
  final bool preferAssFormat;

  const SmartColorPickerRow({
    super.key,
    required this.label,
    required this.currentColor,
    required this.presets,
    required this.onChanged,
    this.preferAssFormat = true,
  });

  @override
  State<SmartColorPickerRow> createState() => _SmartColorPickerRowState();
}

class _SmartColorPickerRowState extends State<SmartColorPickerRow> {
  late TextEditingController _textCtrl;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.currentColor);
  }

  @override
  void didUpdateWidget(covariant SmartColorPickerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentColor != widget.currentColor && _textCtrl.text != widget.currentColor) {
      _textCtrl.text = widget.currentColor;
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _openInteractiveColorPicker() async {
    final result = await InteractiveColorPickerDialog.show(
      context,
      initialColor: widget.currentColor,
      title: 'Bảng Chọn Màu: ${widget.label.replaceAll(":", "")}',
      preferAssFormat: widget.preferAssFormat,
    );
    if (result != null && result.isNotEmpty) {
      _textCtrl.text = result;
      widget.onChanged(result);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final parsedColor = ColorParserUtils.parse(widget.currentColor);
    final isNone = widget.currentColor.trim().toLowerCase() == 'none' ||
        widget.currentColor.trim().toLowerCase() == 'transparent' ||
        widget.currentColor.trim().isEmpty;

    // Check if current color matches any preset
    final matchedPreset = widget.presets.cast<ColorPreset?>().firstWhere(
          (p) => p != null && p.code.toLowerCase() == widget.currentColor.trim().toLowerCase(),
          orElse: () => null,
        );

    final dropdownValue = matchedPreset != null ? matchedPreset.code : 'custom';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: t.label.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              // 1. Preset Dropdown
              Expanded(
                flex: 5,
                child: Container(
                  height: AppSize.control,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.inset,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: dropdownValue,
                      isExpanded: true,
                      dropdownColor: c.surfaceRaised,
                      style: t.body.copyWith(color: c.text),
                      icon: Icon(Icons.arrow_drop_down, size: 16, color: c.textSecondary),
                      items: [
                        ...widget.presets.map(
                          (p) => DropdownMenuItem(
                            value: p.code,
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: p.previewColor, // ui-exempt: color swatch
                                    shape: BoxShape.circle,
                                    border: Border.all(color: c.border, width: 1),
                                  ),
                                ),
                                const SizedBox(width: AppSpace.sm),
                                Expanded(child: Text(p.label, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'custom',
                          child: Row(
                            children: [
                              Icon(Icons.palette_outlined, size: 14, color: c.accentText),
                              const SizedBox(width: AppSpace.xs),
                              Text(
                                '🎨 Bảng Màu 2D...',
                                style: t.bodyStrong.copyWith(color: c.accentText),
                              ),
                            ],
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val == 'custom') {
                          _openInteractiveColorPicker();
                        } else if (val != null) {
                          _textCtrl.text = val;
                          widget.onChanged(val);
                        }
                      },
                    ),
                  ),
                ),
              ),

              const SizedBox(width: AppSpace.xs),

              // 2. Code Text Field
              Expanded(
                flex: 4,
                child: AppTextField(
                  controller: _textCtrl,
                  height: AppSize.control,
                  isMonospace: true,
                  hint: 'Mã màu...',
                  onChanged: (val) {
                    widget.onChanged(val);
                    setState(() {});
                  },
                ),
              ),

              const SizedBox(width: AppSpace.xs),

              // 3. Interactive Color Preview Square
              Tooltip(
                message: 'Nhấp để mở Bảng màu 2D kéo thả...',
                child: InkWell(
                  onTap: _openInteractiveColorPicker,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Container(
                    width: AppSize.control,
                    height: AppSize.control,
                    decoration: BoxDecoration(
                      color: isNone ? c.inset : parsedColor, // ui-exempt: color swatch
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.border, width: 1),
                    ),
                    child: isNone
                        ? Icon(Icons.block, size: 14, color: c.textMuted)
                        : Icon(
                            Icons.colorize,
                            size: 14,
                            color: ThemeData.estimateBrightnessForColor(parsedColor) == Brightness.light
                                ? const Color(0xFF14161A) // ui-exempt: contrast icon over user color
                                : const Color(0xFFECEDEF), // ui-exempt: contrast icon over user color
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
