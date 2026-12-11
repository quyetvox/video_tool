import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/platform_capabilities.dart';
import '../core/providers.dart';
import '../models/subtitle_segment.dart';
import '../models/app_config.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import '../utils/color_parser_utils.dart';
import 'app_kit.dart';
import 'compact_switch.dart';
import 'smart_color_picker_row.dart';
import 'layer_region_edit_row.dart';

class SubtitleInspectorWidget extends ConsumerStatefulWidget {
  final List<SubtitleSegment> subtitles;
  final double currentTime;
  final int? selectedSubIndex;
  final Function(int index)? onSelectSubIndex;
  final Function(List<SubtitleSegment> subtitles) onSubtitleChange;
  final Function(double timeSec)? onSeekToSubtitle;
  final VoidCallback onTranslateAll;
  final VoidCallback onAutoSync;
  final VoidCallback onSaveSubtitles;
  final bool isSubModified;
  final bool isProcessing;
  final Widget? customScriptTab;
  final String? customScriptTabTitle;
  final bool showLongVideoTab;

  const SubtitleInspectorWidget({
    super.key,
    required this.subtitles,
    required this.currentTime,
    this.selectedSubIndex,
    this.onSelectSubIndex,
    required this.onSubtitleChange,
    this.onSeekToSubtitle,
    required this.onTranslateAll,
    required this.onAutoSync,
    required this.onSaveSubtitles,
    this.isSubModified = false,
    this.isProcessing = false,
    this.customScriptTab,
    this.customScriptTabTitle,
    this.showLongVideoTab = true,
  });

  @override
  ConsumerState<SubtitleInspectorWidget> createState() => _SubtitleInspectorWidgetState();
}

class _SubtitleInspectorWidgetState extends ConsumerState<SubtitleInspectorWidget> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int? _editingIndex;
  String _sourceLang = 'auto';
  String _targetLang = 'vi';

  int get _tabCount => (widget.customScriptTab != null ? 1 : 0) + 5 + (widget.showLongVideoTab ? 1 : 0);

  // Controllers for editing active timecodes
  final TextEditingController _startTimeCtrl = TextEditingController();
  final TextEditingController _endTimeCtrl = TextEditingController();

  // Search & Replace state for Subtitles tab
  bool _showSearchReplace = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _replaceCtrl = TextEditingController();
  bool _caseSensitive = false;
  String _replaceScope = 'primary'; // 'primary' | 'secondary' | 'all'
  int _activeMatchSeq = 0;

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  @override
  void didUpdateWidget(covariant SubtitleInspectorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCount = (oldWidget.customScriptTab != null ? 1 : 0) + 5 + (oldWidget.showLongVideoTab ? 1 : 0);
    final newCount = _tabCount;
    if (oldCount != newCount) {
      _tabController.removeListener(_onTabChanged);
      _tabController.dispose();
      _tabController = TabController(length: newCount, vsync: this);
      _tabController.addListener(_onTabChanged);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _startTimeCtrl.dispose();
    _endTimeCtrl.dispose();
    _searchCtrl.dispose();
    _replaceCtrl.dispose();
    super.dispose();
  }

  void _updateItemText(int idx, {String? textVi, String? textSecondary, String? textOrig}) {
    final list = [...widget.subtitles];
    if (idx >= 0 && idx < list.length) {
      list[idx] = list[idx].copyWith(
        textVi: textVi,
        textSecondary: textSecondary,
        text: textOrig,
      );
      widget.onSubtitleChange(list);
    }
  }

  void _updateItemTime(int idx, {double? start, double? end}) {
    final list = [...widget.subtitles];
    if (idx >= 0 && idx < list.length) {
      final current = list[idx];
      final newStart = start ?? current.start;
      final newEnd = end ?? current.end;
      if (newEnd >= newStart) {
        list[idx] = current.copyWith(start: newStart, end: newEnd);
        widget.onSubtitleChange(list);
      }
    }
  }

  void _toggleSpeaker(int idx) {
    final list = [...widget.subtitles];
    if (idx >= 0 && idx < list.length) {
      final current = list[idx];
      final raw = current.speaker.toLowerCase();
      final String nextSpeaker;
      final String nextGender;
      if (raw == 'nam' || raw == 'male' || current.gender == 'male') {
        nextSpeaker = 'Nữ';
        nextGender = 'female';
      } else if (raw == 'nữ' || raw == 'nu' || raw == 'female' || current.gender == 'female') {
        nextSpeaker = 'Nam';
        nextGender = 'male';
      } else {
        nextSpeaker = 'Nữ';
        nextGender = 'female';
      }
      list[idx] = current.copyWith(
        speaker: nextSpeaker,
        gender: nextGender,
      );
      widget.onSubtitleChange(list);
    }
  }

  Widget _buildSpeakerBadge(SubtitleSegment sub, int idx) {
    final rawSpeaker = sub.speaker.trim();
    final rawGender = sub.gender.trim().toLowerCase();

    final isMale = rawSpeaker.toLowerCase() == 'nam' || rawSpeaker.toLowerCase() == 'male' || rawGender == 'male';
    final isFemale = rawSpeaker.toLowerCase() == 'nữ' || rawSpeaker.toLowerCase() == 'nu' || rawSpeaker.toLowerCase() == 'female' || rawGender == 'female';

    final c = context.colors;
    final t = context.text;
    final String label;
    final Color color;

    if (isMale) {
      label = '👨 Nam';
      color = c.info;
    } else if (isFemale) {
      label = '👩 Nữ';
      color = c.ai;
    } else if (rawSpeaker.isNotEmpty) {
      label = '👤 $rawSpeaker';
      color = c.ai;
    } else {
      label = '👤 Mặc định';
      color = c.textMuted;
    }

    return InkWell(
      onTap: () => _toggleSpeaker(idx),
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Tooltip(
        message: 'Click để đổi người nói (Nam ↔ Nữ)',
        child: Container(
          margin: const EdgeInsets.only(left: AppSpace.xs),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
          decoration: BoxDecoration(
            color: color.tint(),
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: color.tint(0.28), width: 1),
          ),
          child: Text(
            label,
            style: t.caption.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  void _startEditing(int idx) {
    final sub = widget.subtitles[idx];
    _startTimeCtrl.text = TimeFormatUtils.formatSubtitleTime(sub.start);
    _endTimeCtrl.text = TimeFormatUtils.formatSubtitleTime(sub.end);
    setState(() => _editingIndex = idx);
  }

  void _handleDelete(int idx) {
    final list = [...widget.subtitles]..removeAt(idx);
    widget.onSubtitleChange(list);
    if (_editingIndex == idx) setState(() => _editingIndex = null);
  }

  void _handleAddSegment() {
    final lastEnd = widget.subtitles.isNotEmpty ? widget.subtitles.last.end : widget.currentTime;
    final newSeg = SubtitleSegment(
      id: widget.subtitles.length + 1,
      start: widget.currentTime > 0 ? widget.currentTime : lastEnd,
      end: (widget.currentTime > 0 ? widget.currentTime : lastEnd) + 3.0,
      text: '',
      textVi: '',
      textSecondary: '',
    );
    final list = [...widget.subtitles, newSeg]..sort((a, b) => a.start.compareTo(b.start));
    widget.onSubtitleChange(list);
    _startEditing(list.indexOf(newSeg));
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(configProvider);
    final c = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
      ),
      child: Column(
        children: [
          // ── TAB HEADER ──
          AppTabBar(
            isScrollable: true,
            selectedIndex: _tabController.index,
            onChanged: (idx) => _tabController.animateTo(idx),
            tabs: [
              if (widget.customScriptTab != null)
                widget.customScriptTabTitle ?? '📖 Kịch bản AI',
              '📝 Subtitles',
              '📐 Subtitle Style',
              '🖼️ Inpaint',
              '🎙️ Voice & Audio',
              '⚙️ Video & Engine',
              if (widget.showLongVideoTab) '✂️ Video Dài',
            ],
          ),

          // ── TAB VIEWS ──
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // ── CUSTOM SCRIPT TAB (NẾU CÓ - INDEX 0) ──
                if (widget.customScriptTab != null)
                  widget.customScriptTab!,

                // ── SUBTAB 1: SUBTITLES ──
                _buildSubtitlesTab(config),

                // ── SUBTAB 2: SUBTITLE STYLE ──
                _buildSubtitleStyleTab(config),

                // ── SUBTAB 3: INPAINT ──
                _buildInpaintTab(config),

                // ── SUBTAB 4: VOICE & AUDIO ──
                _buildVoiceAudioTab(config),

                // ── SUBTAB 5: VIDEO & ENGINE ──
                _buildVideoEngineTab(config),

                // ── SUBTAB 6: LONG VIDEO ──
                if (widget.showLongVideoTab)
                  _buildLongVideoTab(config),
              ],
            ),
          ),
        ],
      ),
    );
  }

  RegExp? _buildSearchPattern() {
    final q = _searchCtrl.text;
    if (q.isEmpty) return null;
    return RegExp(RegExp.escape(q), caseSensitive: _caseSensitive);
  }

  int _countMatchesInSegment(SubtitleSegment sub, RegExp pattern) {
    int count = 0;
    if (_replaceScope == 'primary' || _replaceScope == 'all') {
      count += pattern.allMatches(sub.textVi).length;
    }
    if (_replaceScope == 'secondary' || _replaceScope == 'all') {
      count += pattern.allMatches(sub.textSecondary).length;
    }
    return count;
  }

  List<int> _getMatchingSegmentIndices(RegExp? pattern) {
    if (pattern == null) return const [];
    final indices = <int>[];
    for (int i = 0; i < widget.subtitles.length; i++) {
      if (_countMatchesInSegment(widget.subtitles[i], pattern) > 0) {
        indices.add(i);
      }
    }
    return indices;
  }

  void _goToMatch(int nextSeq, List<int> matchingIndices) {
    if (matchingIndices.isEmpty) return;
    final normalized = ((nextSeq % matchingIndices.length) + matchingIndices.length) % matchingIndices.length;
    setState(() => _activeMatchSeq = normalized);
    final segIdx = matchingIndices[normalized];
    widget.onSeekToSubtitle?.call(widget.subtitles[segIdx].start);
  }

  SubtitleSegment _replaceInSegment(SubtitleSegment sub, RegExp pattern, String replacement) {
    final newVi = (_replaceScope == 'primary' || _replaceScope == 'all')
        ? sub.textVi.replaceAll(pattern, replacement)
        : null;
    final newSec = (_replaceScope == 'secondary' || _replaceScope == 'all')
        ? sub.textSecondary.replaceAll(pattern, replacement)
        : null;
    return sub.copyWith(textVi: newVi, textSecondary: newSec);
  }

  void _replaceInCurrentMatch(List<int> matchingIndices) {
    final pattern = _buildSearchPattern();
    if (pattern == null || matchingIndices.isEmpty) return;
    final seq = _activeMatchSeq.clamp(0, matchingIndices.length - 1);
    final segIdx = matchingIndices[seq];
    final replacement = _replaceCtrl.text;

    final list = [...widget.subtitles];
    list[segIdx] = _replaceInSegment(list[segIdx], pattern, replacement);
    widget.onSubtitleChange(list);

    // Advance focus to next remaining match if possible
    final remaining = <int>[];
    for (int i = 0; i < list.length; i++) {
      if (_countMatchesInSegment(list[i], pattern) > 0) remaining.add(i);
    }
    setState(() {
      _activeMatchSeq = remaining.isEmpty ? 0 : (seq % remaining.length);
    });
    if (remaining.isNotEmpty) {
      widget.onSeekToSubtitle?.call(list[remaining[_activeMatchSeq]].start);
    }
  }

  void _replaceAllMatches() {
    final pattern = _buildSearchPattern();
    if (pattern == null) return;
    final replacement = _replaceCtrl.text;

    int replacedCount = 0;
    int affectedSegments = 0;
    final updated = <SubtitleSegment>[];

    for (final sub in widget.subtitles) {
      final matches = _countMatchesInSegment(sub, pattern);
      if (matches > 0) {
        replacedCount += matches;
        affectedSegments++;
        updated.add(_replaceInSegment(sub, pattern, replacement));
      } else {
        updated.add(sub);
      }
    }

    if (replacedCount == 0) return;

    widget.onSubtitleChange(updated);
    setState(() => _activeMatchSeq = 0);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã thay $replacedCount cụm từ trong $affectedSegments câu phụ đề. Bấm "Lưu & Render (~2s)" để cập nhật phụ đề & thuyết minh.',
          ),
          backgroundColor: context.colors.success,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Widget _buildHighlightedText(String text, RegExp? pattern, TextStyle baseStyle, AppThemeColors c) {
    if (pattern == null || text.isEmpty) {
      return Text(text, style: baseStyle);
    }
    final matches = pattern.allMatches(text).toList();
    if (matches.isEmpty) {
      return Text(text, style: baseStyle);
    }
    final spans = <TextSpan>[];
    int cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, m.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(m.start, m.end),
          style: baseStyle.copyWith(
            backgroundColor: c.warning.tint(0.35),
            color: c.text,
          ),
        ),
      );
      cursor = m.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }

  Widget _buildSearchReplaceBar(
    AppThemeColors c,
    RegExp? pattern,
    List<int> matchingIndices,
    int totalMatches,
  ) {
    final t = context.text;
    final hasQuery = _searchCtrl.text.isNotEmpty;
    final activeDisplay = matchingIndices.isEmpty
        ? '0/0'
        : '${(_activeMatchSeq % matchingIndices.length) + 1}/${matchingIndices.length}';

    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: _searchCtrl,
                  height: AppSize.control,
                  hint: 'Tìm từ / cụm từ...',
                  prefixIcon: Icon(Icons.search_outlined, size: 14, color: c.textMuted),
                  onChanged: (_) => setState(() => _activeMatchSeq = 0),
                  onSubmitted: (_) => _goToMatch(_activeMatchSeq + 1, matchingIndices),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              if (hasQuery)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                  child: Text(
                    '$activeDisplay ($totalMatches)',
                    style: t.caption.copyWith(
                      color: totalMatches > 0 ? c.accentText : c.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Tooltip(
                message: 'Câu khớp trước',
                child: InkWell(
                  onTap: matchingIndices.isNotEmpty ? () => _goToMatch(_activeMatchSeq - 1, matchingIndices) : null,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: SizedBox(
                    width: AppSize.compact,
                    height: AppSize.compact,
                    child: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 16,
                      color: matchingIndices.isNotEmpty ? c.textSecondary : c.textMuted,
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: 'Câu khớp tiếp theo',
                child: InkWell(
                  onTap: matchingIndices.isNotEmpty ? () => _goToMatch(_activeMatchSeq + 1, matchingIndices) : null,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: SizedBox(
                    width: AppSize.compact,
                    height: AppSize.compact,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: matchingIndices.isNotEmpty ? c.textSecondary : c.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xxs),
              Tooltip(
                message: 'Phân biệt chữ hoa / thường (Aa)',
                child: InkWell(
                  onTap: () => setState(() {
                    _caseSensitive = !_caseSensitive;
                    _activeMatchSeq = 0;
                  }),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: Container(
                    height: AppSize.compact,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _caseSensitive ? c.accent.tint(0.18) : c.inset,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: _caseSensitive ? c.accent : c.border),
                    ),
                    child: Text(
                      'Aa',
                      style: t.caption.copyWith(
                        color: _caseSensitive ? c.accentText : c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xxs),
              Tooltip(
                message: 'Đóng tìm & thay thế',
                child: InkWell(
                  onTap: () => setState(() => _showSearchReplace = false),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: SizedBox(
                    width: AppSize.compact,
                    height: AppSize.compact,
                    child: Icon(Icons.close, size: 14, color: c.textSecondary),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: _replaceCtrl,
                  height: AppSize.control,
                  hint: 'Thay thế bằng...',
                  prefixIcon: Icon(Icons.find_replace_outlined, size: 14, color: c.textMuted),
                  onSubmitted: (_) => _replaceAllMatches(),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Container(
                height: AppSize.control,
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.inset,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _replaceScope,
                    isDense: true,
                    dropdownColor: c.surface,
                    style: t.caption.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                    icon: Icon(Icons.arrow_drop_down, size: 14, color: c.textSecondary),
                    items: const [
                      DropdownMenuItem(value: 'primary', child: Text('Sub chính')),
                      DropdownMenuItem(value: 'secondary', child: Text('Sub phụ')),
                      DropdownMenuItem(value: 'all', child: Text('Chính + Phụ')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _replaceScope = v;
                          _activeMatchSeq = 0;
                        });
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              AppButton.secondary(
                label: 'Thay',
                height: AppSize.control,
                fontSize: 11,
                onPressed: totalMatches > 0 ? () => _replaceInCurrentMatch(matchingIndices) : null,
              ),
              const SizedBox(width: AppSpace.xs),
              AppButton.primary(
                label: 'Thay tất cả',
                height: AppSize.control,
                fontSize: 11,
                onPressed: totalMatches > 0 ? _replaceAllMatches : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 1: SUBTITLES IMPLEMENTATION (INLINE TIMECODE IN/OUT EDITING) ────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildSubtitlesTab(AppConfig config) {
    final notifier = ref.read(configProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final searchPattern = _showSearchReplace ? _buildSearchPattern() : null;
    final matchingIndices = _getMatchingSegmentIndices(searchPattern);
    final totalMatches = searchPattern == null
        ? 0
        : matchingIndices.fold<int>(0, (sum, i) => sum + _countMatchesInSegment(widget.subtitles[i], searchPattern));
    final activeMatchSegIdx = matchingIndices.isEmpty
        ? -1
        : matchingIndices[_activeMatchSeq.clamp(0, matchingIndices.length - 1)];
    return Column(
      children: [
        // Language Selector & Translate All Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
          decoration: BoxDecoration(
            color: c.inset,
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
              Text('From:', style: t.label.copyWith(color: c.textSecondary)),
              const SizedBox(width: AppSpace.xs),
              Container(
                height: AppSize.compact,
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(AppRadius.chip)),
                child: DropdownButton<String>(
                  value: _sourceLang,
                  underline: const SizedBox(),
                  dropdownColor: c.surface,
                  style: t.label.copyWith(color: c.text),
                  items: const [
                    DropdownMenuItem(value: 'auto', child: Text('🌐 Auto Detect')),
                    DropdownMenuItem(value: 'zh', child: Text('🇨🇳 Tiếng Trung')),
                    DropdownMenuItem(value: 'en', child: Text('🇬🇧 Tiếng Anh')),
                    DropdownMenuItem(value: 'ja', child: Text('🇯🇵 Tiếng Nhật')),
                    DropdownMenuItem(value: 'ko', child: Text('🇰🇷 Tiếng Hàn')),
                  ],
                  onChanged: (v) => setState(() => _sourceLang = v!),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Icon(Icons.arrow_forward_outlined, size: 12, color: c.textMuted),
              const SizedBox(width: AppSpace.xs),
              Text('To:', style: t.label.copyWith(color: c.textSecondary)),
              const SizedBox(width: AppSpace.xs),
              Container(
                height: AppSize.compact,
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(AppRadius.chip)),
                child: DropdownButton<String>(
                  value: _targetLang,
                  underline: const SizedBox(),
                  dropdownColor: c.surface,
                  style: t.label.copyWith(color: c.text),
                  items: const [
                    DropdownMenuItem(value: 'vi', child: Text('🇻🇳 Tiếng Việt')),
                    DropdownMenuItem(value: 'en', child: Text('🇬🇧 English')),
                  ],
                  onChanged: (v) => setState(() => _targetLang = v!),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Container(
                height: AppSize.compact,
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: ['dynamic', 'couple', 'family_parent_child', 'friends', 'formal', 'custom'].contains(config.pronounMode)
                        ? config.pronounMode
                        : 'dynamic',
                    dropdownColor: c.surface,
                    style: t.label.copyWith(color: c.accentText),
                    icon: Icon(Icons.arrow_drop_down, size: 14, color: c.accentText),
                    items: const [
                      DropdownMenuItem(value: 'dynamic', child: Text('🎭 Xưng hô: Tự động')),
                      DropdownMenuItem(value: 'couple', child: Text('💑 Cặp đôi (Anh - Em)')),
                      DropdownMenuItem(value: 'family_parent_child', child: Text('👨‍👩‍👧 Gia đình (Bố/Mẹ - Con)')),
                      DropdownMenuItem(value: 'friends', child: Text('👥 Bạn bè (Mình - Cậu)')),
                      DropdownMenuItem(value: 'formal', child: Text('💼 Trang trọng (Tôi - Quý vị)')),
                      DropdownMenuItem(value: 'custom', child: Text('✍️ Tùy chỉnh')),
                    ],
                    onChanged: (v) {
                      if (v != null) notifier.setField((c) => c.copyWith(pronounMode: v));
                    },
                  ),
                ),
              ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Tooltip(
                message: 'Tìm & Thay thế từ/cụm từ trong phụ đề',
                child: InkWell(
                  onTap: () => setState(() => _showSearchReplace = !_showSearchReplace),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: Container(
                    height: AppSize.compact,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _showSearchReplace ? c.accent.tint(0.18) : c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: _showSearchReplace ? c.accent : c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.find_replace_outlined,
                          size: 13,
                          color: _showSearchReplace ? c.accentText : c.textSecondary,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Text(
                          'Tìm & Thay',
                          style: t.label.copyWith(
                            color: _showSearchReplace ? c.accentText : c.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        if (_showSearchReplace)
          _buildSearchReplaceBar(c, searchPattern, matchingIndices, totalMatches),

        // Subtitle Items List
        Expanded(
          child: widget.subtitles.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.subtitles_off_outlined, size: 20, color: c.textMuted),
                      const SizedBox(height: AppSpace.sm),
                      Text('Chưa có dữ liệu phụ đề.', style: t.body.copyWith(color: c.textSecondary)),
                      const SizedBox(height: AppSpace.xs),
                      Text('Hãy chạy nhận diện giọng nói hoặc OCR để trích xuất.', style: t.label.copyWith(color: c.textMuted)),
                      const SizedBox(height: AppSpace.md),
                      AppButton.secondary(
                        icon: Icons.add_outlined,
                        label: 'Thêm Phụ Đề Thủ Công',
                        onPressed: _handleAddSegment,
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: widget.subtitles.length,
                  itemBuilder: (ctx, idx) {
                    final sub = widget.subtitles[idx];
                    final isActive = widget.currentTime >= sub.start && widget.currentTime <= sub.end;
                    final isEditing = _editingIndex == idx;
                    final isSearchTarget = activeMatchSegIdx == idx;

                    return Container(
                      margin: const EdgeInsets.only(bottom: AppSpace.sm),
                      padding: const EdgeInsets.all(AppSpace.sm),
                      decoration: BoxDecoration(
                        color: c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: isActive
                              ? c.accent
                              : (isEditing
                                  ? c.accent
                                  : (isSearchTarget ? c.warning : c.border)),
                          width: isActive || isEditing || isSearchTarget ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── ROW 1: INDEX + TIMECODE EDITING + IN/OUT BUTTONS + ACTIONS ──
                          Row(
                            children: [
                              Text('#${idx + 1}', style: t.label.copyWith(color: c.accentText, fontWeight: FontWeight.w600)),
                              const SizedBox(width: AppSpace.sm),

                              // Start Time (In)
                              if (isEditing)
                                SizedBox(
                                  width: 84,
                                  height: AppSize.compact,
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.surfaceRaised,
                                      borderRadius: BorderRadius.circular(AppRadius.chip),
                                      border: Border.all(color: c.accent),
                                    ),
                                    child: TextField( // ui-exempt: inline timecode editor
                                      controller: _startTimeCtrl,
                                      textAlignVertical: TextAlignVertical.center,
                                      style: t.mono(size: 11, color: c.accentText),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(horizontal: AppSpace.xs),
                                        border: InputBorder.none,
                                      ),
                                      onSubmitted: (val) {
                                        _updateItemTime(idx, start: TimeFormatUtils.parseTimecodeToSeconds(val));
                                      },
                                    ),
                                  ),
                                )
                              else
                                InkWell(
                                  onTap: () => widget.onSeekToSubtitle?.call(sub.start),
                                  onDoubleTap: () => _startEditing(idx),
                                  child: Text(
                                    TimeFormatUtils.formatSubtitleTime(sub.start),
                                    style: t.mono(size: 11, color: c.textSecondary),
                                  ),
                                ),

                              // Quick In Grab Button
                              InkWell(
                                onTap: () {
                                  _updateItemTime(idx, start: widget.currentTime);
                                  if (isEditing) _startTimeCtrl.text = TimeFormatUtils.formatSubtitleTime(widget.currentTime);
                                },
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: c.surfaceRaised,
                                    borderRadius: BorderRadius.circular(AppRadius.chip),
                                    border: Border.all(color: c.accent.tint(0.5)),
                                  ),
                                  child: Text('⏱️ In', style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                                ),
                              ),

                              Text('➔', style: t.caption.copyWith(color: c.textMuted)),

                              // End Time (Out)
                              if (isEditing)
                                SizedBox(
                                  width: 84,
                                  height: AppSize.compact,
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.surfaceRaised,
                                      borderRadius: BorderRadius.circular(AppRadius.chip),
                                      border: Border.all(color: c.accent),
                                    ),
                                    child: TextField( // ui-exempt: inline timecode editor
                                      controller: _endTimeCtrl,
                                      textAlignVertical: TextAlignVertical.center,
                                      style: t.mono(size: 11, color: c.accentText),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(horizontal: AppSpace.xs),
                                        border: InputBorder.none,
                                      ),
                                      onSubmitted: (val) {
                                        _updateItemTime(idx, end: TimeFormatUtils.parseTimecodeToSeconds(val));
                                      },
                                    ),
                                  ),
                                )
                              else
                                InkWell(
                                  onTap: () => widget.onSeekToSubtitle?.call(sub.end),
                                  onDoubleTap: () => _startEditing(idx),
                                  child: Text(
                                    TimeFormatUtils.formatSubtitleTime(sub.end),
                                    style: t.mono(size: 11, color: c.textSecondary),
                                  ),
                                ),

                              // Quick Out Grab Button
                              InkWell(
                                onTap: () {
                                  _updateItemTime(idx, end: widget.currentTime);
                                  if (isEditing) _endTimeCtrl.text = TimeFormatUtils.formatSubtitleTime(widget.currentTime);
                                },
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: c.surfaceRaised,
                                    borderRadius: BorderRadius.circular(AppRadius.chip),
                                    border: Border.all(color: c.accent.tint(0.5)),
                                  ),
                                  child: Text('⏱️ Out', style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                                ),
                              ),

                              // Speaker / Gender Badge
                              _buildSpeakerBadge(sub, idx),

                              const Spacer(),

                              // Edit Mode Toggle Button
                              IconButton(
                                icon: Icon(isEditing ? Icons.check_circle_outlined : Icons.edit_outlined, size: 14, color: isEditing ? c.success : c.textSecondary),
                                tooltip: isEditing ? 'Hoàn tất sửa' : 'Chỉnh sửa chi tiết',
                                onPressed: () {
                                  if (isEditing) {
                                    final sSec = TimeFormatUtils.parseTimecodeToSeconds(_startTimeCtrl.text);
                                    final eSec = TimeFormatUtils.parseTimecodeToSeconds(_endTimeCtrl.text);
                                    _updateItemTime(idx, start: sSec, end: eSec);
                                    setState(() => _editingIndex = null);
                                  } else {
                                    _startEditing(idx);
                                  }
                                },
                              ),

                              // Delete Button
                              IconButton(
                                icon: Icon(Icons.delete_outline, size: 14, color: c.danger),
                                tooltip: 'Xóa câu này',
                                onPressed: () => _handleDelete(idx),
                              ),
                            ],
                          ),

                          const SizedBox(height: AppSpace.xs),

                          // ── ROW 2: 3-TIER MULTILINGUAL TEXT ──
                          // 1. Primary Translation (Tiếng Việt)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: c.accent.tint(),
                                  borderRadius: BorderRadius.circular(AppRadius.chip),
                                ),
                                child: Text('Chính', style: t.caption.copyWith(color: c.accentText, fontWeight: FontWeight.w600)),
                              ),
                              const SizedBox(width: AppSpace.xs),
                              Expanded(
                                child: isEditing
                                    ? _SubtitleInlineEditor(
                                        key: ValueKey('vi_${sub.id}_$idx'),
                                        text: sub.textVi,
                                        style: t.bodyStrong.copyWith(color: c.accentText),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                                          hintText: 'Bản dịch chính (Tiếng Việt)...',
                                          hintStyle: t.label.copyWith(color: c.textMuted),
                                          border: UnderlineInputBorder(borderSide: BorderSide(color: c.accent)),
                                        ),
                                        onChanged: (v) => _updateItemText(idx, textVi: v),
                                      )
                                    : (sub.textVi.isNotEmpty
                                        ? _buildHighlightedText(
                                            sub.textVi,
                                            (_replaceScope == 'primary' || _replaceScope == 'all') ? searchPattern : null,
                                            t.bodyStrong.copyWith(color: c.text),
                                            c,
                                          )
                                        : Text(
                                            '(Chưa có bản dịch chính)',
                                            style: t.bodyStrong.copyWith(color: c.textMuted),
                                          )),
                              ),
                            ],
                          ),

                          // 2. Secondary Translation (Tiếng Anh - Song ngữ)
                          if (isEditing || sub.textSecondary.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.xs),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: c.info.tint(),
                                    borderRadius: BorderRadius.circular(AppRadius.chip),
                                  ),
                                  child: Text('Phụ', style: t.caption.copyWith(color: c.info, fontWeight: FontWeight.w600)),
                                ),
                                const SizedBox(width: AppSpace.xs),
                                Expanded(
                                  child: isEditing
                                      ? _SubtitleInlineEditor(
                                          key: ValueKey('sec_${sub.id}_$idx'),
                                          text: sub.textSecondary,
                                          style: t.label.copyWith(color: c.info),
                                          decoration: InputDecoration(
                                            isDense: true,
                                            contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                                            hintText: 'Bản dịch phụ (Tiếng Anh song ngữ)...',
                                            hintStyle: t.label.copyWith(color: c.textMuted),
                                            border: UnderlineInputBorder(borderSide: BorderSide(color: c.info)),
                                          ),
                                          onChanged: (v) => _updateItemText(idx, textSecondary: v),
                                        )
                                      : _buildHighlightedText(
                                          sub.textSecondary,
                                          (_replaceScope == 'secondary' || _replaceScope == 'all') ? searchPattern : null,
                                          t.label.copyWith(color: c.info),
                                          c,
                                        ),
                                ),
                              ],
                            ),
                          ],

                          // 3. Original Text (OCR / Whisper)
                          if (isEditing || sub.text.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              sub.text.isNotEmpty ? 'Gốc: ${sub.text}' : 'Gốc: [Trống]',
                              style: t.label.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),

        // Bottom Action Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
          decoration: BoxDecoration(
            color: c.inset,
            border: Border(top: BorderSide(color: c.border)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                AppButton.ghost(
                  label: 'Thêm Phụ Đề',
                  icon: Icons.add_outlined,
                  height: AppSize.control,
                  fontSize: 11,
                  onPressed: _handleAddSegment,
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.secondary(
                  label: 'Dịch Toàn Bộ (AI)',
                  icon: Icons.bolt_outlined,
                  height: AppSize.control,
                  fontSize: 11,
                  isLoading: widget.isProcessing,
                  onPressed: widget.isProcessing ? null : widget.onTranslateAll,
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.success(
                  label: 'Lưu & Render (~2s)',
                  icon: Icons.flash_on_outlined,
                  height: AppSize.control,
                  fontSize: 11,
                  onPressed: widget.onSaveSubtitles,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 2: SUBTITLE STYLE (Primary + Secondary expandable) ─────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildSubtitleStyleTab(AppConfig config) {
    final notifier = ref.read(configProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // ── 🅰️ PRIMARY SUBTITLE ──
        _buildSectionHeader('🅰️ PHỤ ĐỀ CHÍNH (PRIMARY SUBTITLE)'),
        const SizedBox(height: 8),

        const SizedBox(height: 8),

        _buildToggleRow(
          label: 'Bật Hiển Thị Sub Chính',
          value: config.subtitleShowPrimary,
          onChanged: (val) => notifier.setField((c) => c.copyWith(
            subtitleShowPrimary: val,
            showSubtitle: val || c.subtitleSecondaryShow,
          )),
        ),

        if (config.subtitleShowPrimary) ...[
          const SizedBox(height: 4),
          _buildToggleRow(
            label: 'Vị Trí Thủ Công (Manual Region)',
            subtitle: 'Tắt = Tự động bám Inpaint Box',
            value: config.subtitleRegion != null,
            onChanged: (val) {
              if (val) {
                notifier.setField((c) => c.copyWith(
                    subtitleRegion:
                        config.inpaintRegion ?? [0.76, 0.05, 0.86, 0.95]));
              } else {
                notifier.setField((c) => c.copyWith(setSubtitleRegionNull: true));
              }
            },
          ),

          if (config.subtitleRegion != null) ...[
            _buildRegionEditRow(
              label: 'Tọa Độ Sub Chính (subtitle.region):',
              region: config.subtitleRegion!,
              layerType: FrameLayerType.primarySub,
              onReset: () => notifier.setField((c) => c.copyWith(setSubtitleRegionNull: true)),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: Text(
                '↳ Tự động căn giữa theo Hộp Inpaint (Auto Focus)',
                style: context.text.label.copyWith(
                  color: context.colors.textMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),

          // Font + Size in row
          Row(
            children: [
              Expanded(
                flex: 2,
                child: _buildDropdownRow(
                  label: 'Font Chữ Sub Chính:',
                  value: config.fontName.isNotEmpty ? config.fontName : 'Arial',
                  items: ref.watch(availableFontsProvider).map((f) {
                    return DropdownMenuItem(
                      value: f.name,
                      child: Row(
                        children: [
                          if (f.isCustom) ...[
                            Icon(Icons.folder_outlined, size: 12, color: context.colors.accentText),
                            const SizedBox(width: AppSpace.xs),
                          ],
                          Text(f.name, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (v) =>
                      notifier.setField((c) => c.copyWith(fontName: v)),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                flex: 1,
                child: _buildTextFormInput(
                  label: 'Cỡ Chữ (px):',
                  hint: 'Auto',
                  value: config.fontSize,
                  onChanged: (v) =>
                      notifier.setField((c) => c.copyWith(fontSize: v)),
                ),
              ),
            ],
          ),

          SmartColorPickerRow(
            label: 'Màu Chữ (font_color):',
            currentColor: config.fontColor,
            presets: const [
              ColorPreset(
                  label: '⚪ Trắng (&H00FFFFFF)',
                  code: '&H00FFFFFF',
                  previewColor: Colors.white), // ui-exempt: subtitle color preset
              ColorPreset(
                  label: '🟡 Vàng (&H0000FFFF)',
                  code: '&H0000FFFF',
                  previewColor: Color(0xFFFFFF00)), // ui-exempt: subtitle color preset
              ColorPreset(
                  label: '🔵 Cyan (&H00FFFF00)',
                  code: '&H00FFFF00',
                  previewColor: Color(0xFF00FFFF)), // ui-exempt: subtitle color preset
              ColorPreset(
                  label: '🔴 Đỏ (&H000000FF)',
                  code: '&H000000FF',
                  previewColor: Color(0xFFFF0000)), // ui-exempt: subtitle color preset
              ColorPreset(
                  label: '⚫ Đen (&H00000000)',
                  code: '&H00000000',
                  previewColor: Colors.black), // ui-exempt: subtitle color preset
            ],
            onChanged: (v) =>
                notifier.setField((c) => c.copyWith(fontColor: v)),
          ),
        ],

        Divider(color: context.colors.border, height: 20),

        // ── 🅱️ SECONDARY SUBTITLE ──
        _buildSectionHeader('🅱️ PHỤ ĐỀ PHỤ SONG NGỮ (SECONDARY SUBTITLE)'),
        const SizedBox(height: 8),

        _buildToggleRow(
          label: 'Bật Hiển Thị Sub Phụ (Song Ngữ)',
          value: config.subtitleSecondaryShow,
          onChanged: (val) => notifier.setField((c) => c.copyWith(
            subtitleSecondaryShow: val,
            showSubtitle: val || c.subtitleShowPrimary,
          )),
        ),

        if (config.subtitleSecondaryShow) ...[
          _buildDropdownRow(
            label: 'Ngôn Ngữ Sub Phụ (secondary_lang):',
            value: config.secondaryLang,
            items: _getSecondaryLangItems(config.secondaryLang),
            onChanged: (v) => notifier.setField((c) => c.copyWith(secondaryLang: v ?? '')),
          ),
          const SizedBox(height: 6),
          _buildToggleRow(
            label: 'Vị Trí Thủ Công Sub Phụ (Manual Region)',
            subtitle: 'Tắt = Tự động bám theo Sub Chính',
            value: config.subtitleSecondaryRegion != null,
            onChanged: (val) {
              if (val) {
                notifier.setField((c) => c.copyWith(
                    subtitleSecondaryRegion: [0.87, 0.05, 0.95, 0.95]));
              } else {
                notifier.setField(
                    (c) => c.copyWith(setSubtitleSecondaryRegionNull: true));
              }
            },
          ),

          if (config.subtitleSecondaryRegion != null) ...[
            _buildRegionEditRow(
              label: 'Tọa Độ Sub Phụ (subtitle.secondary.region):',
              region: config.subtitleSecondaryRegion!,
              layerType: FrameLayerType.secondarySub,
              onReset: () => notifier.setField((c) => c.copyWith(setSubtitleSecondaryRegionNull: true)),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: Text(
                '↳ Tự động bám theo Sub Chính (cách box_gap px)',
                style: context.text.label.copyWith(
                  color: context.colors.textMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),

          // Secondary font dropdown
          _buildDropdownRow(
            label: 'Font Chữ Sub Phụ:',
            value: config.subtitleSecondaryFontName.isNotEmpty ? config.subtitleSecondaryFontName : config.fontName,
            items: ref.watch(availableFontsProvider).map((f) {
              return DropdownMenuItem(
                value: f.name,
                child: Row(
                  children: [
                    if (f.isCustom) ...[
                      Icon(Icons.folder_outlined, size: 12, color: context.colors.accentText),
                      const SizedBox(width: AppSpace.xs),
                    ],
                    Text(f.name, overflow: TextOverflow.ellipsis),
                  ],
                ),
              );
            }).toList(),
            onChanged: (v) => notifier.setField((c) => c.copyWith(subtitleSecondaryFontName: v)),
          ),
          const SizedBox(height: AppSpace.xs),

          _buildSliderRow(
              'Tỷ Lệ Cỡ Chữ Phụ So Với Chính:',
              config.subtitleSecondaryFontScale,
              0.5,
              1.0, (v) {
            notifier.setField((c) => c.copyWith(
                subtitleSecondaryFontScale:
                    double.parse(v.toStringAsFixed(2))));
          }, format: (v) => '${(v * 100).toInt()}%'),

          SmartColorPickerRow(
            label: 'Màu Chữ Phụ (font_color):',
            currentColor: config.subtitleSecondaryFontColor,
            presets: const [
              ColorPreset(
                  label: '⚪ Trắng Xám (&H00D0D0D0)',
                  code: '&H00D0D0D0',
                  previewColor: Color(0xFFD0D0D0)), // ui-exempt: subtitle color preset
              ColorPreset(
                  label: '⚪ Trắng (&H00FFFFFF)',
                  code: '&H00FFFFFF',
                  previewColor: Colors.white), // ui-exempt: subtitle color preset
              ColorPreset(
                  label: '🟡 Vàng (&H0000FFFF)',
                  code: '&H0000FFFF',
                  previewColor: Color(0xFFFFFF00)), // ui-exempt: subtitle color preset
            ],
            onChanged: (v) => notifier
                .setField((c) => c.copyWith(subtitleSecondaryFontColor: v)),
          ),
        ],

        Divider(color: context.colors.border, height: 20),

        // ── LAYOUT & TIMING ──
        _buildSectionHeader('🔀 BỐ CỤC SONG NGỮ & THỜI GIAN (LAYOUT)'),
        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: _buildDropdownRow(
                label: 'Thứ Tự Dòng:',
                value: config.subtitleOrder,
                items: const [
                  DropdownMenuItem(
                      value: 'primary_top',
                      child: Text('Chính Trên, Phụ Dưới')),
                  DropdownMenuItem(
                      value: 'secondary_top',
                      child: Text('Phụ Trên, Chính Dưới')),
                ],
                onChanged: (v) =>
                    notifier.setField((c) => c.copyWith(subtitleOrder: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTextFormInput(
                label: 'Khoảng Cách 2 Hộp (px):',
                hint: '8',
                value: config.boxGap.toString(),
                onChanged: (v) => notifier.setField(
                    (c) => c.copyWith(boxGap: int.tryParse(v) ?? 8)),
              ),
            ),
          ],
        ),

        _buildToggleRow(
          label: 'Tách 2 Hộp Nền Riêng Biệt (box_split)',
          value: config.boxSplit,
          onChanged: (val) =>
              notifier.setField((c) => c.copyWith(boxSplit: val)),
        ),

        _buildSliderRow(
            'Ngưỡng Đóng Sub Khi Chuyển Cảnh (max_gap_fill):',
            config.maxGapFill,
            0.2,
            2.0, (v) {
          notifier.setField((c) => c.copyWith(
              maxGapFill: double.parse(v.toStringAsFixed(2))));
        }, format: (v) => '${v.toStringAsFixed(2)}s'),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 3: INPAINT (Xóa Sub Cũ + Hộp Nền + Watermark) ─────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildInpaintTab(AppConfig config) {
    final notifier = ref.read(configProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // ── INPAINT ENGINE & MASTER TOGGLE ──
        _buildSectionHeader('🖼️ XÓA SUB CŨ (INPAINT ENGINE)'),
        const SizedBox(height: 8),

        _buildToggleRow(
          label: 'Bật Xóa Sub Cũ / Hộp Nền (show_box)',
          value: config.inpaintShowBox,
          onChanged: (val) =>
              notifier.setField((c) => c.copyWith(inpaintShowBox: val)),
        ),
        const SizedBox(height: 8),

        _buildDropdownRow(
          label: 'Inpaint Engine:',
          value: config.inpaintEngine,
          items: [
            const DropdownMenuItem(
                value: 'box_color', child: Text('box_color (Hộp Màu Tối)')),
            const DropdownMenuItem(
                value: 'ffmpeg_blur', child: Text('ffmpeg_blur (Mờ Kính)')),
            if (!Platform.isWindows)
              const DropdownMenuItem(
                  value: 'apple_vision_inpaint',
                  child: Text('apple_vision_inpaint (AI Inpaint)')),
            const DropdownMenuItem(
                value: 'opencv', child: Text('opencv (CV2 Inpaint)')),
          ],
          onChanged: (v) =>
              notifier.setField((c) => c.copyWith(inpaintEngine: v)),
        ),
        if (config.inpaintEngine == 'ffmpeg_blur')
          const SizedBox(height: 4),
          _buildSliderRow(
              'Độ Mờ Kính (blur_radius):', config.inpaintBlurRadius.toDouble(), 5.0, 40.0,
              (v) {
            notifier.setField((c) => c.copyWith(inpaintBlurRadius: v.toInt()));
          }, format: (v) => '${v.toInt()} px'),

        if (config.inpaintEngine == 'apple_vision_inpaint' ||
            config.inpaintEngine == 'opencv')
          _buildDropdownRow(
            label: 'Thuật Toán Inpaint (Method):',
            value: config.inpaintMethod,
            items: const [
              DropdownMenuItem(
                  value: 'vertical_gradient',
                  child: Text('vertical_gradient (Khử Vệt Sọc - Tự Nhiên)')),
              DropdownMenuItem(
                  value: 'navier_stokes',
                  child: Text('navier_stokes (Dòng Chảy Fluid)')),
              DropdownMenuItem(
                  value: 'telea', child: Text('telea (Fast Marching)')),
            ],
            onChanged: (v) =>
                notifier.setField((c) => c.copyWith(inpaintMethod: v)),
          ),

        // Inpaint Region
        const SizedBox(height: 4),
        _buildRegionEditRow(
          label: 'Vùng Che Sub Cũ (Inpaint Region):',
          region: config.inpaintRegion,
          layerType: FrameLayerType.inpaint,
          onReset: config.inpaintRegion != null
              ? () => notifier
                  .setField((c) => c.copyWith(setInpaintRegionNull: true))
              : null,
          nullLabel: 'Tự động nhận diện (Auto Detect từ OCR)',
        ),

        _buildSliderRow(
            'Nới Lề Dọc (padding_y):', config.inpaintPaddingY, 0.0, 0.1,
            (v) {
          notifier.setField((c) => c.copyWith(
              inpaintPaddingY: double.parse(v.toStringAsFixed(3))));
        }, format: (v) => '${(v * 100).toStringAsFixed(1)}%'),

        // Thời Gian Mở Sớm & Đóng Trễ Hộp Che
        Row(
          children: [
            Expanded(
              child: _buildTextFormInput(
                label: 'Mở Sớm Hộp Inpaint (box_lead_in):',
                hint: '0.25',
                value: config.boxLeadIn.toString(),
                onChanged: (v) => notifier.setField(
                    (c) => c.copyWith(boxLeadIn: double.tryParse(v) ?? 0.25)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTextFormInput(
                label: 'Đóng Trễ Hộp Inpaint (box_lead_out):',
                hint: '0.15',
                value: config.boxLeadOut.toString(),
                onChanged: (v) => notifier.setField(
                    (c) => c.copyWith(
                        boxLeadOut: double.tryParse(v) ?? 0.15)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        if (config.inpaintEngine == 'box_color') ...[
          Divider(color: context.colors.border, height: 20),
          _buildSectionHeader('🎨 CẤU HÌNH HỘP NỀN BOX COLOR'),
          const SizedBox(height: AppSpace.sm),

          SmartColorPickerRow(
            label: 'Màu Nền Box (bg_color):',
            currentColor: config.boxBgColor,
            presets: const [
              ColorPreset(
                  label: '⚫ Đen (black)',
                  code: 'black',
                  previewColor: Colors.black), // ui-exempt: box color preset
              ColorPreset(
                  label: '🌑 Đen Slate (#0f172a)',
                  code: '#0f172a',
                  previewColor: Color(0xFF0F172A)), // ui-exempt: box color preset
              ColorPreset(
                  label: '🔘 Xám Đậm (#1e1e1e)',
                  code: '#1e1e1e',
                  previewColor: Color(0xFF1E1E1E)), // ui-exempt: box color preset
              ColorPreset(
                  label: '⚪ Trắng (white)',
                  code: 'white',
                  previewColor: Colors.white), // ui-exempt: box color preset
            ],
            onChanged: (v) =>
                notifier.setField((c) => c.copyWith(boxBgColor: v)),
          ),

          _buildSliderRow(
              'Độ Đậm Nền (bg_opacity):', config.boxBgOpacity, 0.1, 1.0,
              (v) {
            notifier.setField((c) => c.copyWith(
                boxBgOpacity: double.parse(v.toStringAsFixed(2))));
          }, format: (v) => '${(v * 100).toInt()}%'),

          SmartColorPickerRow(
            label: 'Màu Viền Hộp (border_color):',
            currentColor: config.boxBorderColor,
            presets: const [
              ColorPreset(
                  label: '⚪ Trắng Mờ (&H40FFFFFF)',
                  code: '&H40FFFFFF',
                  previewColor: Color(0xC0FFFFFF)), // ui-exempt: box border preset
              ColorPreset(
                  label: '🟡 Vàng (&H0000FFFF)',
                  code: '&H0000FFFF',
                  previewColor: Color(0xFFFFFF00)), // ui-exempt: box border preset
              ColorPreset(
                  label: '🔵 Cyan (&H00FFFF00)',
                  code: '&H00FFFF00',
                  previewColor: Color(0xFF00FFFF)), // ui-exempt: box border preset
              ColorPreset(
                  label: '🚫 Không Viền (none)',
                  code: 'none',
                  previewColor: Colors.transparent),
            ],
            onChanged: (v) =>
                notifier.setField((c) => c.copyWith(boxBorderColor: v)),
          ),

          Row(
            children: [
              Expanded(
                child: _buildDropdownRow(
                  label: 'Độ Dày Viền:',
                  value: config.boxBorderWidth.toString(),
                  items: const [
                    DropdownMenuItem(value: '1', child: Text('1 px (Mảnh)')),
                    DropdownMenuItem(value: '2', child: Text('2 px (Vừa)')),
                    DropdownMenuItem(value: '3', child: Text('3 px (Đậm)')),
                  ],
                  onChanged: (v) => notifier.setField((c) =>
                      c.copyWith(boxBorderWidth: int.tryParse(v ?? '2') ?? 2)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildDropdownRow(
                  label: 'Bo Góc Viền:',
                  value: config.boxBorderRadius.toString(),
                  items: const [
                    DropdownMenuItem(value: '0', child: Text('0 px (Vuông)')),
                    DropdownMenuItem(value: '4', child: Text('4 px')),
                    DropdownMenuItem(
                        value: '8', child: Text('8 px (Mặc định)')),
                    DropdownMenuItem(value: '12', child: Text('12 px (Tròn)')),
                  ],
                  onChanged: (v) => notifier.setField((c) => c.copyWith(
                      boxBorderRadius: int.tryParse(v ?? '8') ?? 8)),
                ),
              ),
            ],
          ),
        ],

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── WATERMARK ──
        _buildSectionHeader('3. WATERMARK & BRANDING (LOGO THƯƠNG HIỆU)'),
        const SizedBox(height: AppSpace.sm),

        _buildToggleRow(
          label: 'Bật Watermark / Logo Thương Hiệu (enabled)',
          value: config.watermarkEnabled,
          onChanged: (val) => notifier.setField((c) => c.copyWith(watermarkEnabled: val)),
        ),

        if (config.watermarkEnabled) ...[
          // Vùng đặt Watermark (Region)
          _buildRegionEditRow(
            label: 'Vùng Đặt Watermark (watermark.region):',
            region: config.watermarkRegion,
            layerType: FrameLayerType.watermark,
            onReset: () => notifier.setField((c) => c.copyWith(watermarkRegion: [0.02, 0.85, 0.05, 0.95])),
          ),

          // Logo Image Path with File Picker (Ưu tiên 1)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _buildTextFormInput(
                  label: 'Đường Dẫn Ảnh Logo PNG (Ưu Tiên 1):',
                  hint: 'assets/.../logo.png',
                  value: config.watermarkImage,
                  onChanged: (v) => notifier.setField((c) => c.copyWith(watermarkImage: v)),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              AppButton.secondary(
                icon: Icons.folder_open_outlined,
                label: 'Chọn Ảnh...',
                height: AppSize.form,
                onPressed: () async {
                  final result = await FilePicker.platform.pickFiles(type: FileType.image);
                  if (result != null && result.files.single.path != null) {
                    notifier.setField((c) => c.copyWith(watermarkImage: result.files.single.path!));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),

          // Watermark Text (Ưu tiên 2)
          _buildTextFormInput(
            label: 'Chữ Hiển Thị Nếu Không Có Ảnh (Ưu Tiên 2):',
            hint: 'Sub-Video AI',
            value: config.watermarkText,
            onChanged: (v) => notifier.setField((c) => c.copyWith(watermarkText: v)),
          ),
          const SizedBox(height: AppSpace.xs),

          // Font Name Dropdown
          _buildDropdownRow(
            label: 'Font Chữ Watermark (font_name):',
            value: config.watermarkFontName.isNotEmpty ? config.watermarkFontName : 'Arial',
            items: ref.watch(availableFontsProvider).map((f) {
              return DropdownMenuItem(
                value: f.name,
                child: Row(
                  children: [
                    if (f.isCustom) ...[
                      Icon(Icons.folder_outlined, size: 12, color: context.colors.accentText),
                      const SizedBox(width: AppSpace.xs),
                    ],
                    Text(f.name, overflow: TextOverflow.ellipsis),
                  ],
                ),
              );
            }).toList(),
            onChanged: (v) => notifier.setField((c) => c.copyWith(watermarkFontName: v)),
          ),

          // Smart Color Picker for Watermark Font Color
          SmartColorPickerRow(
            label: 'Màu Chữ Watermark (font_color):',
            currentColor: config.watermarkFontColor,
            preferAssFormat: false,
            presets: const [
              ColorPreset(label: '⚪ Trắng (white)', code: 'white', previewColor: Colors.white), // ui-exempt: watermark color preset
              ColorPreset(label: '🟡 Vàng (yellow)', code: 'yellow', previewColor: Color(0xFFFFFF00)), // ui-exempt: watermark color preset
              ColorPreset(label: '🔵 Xanh Cyan (cyan)', code: 'cyan', previewColor: Color(0xFF00FFFF)), // ui-exempt: watermark color preset
              ColorPreset(label: '🔴 Đỏ (red)', code: 'red', previewColor: Color(0xFFFF0000)), // ui-exempt: watermark color preset
              ColorPreset(label: '⚫ Đen (black)', code: 'black', previewColor: Colors.black), // ui-exempt: watermark color preset
            ],
            onChanged: (v) => notifier.setField((c) => c.copyWith(watermarkFontColor: v)),
          ),

          // Opacity Slider
          _buildSliderRow('Độ Đậm Logo / Text (Opacity):', config.watermarkOpacity, 0.1, 1.0, (v) {
            notifier.setField((c) => c.copyWith(watermarkOpacity: double.parse(v.toStringAsFixed(2))));
          }, format: (v) => '${(v * 100).toInt()}%'),

          // Blur BG Toggle
          _buildToggleRow(
            label: 'Nền Mờ Kính Cho Watermark (blur_bg)',
            subtitle: 'Làm mờ nền đằng sau để nổi bật logo thương hiệu',
            value: config.watermarkBlurBg,
            onChanged: (val) => notifier.setField((c) => c.copyWith(watermarkBlurBg: val)),
          ),
        ],
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 3: VOICE & AUDIO (1:1 CONFIG.YAML) ─────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildVoiceAudioTab(AppConfig config) {
    final notifier = ref.read(configProvider.notifier);
    final customVoices = ref.watch(enabledCustomVoicesProvider);
    final customVoiceDropdownItems = customVoices.map((v) => DropdownMenuItem(
      value: v.fullId,
      child: Text('✨ ${v.name} (VieNeu)'),
    )).toList();

    final isEnglish = config.targetLang.toLowerCase() == 'en';
    final List<DropdownMenuItem<String>> defaultVoiceItems = [
      ...customVoiceDropdownItems,
      ...(isEnglish
        ? const [
            DropdownMenuItem(value: 'en-US-JennyNeural', child: Text('🇺🇸 en-US-JennyNeural (Nữ Mỹ - Tự nhiên)')),
            DropdownMenuItem(value: 'en-US-GuyNeural', child: Text('🇺🇸 en-US-GuyNeural (Nam Mỹ - Truyền cảm)')),
            DropdownMenuItem(value: 'en-US-AriaNeural', child: Text('🇺🇸 en-US-AriaNeural (Nữ Mỹ - Sôi nổi)')),
            DropdownMenuItem(value: 'en-US-ChristopherNeural', child: Text('🇺🇸 en-US-ChristopherNeural (Nam Mỹ - Trầm ấm)')),
            DropdownMenuItem(value: 'en-GB-SoniaNeural', child: Text('🇬🇧 en-GB-SoniaNeural (Nữ Anh - Chuẩn)')),
            DropdownMenuItem(value: 'en-GB-RyanNeural', child: Text('🇬🇧 en-GB-RyanNeural (Nam Anh - Lịch lãm)')),
            DropdownMenuItem(value: 'en-AU-NatashaNeural', child: Text('🇦🇺 en-AU-NatashaNeural (Nữ Úc - Trong trẻo)')),
            DropdownMenuItem(value: 'en-AU-WilliamNeural', child: Text('🇦🇺 en-AU-WilliamNeural (Nam Úc - Thân thiện)')),
            DropdownMenuItem(value: '0', child: Text('🔇 0 (Tắt TTS - Giữ 100% Âm Gốc)')),
          ]
        : const [
            DropdownMenuItem(value: 'vi-VN-BanMai', child: Text('🌸 vi-VN-BanMai (Google TTS)')),
            DropdownMenuItem(value: 'vi-VN-HoaiMyNeural', child: Text('🎙️ vi-VN-HoaiMyNeural (EdgeTTS Nữ)')),
            DropdownMenuItem(value: 'vi-VN-NamMinhNeural', child: Text('🎙️ vi-VN-NamMinhNeural (EdgeTTS Nam)')),
            DropdownMenuItem(value: '0', child: Text('🔇 0 (Tắt TTS - Giữ 100% Âm Gốc)')),
          ]),
    ];

    final List<DropdownMenuItem<String>> maleVoiceItems = [
      ...customVoiceDropdownItems,
      ...(isEnglish
        ? const [
            DropdownMenuItem(value: 'en-US-GuyNeural', child: Text('🇺🇸 en-US-GuyNeural (Nam Mỹ)')),
            DropdownMenuItem(value: 'en-US-ChristopherNeural', child: Text('🇺🇸 en-US-ChristopherNeural (Nam Mỹ)')),
            DropdownMenuItem(value: 'en-GB-RyanNeural', child: Text('🇬🇧 en-GB-RyanNeural (Nam Anh)')),
            DropdownMenuItem(value: 'en-AU-WilliamNeural', child: Text('🇦🇺 en-AU-WilliamNeural (Nam Úc)')),
          ]
        : const [
            DropdownMenuItem(value: 'vi-VN-NamMinhNeural', child: Text('🎙️ vi-VN-NamMinhNeural (Nam EdgeTTS)')),
            DropdownMenuItem(value: 'vi-VN-BanMai', child: Text('🌸 vi-VN-BanMai (Google TTS)')),
            DropdownMenuItem(value: 'vi-VN-HoaiMyNeural', child: Text('🎙️ vi-VN-HoaiMyNeural (Hoài My)')),
          ]),
    ];

    final List<DropdownMenuItem<String>> femaleVoiceItems = [
      ...customVoiceDropdownItems,
      ...(isEnglish
        ? const [
            DropdownMenuItem(value: 'en-US-JennyNeural', child: Text('🇺🇸 en-US-JennyNeural (Nữ Mỹ)')),
            DropdownMenuItem(value: 'en-US-AriaNeural', child: Text('🇺🇸 en-US-AriaNeural (Nữ Mỹ)')),
            DropdownMenuItem(value: 'en-GB-SoniaNeural', child: Text('🇬🇧 en-GB-SoniaNeural (Nữ Anh)')),
            DropdownMenuItem(value: 'en-AU-NatashaNeural', child: Text('🇦🇺 en-AU-NatashaNeural (Nữ Úc)')),
          ]
        : const [
            DropdownMenuItem(value: 'vi-VN-HoaiMyNeural', child: Text('🎙️ vi-VN-HoaiMyNeural (Hoài My - Nữ EdgeTTS)')),
            DropdownMenuItem(value: 'vi-VN-BanMai', child: Text('🌸 vi-VN-BanMai (Google TTS)')),
            DropdownMenuItem(value: 'vi-VN-NamMinhNeural', child: Text('🎙️ vi-VN-NamMinhNeural (Nam Minh)')),
          ]),
    ];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // ── 1. THUYẾT MINH AI (TTS) ──
        _buildSectionHeader(
          isEnglish ? '1. THUYẾT MINH AI (EDGETTS ENGLISH)' : '1. THUYẾT MINH AI (EDGETTS)',
        ),
        const SizedBox(height: 8),

        _buildDropdownRow(
          label: isEnglish ? 'Giọng Đọc Tiếng Anh (tts.voice):' : 'Giọng Đọc Mặc Định (tts.voice):',
          value: (config.ttsVoice == 'vi' || config.ttsVoice == 'banmai') ? 'vi-VN-BanMai' : config.ttsVoice,
          items: defaultVoiceItems,
          onChanged: (v) => notifier.setField((c) => c.copyWith(ttsVoice: v)),
        ),

        // Speed Factor
        _buildSliderRow('Tốc Độ Đọc (Speed Factor):', config.ttsSpeedFactor, 0.8, 2.0, (v) {
          notifier.setField((c) => c.copyWith(ttsSpeedFactor: double.parse(v.toStringAsFixed(2))));
        }, format: (v) => '${v.toStringAsFixed(2)}x'),

        // Voice-over Delay
        _buildSliderRow('Độ Trễ Giọng Đọc (delay_sec):', config.ttsDelay, 0.0, 0.8, (v) {
          notifier.setField((c) => c.copyWith(ttsDelay: double.parse(v.toStringAsFixed(2))));
        }, format: (v) => '${v.toStringAsFixed(2)}s'),

        _buildToggleRow(
          label: 'Tự Động Đổi Giọng Theo Giới Tính (enable_gender)',
          value: config.enableGenderTts,
          onChanged: (val) => notifier.setField((c) => c.copyWith(enableGenderTts: val)),
        ),

        if (config.enableGenderTts) ...[
          _buildDropdownRow(
            label: 'Giọng Nam:',
            value: config.ttsVoiceMale,
            items: maleVoiceItems,
            onChanged: (v) => notifier.setField((c) => c.copyWith(ttsVoiceMale: v)),
          ),
          _buildDropdownRow(
            label: 'Giọng Nữ:',
            value: (config.ttsVoiceFemale == 'vi' || config.ttsVoiceFemale == 'banmai') ? 'vi-VN-BanMai' : config.ttsVoiceFemale,
            items: femaleVoiceItems,
            onChanged: (v) => notifier.setField((c) => c.copyWith(ttsVoiceFemale: v)),
          ),
        ],

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── 2. BỘ TRỘN ÂM LƯỢNG (AUDIO MIXER) ──
        _buildSectionHeader('2. BỘ TRỘN ÂM LƯỢNG (AUDIO MIXER)'),
        const SizedBox(height: 8),

        _buildVolumeRow('🎙️ Giọng Đọc TTS (tts_voice):', config.audioTtsVoiceVolume, (v) {
          notifier.setField((c) => c.copyWith(audioTtsVoiceVolume: double.parse(v.toStringAsFixed(2))));
        }),
        _buildVolumeRow('🗣️ Giọng Thoại Gốc (original_voice):', config.audioOriginalVoiceVolume, (v) {
          notifier.setField((c) => c.copyWith(audioOriginalVoiceVolume: double.parse(v.toStringAsFixed(2))));
        }),
        _buildVolumeRow('🎵 Nhạc Nền BGM (music):', config.audioMusicVolume, (v) {
          notifier.setField((c) => c.copyWith(audioMusicVolume: double.parse(v.toStringAsFixed(2))));
        }),
        _buildVolumeRow('🍃 Âm Môi Trường (ambient):', config.audioAmbientVolume, (v) {
          notifier.setField((c) => c.copyWith(audioAmbientVolume: double.parse(v.toStringAsFixed(2))));
        }),

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── 3. BỘ LỌC ÂM THANH (FILTERS) ──
        _buildSectionHeader('3. BỘ LỌC & KHỬ NHIỄU ÂM THANH (FILTERS)'),
        const SizedBox(height: 8),

        _buildSliderRow('Độ Lọc Tiếng Ù Spectral Gate (noise_reduction):', config.noiseReductionStrength, 0.0, 1.0, (v) {
          notifier.setField((c) => c.copyWith(noiseReductionStrength: double.parse(v.toStringAsFixed(2))));
        }, format: (v) => '${(v * 100).toInt()}%'),

        _buildSliderRow('Ngưỡng Tách Môi Trường vs Nhạc (ambient_threshold):', config.ambientSplitThreshold, 0.0, 1.0, (v) {
          notifier.setField((c) => c.copyWith(ambientSplitThreshold: double.parse(v.toStringAsFixed(2))));
        }, format: (v) => '${(v * 100).toInt()}%'),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 4: VIDEO & ENGINE (1:1 CONFIG.YAML) ────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildVideoEngineTab(AppConfig config) {
    final notifier = ref.read(configProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // ── 1. CẤU HÌNH XUẤT VIDEO (APP) ──
        _buildSectionHeader('1. CẤU HÌNH XUẤT VIDEO (APP)'),
        const SizedBox(height: 8),

        _buildDropdownRow(
          label: 'Thiết Bị Xử Lý (Device):',
          value: config.device,
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('⚡ auto (Tự Động MPS / CUDA / CPU)')),
            DropdownMenuItem(value: 'mps', child: Text('🍏 mps (Apple Silicon GPU Accelerated)')),
            DropdownMenuItem(value: 'cuda', child: Text('🟢 cuda (NVIDIA GPU)')),
            DropdownMenuItem(value: 'cpu', child: Text('💻 cpu (Xử Lý Thuần CPU)')),
          ],
          onChanged: (v) => notifier.setField((c) => c.copyWith(device: v)),
        ),

        _buildDropdownRow(
          label: 'Độ Nét Video Bitrate (video_bitrate):',
          value: const ['auto', 'crf', '1.5M', '2.5M', '4.0M', '6.0M'].contains(config.videoBitrate)
              ? config.videoBitrate
              : 'auto',
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('⚡ auto (Khuyên dùng - Nhẹ & Nét theo gốc)')),
            DropdownMenuItem(value: 'crf', child: Text('🎯 crf (Nén theo chất lượng - Nhẹ tối đa)')),
            DropdownMenuItem(value: '1.5M', child: Text('📦 1.5M (Dung Lượng Nhẹ)')),
            DropdownMenuItem(value: '2.5M', child: Text('📺 2.5M (Chuẩn Standard)')),
            DropdownMenuItem(value: '4.0M', child: Text('🎬 4.0M (TikTok HD Sắc Nét)')),
            DropdownMenuItem(value: '6.0M', child: Text('💎 6.0M (High Bitrate)')),
          ],
          onChanged: (v) => notifier.setField((c) => c.copyWith(videoBitrate: v)),
        ),

        _buildDropdownRow(
          label: 'Chuẩn Nén Video (video_codec):',
          value: const ['auto', 'hevc', 'h264'].contains(config.videoCodec)
              ? config.videoCodec
              : 'auto',
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('⚡ auto (Tự giữ HEVC/H.264 theo file gốc)')),
            DropdownMenuItem(value: 'hevc', child: Text('💎 hevc (H.265 - Nhẹ hơn ~35-40%)')),
            DropdownMenuItem(value: 'h264', child: Text('🎬 h264 (Tương thích tối đa mọi thiết bị)')),
          ],
          onChanged: (v) => notifier.setField((c) => c.copyWith(videoCodec: v)),
        ),

        Row(
          children: [
            Expanded(
              child: _buildDropdownRow(
                label: 'Ngôn Ngữ Chính (Primary):',
                value: config.targetLang,
                items: const [
                  DropdownMenuItem(value: 'vi', child: Text('🇻🇳 vi (Tiếng Việt)')),
                  DropdownMenuItem(value: 'en', child: Text('🇬🇧 en (Tiếng Anh)')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  notifier.setField((c) {
                    if (v.toLowerCase() == 'en' && c.targetLang.toLowerCase() != 'en') {
                      final newVoice = c.ttsVoice.startsWith('vi-') || c.ttsVoice.startsWith('vi_') || c.ttsVoice == 'banmai' || c.ttsVoice == 'vi'
                          ? 'en-US-JennyNeural'
                          : c.ttsVoice;
                      final newMale = c.ttsVoiceMale.startsWith('vi-') || c.ttsVoiceMale.startsWith('vi_')
                          ? 'en-US-GuyNeural'
                          : c.ttsVoiceMale;
                      final newFemale = c.ttsVoiceFemale.startsWith('vi-') || c.ttsVoiceFemale.startsWith('vi_')
                          ? 'en-US-JennyNeural'
                          : c.ttsVoiceFemale;
                      return c.copyWith(
                        targetLang: v,
                        ttsVoice: newVoice,
                        ttsVoiceMale: newMale,
                        ttsVoiceFemale: newFemale,
                      );
                    } else if (v.toLowerCase() == 'vi' && c.targetLang.toLowerCase() != 'vi') {
                      final newVoice = c.ttsVoice.startsWith('en-')
                          ? 'vi-VN-HoaiMyNeural'
                          : c.ttsVoice;
                      final newMale = c.ttsVoiceMale.startsWith('en-')
                          ? 'vi-VN-NamMinhNeural'
                          : c.ttsVoiceMale;
                      final newFemale = c.ttsVoiceFemale.startsWith('en-')
                          ? 'vi-VN-HoaiMyNeural'
                          : c.ttsVoiceFemale;
                      return c.copyWith(
                        targetLang: v,
                        ttsVoice: newVoice,
                        ttsVoiceMale: newMale,
                        ttsVoiceFemale: newFemale,
                      );
                    }
                    return c.copyWith(targetLang: v);
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDropdownRow(
                label: 'Ngôn Ngữ Phụ (Song Ngữ):',
                value: config.secondaryLang,
                items: _getSecondaryLangItems(config.secondaryLang),
                onChanged: (v) => notifier.setField((c) => c.copyWith(secondaryLang: v ?? '')),
              ),
            ),
          ],
        ),

        _buildToggleRow(
          label: 'Chế Độ Dịch Sub Hình Ảnh Siêu Tốc (ocr_only)',
          subtitle: 'Bỏ qua Whisper & Demucs (~0s), giữ 100% âm thanh gốc',
          value: config.ocrOnly,
          onChanged: (val) => notifier.setField((c) => c.copyWith(ocrOnly: val)),
        ),

        _buildDropdownRow(
          label: 'Làm Mát CPU Khi Dịch Hàng Loạt (batch_cooldown):',
          value: const ['auto', '0', '2', '5', '8', '10', '15', '30'].contains(config.batchCooldownSec)
              ? config.batchCooldownSec
              : 'auto',
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('❄️ auto (Thông Minh: Sub 2s, Voice 5s, Dài 8s)')),
            DropdownMenuItem(value: '0', child: Text('⚡ 0s (Tối Đa Tốc Độ - Không Chờ)')),
            DropdownMenuItem(value: '2', child: Text('⏱️ 2s (Rất Nhanh)')),
            DropdownMenuItem(value: '5', child: Text('🧊 5s (Cân Bằng - Khuyên Dùng)')),
            DropdownMenuItem(value: '8', child: Text('🍃 8s (Làm Mát Sâu)')),
            DropdownMenuItem(value: '10', child: Text('🧘 10s (Êm Ái Cho Máy)')),
            DropdownMenuItem(value: '15', child: Text('🏖️ 15s (Chống Nóng MacBook Air)')),
            DropdownMenuItem(value: '30', child: Text('💤 30s (Nghỉ Dài Cày Đêm)')),
          ],
          onChanged: (v) => notifier.setField((c) => c.copyWith(batchCooldownSec: v)),
        ),

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── 2. NHẬN DIỆN GIỌNG NÓI (WHISPER ASR) ──
        _buildSectionHeader('2. NHẬN DIỆN GIỌNG NÓI (WHISPER ASR)'),
        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: _buildDropdownRow(
                label: 'ASR Engine:',
                value: config.asrEngine,
                items: [
                  if (!Platform.isWindows &&
                      (isAppleSilicon || config.asrEngine == 'mlx-whisper'))
                    const DropdownMenuItem(value: 'mlx-whisper', child: Text('mlx-whisper (Apple M-Chip)')),
                  const DropdownMenuItem(value: 'whisper', child: Text('whisper (OpenAI Standard)')),
                  const DropdownMenuItem(value: 'sensevoice', child: Text('sensevoice (Fast Multi-Lang)')),
                ],
                onChanged: (v) => notifier.setField((c) => c.copyWith(asrEngine: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDropdownRow(
                label: 'ASR Model:',
                value: config.asrModel,
                items: const [
                  DropdownMenuItem(value: 'auto', child: Text('auto (Khuyên Dùng)')),
                  DropdownMenuItem(value: 'large-v3-turbo', child: Text('large-v3-turbo (Siêu Tốc)')),
                  DropdownMenuItem(value: 'large-v3', child: Text('large-v3 (Chính Xác)')),
                ],
                onChanged: (v) => notifier.setField((c) => c.copyWith(asrModel: v)),
              ),
            ),
          ],
        ),

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── 3. DỊCH THUẬT AI (TRANSLATOR LLM) ──
        _buildSectionHeader('3. DỊCH THUẬT AI (TRANSLATOR LLM)'),
        const SizedBox(height: 8),

        _buildDropdownRow(
          label: 'AI Translator Provider (type):',
          value: config.translatorType,
          items: const [
            DropdownMenuItem(value: 'ollama', child: Text('🦙 Ollama Local / Cloud')),
            DropdownMenuItem(value: 'openai', child: Text('⚡ OpenAI (GPT-4o, GPT-4o-mini)')),
            DropdownMenuItem(value: 'gemini', child: Text('✨ Google Gemini')),
            DropdownMenuItem(value: 'groq', child: Text('🚀 Groq Cloud LPU')),
            DropdownMenuItem(value: 'deepseek', child: Text('🐋 DeepSeek API')),
            DropdownMenuItem(value: 'openrouter', child: Text('🌐 OpenRouter API')),
            DropdownMenuItem(value: 'custom', child: Text('🔧 Custom Base URL')),
          ],
          onChanged: (v) {
            if (v == null) return;
            var defaultBaseUrl = config.translatorBaseUrl;
            var defaultModel = config.translatorModel;
            if (v == 'ollama') {
              defaultBaseUrl = 'http://localhost:11434';
              defaultModel = 'gemma4:31b-cloud';
            } else if (v == 'deepseek') {
              defaultBaseUrl = 'https://api.deepseek.com/v1';
              defaultModel = 'deepseek-chat';
            } else if (v == 'groq') {
              defaultBaseUrl = 'https://api.groq.com/openai/v1';
              defaultModel = 'llama-3.3-70b-versatile';
            } else if (v == 'openrouter') {
              defaultBaseUrl = 'https://openrouter.ai/api/v1';
              defaultModel = 'qwen/qwen-2.5-72b-instruct';
            } else if (v == 'gemini') {
              defaultBaseUrl = 'https://generativelanguage.googleapis.com/v1beta/openai';
              defaultModel = 'gemini-3.1-flash-lite';
            } else if (v == 'openai') {
              defaultBaseUrl = 'https://api.openai.com/v1';
              defaultModel = 'gpt-4o-mini';
            }
            notifier.setField((c) => c.copyWith(
              translatorType: v,
              translatorBaseUrl: defaultBaseUrl,
              translatorModel: defaultModel,
            ));
          },
        ),

        _buildTextFormInput(
          label: 'Tên Model AI (translator.model):',
          hint: 'gemma4:31b-cloud',
          value: config.translatorModel,
          onChanged: (v) => notifier.setField((c) => c.copyWith(translatorModel: v)),
        ),
        const SizedBox(height: 6),

        _buildTextFormInput(
          label: 'Base URL:',
          hint: 'http://localhost:11434',
          value: config.translatorBaseUrl,
          onChanged: (v) => notifier.setField((c) => c.copyWith(translatorBaseUrl: v)),
        ),
        const SizedBox(height: 6),

        // API Key with eye toggle
        AppPasswordField(
          label: 'API Key / Authorization Token:',
          value: config.translatorApiKey,
          onChanged: (v) => notifier.setField((c) => c.copyWith(translatorApiKey: v)),
        ),
        const SizedBox(height: 6),

        // Pronoun Mode Settings
        _buildDropdownRow(
          label: 'Quy Chuẩn Xưng Hô (pronoun_mode):',
          value: ['dynamic', 'couple', 'family_parent_child', 'friends', 'formal', 'custom'].contains(config.pronounMode)
              ? config.pronounMode
              : 'dynamic',
          items: const [
            DropdownMenuItem(value: 'dynamic', child: Text('🎭 Tự động theo phân cảnh (Đa nhân vật / Phim)')),
            DropdownMenuItem(value: 'couple', child: Text('💑 Cặp đôi tình cảm (Nam: Anh - Nữ: Em)')),
            DropdownMenuItem(value: 'family_parent_child', child: Text('👨‍👩‍👧 Gia đình (Bố/Mẹ - Con)')),
            DropdownMenuItem(value: 'friends', child: Text('👥 Bạn bè thân thiết (Mình - Cậu / Bạn)')),
            DropdownMenuItem(value: 'formal', child: Text('💼 Trang trọng / Thuyết minh (Tôi - Quý vị/Anh/Chị)')),
            DropdownMenuItem(value: 'custom', child: Text('✍️ Tùy chỉnh quy tắc riêng (Custom)')),
          ],
          onChanged: (v) {
            if (v != null) notifier.setField((c) => c.copyWith(pronounMode: v));
          },
        ),
        if (config.pronounMode == 'custom') ...[
          const SizedBox(height: 6),
          _buildTextFormInput(
            label: 'Prompt Quy Tắc Xưng Hô Tùy Chỉnh:',
            hint: 'Ví dụ: Sếp xưng tôi - gọi cậu, nhân viên xưng em - gọi sếp...',
            value: config.customPronounPrompt,
            onChanged: (v) => notifier.setField((c) => c.copyWith(customPronounPrompt: v)),
          ),
        ],

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── 4. NHẬN DIỆN CHỮ SUB CŨ (OCR ENGINE) ──
        _buildSectionHeader('4. NHẬN DIỆN CHỮ SUB CŨ (OCR ENGINE)'),
        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: _buildDropdownRow(
                label: 'OCR Engine:',
                value: config.ocrEngine,
                items: [
                  if (!Platform.isWindows || config.ocrEngine == 'apple_vision')
                    const DropdownMenuItem(value: 'apple_vision', child: Text('Apple Vision (macOS Native)')),
                  const DropdownMenuItem(value: 'rapid_ocr', child: Text('RapidOCR (ONNX Runtime)')),
                  const DropdownMenuItem(value: 'paddle_ocr', child: Text('PaddleOCR (Python)')),
                ],
                onChanged: (v) => notifier.setField((c) => c.copyWith(ocrEngine: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDropdownRow(
                label: 'Chế Độ OCR (mode):',
                value: config.ocrMode,
                items: const [
                  DropdownMenuItem(value: 'region', child: Text('region (Quét Dải Sub Cũ)')),
                  DropdownMenuItem(value: 'smart', child: Text('smart (Tự Động Thông Minh)')),
                  DropdownMenuItem(value: 'keyframe', child: Text('keyframe (Khung Hình Khóa)')),
                ],
                onChanged: (v) => notifier.setField((c) => c.copyWith(ocrMode: v)),
              ),
            ),
          ],
        ),

        Row(
          children: [
            Expanded(
              child: _buildTextFormInput(
                label: 'Quét Thử Nghiệm Từ (s):',
                hint: '5.0',
                value: config.detectStartSec.toString(),
                onChanged: (v) => notifier.setField((c) => c.copyWith(detectStartSec: double.tryParse(v) ?? 5.0)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTextFormInput(
                label: 'Thời Lượng Thử Nghiệm (s):',
                hint: '10.0',
                value: config.detectDurationSec.toString(),
                onChanged: (v) => notifier.setField((c) => c.copyWith(detectDurationSec: double.tryParse(v) ?? 10.0)),
              ),
            ),
          ],
        ),

        Divider(color: context.colors.border, height: AppSpace.xl),

        // ── 5. ĐA LUỒNG & TÀI NGUYÊN (HARDWARE CONCURRENCY) ──
        _buildSectionHeader('5. ĐA LUỒNG & TÀI NGUYÊN (HARDWARE CONCURRENCY)'),
        const SizedBox(height: AppSpace.sm),

        // Hardware Chip Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            color: context.colors.inset,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: context.colors.border, width: 1),
          ),
          child: Row(
            children: [
              Icon(Icons.memory_outlined, color: context.colors.accentText, size: 16),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thiết bị: ${Platform.isMacOS ? "Apple Silicon (macOS)" : Platform.operatingSystem} • ${Platform.numberOfProcessors} CPU Cores',
                      style: context.text.bodyStrong,
                    ),
                    const SizedBox(height: AppSpace.xxs),
                    Text(
                      'Mặc định auto sẽ chọn mức trung bình chẵn (${((Platform.numberOfProcessors ~/ 2).isEven ? (Platform.numberOfProcessors ~/ 2) : (Platform.numberOfProcessors ~/ 2) - 1).clamp(2, 32)} luồng) để cân bằng tốc độ, giữ máy êm mát.',
                      style: context.text.label.copyWith(color: context.colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        _buildWorkerDropdownInspector(
          label: 'Số Luồng Xử Lý Toàn Cục (app.num_workers):',
          value: config.numWorkers,
          onChanged: (v) {
            if (v != null) notifier.setField((c) => c.copyWith(numWorkers: v, ocrNumWorkers: v, ttsNumWorkers: v));
          },
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 6: LONG VIDEO (XỬ LÝ VIDEO DÀI) ────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildLongVideoTab(AppConfig config) {
    final notifier = ref.read(configProvider.notifier);
    final c = context.colors;
    final t = context.text;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        _buildSectionHeader('1. CHẾ ĐỘ PHÂN ĐOẠN VIDEO DÀI'),
        const SizedBox(height: AppSpace.sm),

        _buildToggleRow(
          label: 'Bật Chế Độ Xử Lý Video Dài (long_video.enabled)',
          subtitle: 'Tự động cắt video thành các đoạn ngắn và dịch tuần tự (mặc định tắt)',
          value: config.longVideoEnabled,
          onChanged: (val) => notifier.setField((c) => c.copyWith(longVideoEnabled: val)),
        ),

        const SizedBox(height: AppSpace.md),
        _buildSectionHeader('2. THỜI LƯỢNG PHÂN ĐOẠN (TARGET DURATION)'),
        const SizedBox(height: AppSpace.sm),

        _buildSliderRow(
          'Thời Lượng Mỗi Đoạn Cắt:',
          config.longVideoChunkDurationMin,
          1.0,
          10.0,
          (v) {
            final stepped = (v * 2).round() / 2;
            notifier.setField((c) => c.copyWith(longVideoChunkDurationMin: stepped));
          },
          format: (v) => '${v.toStringAsFixed(1)} phút (~${(v * 60).toInt()}s)',
        ),

        const SizedBox(height: AppSpace.md),
        Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline, color: c.accentText, size: 16),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    'Quy Chuẩn Luồng Xử Lý Video Dài:',
                    style: t.bodyStrong,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                '• Thuật toán cắt Frame-Accurate VideoToolbox: Cắt chuẩn xác 100% đến từng mili-giây, không bị lệch do Keyframe.\n'
                '• Lưu các đoạn con vào folder "cut/": Giữ nguyên 100% video gốc trong "src/".\n'
                '• Tự động chọn checkbox & Dịch tuần tự: Chống tràn RAM và rớt mạng khi xử lý video dung lượng lớn.\n'
                '• Tự động ghép nối Concat vào "output/": Giữ lại cả các clip con đã dịch để đăng Shorts/Reels/TikTok.',
                style: t.label.copyWith(color: c.textSecondary, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── HELPER UI BUILDERS ────────────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  // ── Compact region display + Gizmo button ──
  Widget _buildRegionEditRow({
    required String label,
    required List<double>? region,
    required FrameLayerType layerType,
    VoidCallback? onReset,
    ValueChanged<List<double>>? onRegionChanged,
    String nullLabel = 'Tự động (Auto)',
  }) {
    final notifier = ref.read(configProvider.notifier);
    final callback = onRegionChanged ??
        (newRegion) {
          switch (layerType) {
            case FrameLayerType.inpaint:
              notifier.setField((c) => c.copyWith(inpaintRegion: newRegion));
              break;
            case FrameLayerType.primarySub:
              notifier.setField((c) => c.copyWith(subtitleRegion: newRegion));
              break;
            case FrameLayerType.secondarySub:
              notifier.setField(
                  (c) => c.copyWith(subtitleSecondaryRegion: newRegion));
              break;
            case FrameLayerType.watermark:
              notifier.setField((c) => c.copyWith(watermarkRegion: newRegion));
              break;
          }
        };

    return LayerRegionEditRow(
      label: label,
      region: region,
      layerType: layerType,
      onReset: onReset,
      onRegionChanged: callback,
      nullLabel: nullLabel,
    );
  }

  Widget _buildSectionHeader(String title, {Widget? trailing}) {
    return AppSectionHeader(title: title, trailing: trailing);
  }

  Widget _buildToggleRow({
    required String label,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    Color? activeColor,
  }) {
    if (activeColor == null) {
      return AppToggleRow(
        label: label,
        subtitle: subtitle != null && subtitle.isNotEmpty ? subtitle : null,
        value: value,
        onChanged: onChanged,
      );
    }
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: t.body.copyWith(fontWeight: FontWeight.w500),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.xxs),
                  Text(
                    subtitle,
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.md),
          CompactSwitch(
            value: value,
            onChanged: onChanged,
            activeColor: activeColor,
          ),
        ],
      ),
    );
  }

  List<DropdownMenuItem<String>> _getSecondaryLangItems(String currentVal) {
    const standard = [
      DropdownMenuItem(value: '', child: Text('(Không - Chỉ Đơn Ngữ)')),
      DropdownMenuItem(value: 'vi', child: Text('🇻🇳 vi (Tiếng Việt)')),
      DropdownMenuItem(value: 'en', child: Text('🇬🇧 en (Tiếng Anh)')),
      DropdownMenuItem(value: 'zh', child: Text('🇨🇳 zh (Tiếng Trung)')),
      DropdownMenuItem(value: 'ja', child: Text('🇯🇵 ja (Tiếng Nhật)')),
      DropdownMenuItem(value: 'ko', child: Text('🇰🇷 ko (Tiếng Hàn)')),
      DropdownMenuItem(value: 'fr', child: Text('🇫🇷 fr (Tiếng Pháp)')),
      DropdownMenuItem(value: 'es', child: Text('🇪🇸 es (Tiếng Tây Ban Nha)')),
    ];
    if (currentVal.isNotEmpty && !standard.any((item) => item.value == currentVal)) {
      return [
        ...standard,
        DropdownMenuItem(value: currentVal, child: Text('🌐 $currentVal')),
      ];
    }
    return standard;
  }

  Widget _buildDropdownRow({
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    final validValue = items.any((e) => e.value == value)
        ? value
        : (items.isNotEmpty ? items.first.value! : '');
    return AppDropdown<String>(
      label: label,
      value: validValue,
      items: items,
      onChanged: onChanged,
    );
  }

  Widget _buildWorkerDropdownInspector({
    required String label,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    final totalCores = Platform.numberOfProcessors;
    final rawHalf = totalCores ~/ 2;
    final autoCores = (rawHalf.isEven ? rawHalf : rawHalf - 1).clamp(2, 32);

    final options = <String>['auto'];
    final coreSteps = [2, 4, 6, 8, 10, 12, 16, 20, 24, 32];
    for (final c in coreSteps) {
      if (c <= totalCores && !options.contains(c.toString())) {
        options.add(c.toString());
      }
    }
    if (!options.contains(totalCores.toString()) && totalCores.isEven) {
      options.add(totalCores.toString());
    }
    if (value.isNotEmpty && !options.contains(value)) {
      options.add(value);
    }

    String getOptionLabel(String opt) {
      if (opt == 'auto') {
        return 'Tự động ($autoCores luồng)';
      }
      if (opt == totalCores.toString()) {
        return '$opt luồng (Tối đa)';
      }
      return '$opt luồng';
    }

    return _buildDropdownRow(
      label: label,
      value: options.contains(value) ? value : 'auto',
      items: options.map((opt) {
        return DropdownMenuItem<String>(
          value: opt,
          child: Text(getOptionLabel(opt), overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildTextFormInput({
    required String label,
    required String hint,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return AppTextField(
      key: ValueKey(label),
      label: label,
      hint: hint,
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _buildSliderRow(String label, double val, double min, double max, Function(double) onChanged, {String Function(double)? format}) {
    return AppSliderRow(
      label: label,
      value: val,
      min: min,
      max: max,
      onChanged: onChanged,
      formatValue: format,
    );
  }

  Widget _buildVolumeRow(String label, double val, Function(double) onChanged) {
    return AppSliderRow(
      label: label,
      value: val,
      min: 0.0,
      max: 1.0,
      onChanged: onChanged,
      formatValue: (v) => '${(v * 100).toInt()}%',
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// ── SUBTITLE INLINE TEXT EDITOR WITH PERSISTENT CURSOR POSITION ──────────
// ═══════════════════════════════════════════════════════════════════════════
class _SubtitleInlineEditor extends StatefulWidget {
  final String text;
  final TextStyle style;
  final InputDecoration decoration;
  final ValueChanged<String> onChanged;

  const _SubtitleInlineEditor({
    super.key,
    required this.text,
    required this.style,
    required this.decoration,
    required this.onChanged,
  });

  @override
  State<_SubtitleInlineEditor> createState() => _SubtitleInlineEditorState();
}

class _SubtitleInlineEditorState extends State<_SubtitleInlineEditor> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.text);
  }

  @override
  void didUpdateWidget(covariant _SubtitleInlineEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text && _controller.text != widget.text) {
      final oldSel = _controller.selection;
      _controller.text = widget.text;
      if (oldSel.start <= widget.text.length && oldSel.end <= widget.text.length) {
        _controller.selection = oldSel;
      } else {
        _controller.selection = TextSelection.collapsed(offset: widget.text.length);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField( // ui-exempt: inline subtitle text editor
      controller: _controller,
      cursorColor: context.colors.accent,
      style: widget.style,
      decoration: widget.decoration,
      onChanged: widget.onChanged,
    );
  }
}


