import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🏷️ APP SECTION HEADER ──────────────────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: t.subtitle,
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 📝 APP TEXT FIELD (UNIFIED 32PX / 28PX) ────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppTextField extends StatefulWidget {
  final String? label;
  final String? value;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? hint;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final bool readOnly;
  final bool enabled;
  final bool isMonospace;
  final TextInputType? keyboardType;
  final TextStyle? style;
  final TextStyle? labelStyle;
  final double height;
  final int? maxLines;
  final bool autofocus;
  final FocusNode? focusNode;

  const AppTextField({
    super.key,
    this.label,
    this.value,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.readOnly = false,
    this.enabled = true,
    this.isMonospace = false,
    this.keyboardType,
    this.style,
    this.labelStyle,
    this.height = AppSize.form,
    this.maxLines = 1,
    this.autofocus = false,
    this.focusNode,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  TextEditingController? _internalCtrl;
  FocusNode? _internalFocusNode;
  bool _isFocused = false;

  TextEditingController get _effectiveCtrl =>
      widget.controller ?? (_internalCtrl ??= TextEditingController(text: widget.value ?? ''));

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    if (widget.controller == null && widget.value != null) {
      _internalCtrl = TextEditingController(text: widget.value);
    }
    _effectiveFocusNode.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() => _isFocused = _effectiveFocusNode.hasFocus);
    }
  }

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == null && widget.value != null && widget.value != oldWidget.value) {
      if (_effectiveCtrl.text != widget.value) {
        final oldSelection = _effectiveCtrl.selection;
        _effectiveCtrl.text = widget.value!;
        if (oldSelection.start <= widget.value!.length && oldSelection.end <= widget.value!.length) {
          _effectiveCtrl.selection = oldSelection;
        } else {
          _effectiveCtrl.selection = TextSelection.collapsed(offset: widget.value!.length);
        }
      }
    }
  }

  @override
  void dispose() {
    if (widget.focusNode == null) {
      _internalFocusNode?.removeListener(_handleFocusChange);
      _internalFocusNode?.dispose();
    }
    if (widget.controller == null) {
      _internalCtrl?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isSingleLine = (widget.maxLines ?? 1) == 1;
    final baseStyle = widget.isMonospace
        ? t.mono(
            size: 12,
            height: 1.2,
            color: widget.enabled ? c.text : c.textMuted,
          )
        : t.body.copyWith(
            height: 1.2,
            color: widget.enabled ? c.text : c.textMuted,
          );

    final inputWidget = Container(
      height: isSingleLine ? widget.height : null,
      constraints: !isSingleLine ? BoxConstraints(minHeight: widget.height) : null,
      alignment: isSingleLine ? Alignment.center : Alignment.topLeft,
      decoration: BoxDecoration(
        color: widget.enabled ? c.inset : c.inset.withOpacity(0.5),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: _isFocused ? c.accent : c.border,
          width: _isFocused ? 1.5 : 1.0,
        ),
      ),
      child: TextField( // ui-exempt: base AppTextField Material wrapper
        controller: _effectiveCtrl,
        focusNode: _effectiveFocusNode,
        readOnly: widget.readOnly,
        enabled: widget.enabled,
        autofocus: widget.autofocus,
        maxLines: widget.maxLines,
        keyboardType: widget.keyboardType,
        textAlignVertical: isSingleLine ? TextAlignVertical.center : TextAlignVertical.top,
        cursorColor: c.accent,
        cursorHeight: 14,
        style: widget.style ?? baseStyle,
        strutStyle: StrutStyle(
          fontSize: widget.style?.fontSize ?? 12,
          height: 1.2,
          forceStrutHeight: true,
        ),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          hintText: widget.hint,
          hintStyle: (widget.isMonospace
                  ? t.mono(size: 11, height: 1.2, color: c.textMuted)
                  : t.label.copyWith(color: c.textMuted, height: 1.2)),
          contentPadding: EdgeInsets.symmetric(
            horizontal: AppSpace.sm + AppSpace.xxs,
            vertical: isSingleLine ? 0 : AppSpace.sm,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          prefixIcon: widget.prefixIcon != null
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  child: widget.prefixIcon,
                )
              : null,
          prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: widget.height),
          suffixIcon: widget.suffixIcon != null
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  child: widget.suffixIcon,
                )
              : null,
          suffixIconConstraints: BoxConstraints(minWidth: 30, minHeight: widget.height),
        ),
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
      ),
    );

    if (widget.label == null || widget.label!.isEmpty) {
      return inputWidget;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label!,
          style: widget.labelStyle ?? t.label.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: AppSpace.xs),
        inputWidget,
      ],
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔗 APP INPUT GROUP (SEAMLESS TEXTFIELD + ACTION BUTTON) ────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppInputGroup extends StatelessWidget {
  final String? label;
  final Widget field;
  final Widget button;
  final double spacing;
  final TextStyle? labelStyle;

  const AppInputGroup({
    super.key,
    this.label,
    required this.field,
    required this.button,
    this.spacing = AppSpace.sm,
    this.labelStyle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: field),
        SizedBox(width: spacing),
        button,
      ],
    );

    if (label == null || label!.isEmpty) {
      return row;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label!,
          style: labelStyle ?? t.label.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: AppSpace.xs),
        row,
      ],
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔑 APP PASSWORD / API KEY FIELD (PERFECT VERTICAL ALIGNMENT) ────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppPasswordField extends StatefulWidget {
  final String? label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final TextStyle? labelStyle;
  final double height;

  const AppPasswordField({
    super.key,
    this.label,
    required this.value,
    required this.onChanged,
    this.hint = 'Nhập API key...',
    this.labelStyle,
    this.height = AppSize.form,
  });

  @override
  State<AppPasswordField> createState() => _AppPasswordFieldState();
}

class _AppPasswordFieldState extends State<AppPasswordField> {
  late TextEditingController _ctrl;
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;
  bool _obscured = true;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value);
    _focusNode.addListener(() {
      if (mounted) setState(() => _isFocused = _focusNode.hasFocus);
    });
  }

  @override
  void didUpdateWidget(covariant AppPasswordField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _ctrl.text != widget.value) {
      final oldSelection = _ctrl.selection;
      _ctrl.text = widget.value;
      if (oldSelection.start <= widget.value.length && oldSelection.end <= widget.value.length) {
        _ctrl.selection = oldSelection;
      } else {
        _ctrl.selection = TextSelection.collapsed(offset: widget.value.length);
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final inputWidget = Container(
      height: widget.height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.inset,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: _isFocused ? c.accent : c.border,
          width: _isFocused ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: TextField( // ui-exempt: base AppPasswordField Material wrapper
              controller: _ctrl,
              focusNode: _focusNode,
              obscureText: _obscured,
              textAlignVertical: TextAlignVertical.center,
              cursorColor: c.accent,
              cursorHeight: 14,
              style: t.body.copyWith(
                color: c.text,
                letterSpacing: _obscured ? 2.0 : 0.0,
                height: 1.2,
              ),
              strutStyle: const StrutStyle(
                fontSize: 12,
                height: 1.2,
                forceStrutHeight: true,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm + AppSpace.xxs,
                  vertical: 0,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: widget.hint,
                hintStyle: t.label.copyWith(
                  color: c.textMuted,
                  letterSpacing: 0.0,
                  height: 1.2,
                ),
              ),
              onChanged: widget.onChanged,
            ),
          ),
          SizedBox(
            width: 30,
            height: widget.height,
            child: IconButton(
              padding: EdgeInsets.zero,
              splashRadius: 14,
              icon: Icon(
                _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 14,
                color: c.textSecondary,
              ),
              tooltip: _obscured ? 'Hiện API Key' : 'Ẩn API Key',
              onPressed: () => setState(() => _obscured = !_obscured),
            ),
          ),
        ],
      ),
    );

    if (widget.label == null || widget.label!.isEmpty) {
      return inputWidget;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label!,
          style: widget.labelStyle ?? t.label.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: AppSpace.xs),
        inputWidget,
      ],
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔽 APP DROPDOWN (UNIFIED 32PX / 28PX) ──────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppDropdown<T> extends StatelessWidget {
  final String? label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final TextStyle? labelStyle;
  final double height;

  const AppDropdown({
    super.key,
    this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.labelStyle,
    this.height = AppSize.form,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final dropdownWidget = Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm + AppSpace.xxs),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.inset,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: c.border, width: 1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: c.surface,
          style: t.body,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: c.textSecondary),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );

    if (label == null || label!.isEmpty) {
      return dropdownWidget;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label!,
          style: labelStyle ?? t.label.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: AppSpace.xs),
        dropdownWidget,
      ],
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── ☑️ APP CHECKBOX & CHECKBOX ROW (DESKTOP OPTIMIZED) ─────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool?>? onChanged;
  final Color? activeColor;
  final Color? checkColor;
  final double size;

  const AppCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.checkColor,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final effectiveActiveColor = activeColor ?? c.accent;
    final effectiveCheckColor = checkColor ?? c.onAccent;

    return MouseRegion(
      cursor: onChanged != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onChanged != null ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: value ? effectiveActiveColor : c.inset,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(
              color: value ? effectiveActiveColor : c.border,
              width: 1.0,
            ),
          ),
          alignment: Alignment.center,
          child: value
              ? Icon(
                  Icons.check_rounded,
                  size: size - 4,
                  color: effectiveCheckColor,
                )
              : null,
        ),
      ),
    );
  }
}

class AppCheckboxRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool?>? onChanged;
  final Color? activeColor;
  final TextStyle? labelStyle;

  const AppCheckboxRow({
    super.key,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.labelStyle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: MouseRegion(
        cursor: onChanged != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: onChanged != null ? () => onChanged!(!value) : null,
          behavior: HitTestBehavior.opaque,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppCheckbox(
                value: value,
                onChanged: onChanged,
                activeColor: activeColor,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: labelStyle ??
                          t.body.copyWith(
                            color: value ? c.text : c.textSecondary,
                            fontWeight: value ? FontWeight.w600 : FontWeight.w400,
                          ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpace.xxs),
                      Text(
                        subtitle!,
                        style: t.caption.copyWith(color: c.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔍 APP SEARCH FIELD (28PX TOOLBAR) ─────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppSearchField extends StatefulWidget {
  final String? hint;
  final String? initialValue;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final double height;
  final double? width;

  const AppSearchField({
    super.key,
    this.hint = 'Tìm kiếm...',
    this.initialValue,
    required this.onChanged,
    this.onClear,
    this.height = AppSize.control,
    this.width,
  });

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late TextEditingController _ctrl;
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue ?? '');
    _focusNode.addListener(() {
      if (mounted) setState(() => _isFocused = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasText = _ctrl.text.isNotEmpty;

    return Container(
      width: widget.width,
      height: widget.height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.inset,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: _isFocused ? c.accent : c.border,
          width: _isFocused ? 1.5 : 1.0,
        ),
      ),
      child: TextField( // ui-exempt: base AppSearchField Material wrapper
        controller: _ctrl,
        focusNode: _focusNode,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: c.accent,
        cursorHeight: 13,
        style: t.body.copyWith(height: 1.2),
        strutStyle: const StrutStyle(fontSize: 12, height: 1.2, forceStrutHeight: true),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          hintText: widget.hint,
          hintStyle: t.label.copyWith(color: c.textMuted, height: 1.2),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 14,
            color: _isFocused ? c.accentText : c.textMuted,
          ),
          prefixIconConstraints: BoxConstraints(minWidth: 26, minHeight: widget.height),
          suffixIcon: hasText
              ? SizedBox(
                  width: AppSize.compact,
                  height: widget.height,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: 'Xóa',
                    icon: Icon(Icons.close_rounded, size: 14, color: c.textMuted),
                    onPressed: () {
                      _ctrl.clear();
                      widget.onChanged('');
                      widget.onClear?.call();
                      setState(() {});
                    },
                  ),
                )
              : null,
          suffixIconConstraints: BoxConstraints(minWidth: AppSize.compact, minHeight: widget.height),
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 0),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
        onChanged: (val) {
          widget.onChanged(val);
          setState(() {});
        },
      ),
    );
  }
}
