import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_colors.dart';
import '../core/providers.dart';
import '../core/python_bridge.dart';
import '../models/job_info.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_input_fields.dart';

class LogConsoleWidget extends ConsumerStatefulWidget {
  final String? jobId;
  final double? height;
  final bool isCollapsible;
  final VoidCallback? onClose;

  const LogConsoleWidget({
    super.key,
    this.jobId,
    this.height,
    this.isCollapsible = false,
    this.onClose,
  });

  @override
  ConsumerState<LogConsoleWidget> createState() => _LogConsoleWidgetState();
}

class _LogConsoleWidgetState extends ConsumerState<LogConsoleWidget> {
  final ScrollController _scrollController = ScrollController();
  final List<LogEntry> _logs = [];
  bool _autoScroll = true;
  String _searchFilter = '';

  @override
  void initState() {
    super.initState();
    // Load initial buffered logs
    final initial = PythonBridge.getBufferedLogs(widget.jobId ?? 'global');
    _logs.addAll(initial);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_autoScroll || !_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Color _getLogColor(LogEntry log, AppThemeColors c) {
    return AppColors.resolveLogColor(
      log.text,
      type: log.type,
      isError: log.isError,
      isSuccess: log.isSuccess,
      palette: c,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Listen to log stream
    ref.listen<AsyncValue<LogEntry>>(
      widget.jobId != null ? jobLogsStreamProvider(widget.jobId!) : globalLogsStreamProvider,
      (previous, next) {
        next.whenData((entry) {
          setState(() {
            _logs.add(entry);
            if (_logs.length > PythonBridge.maxBufferLines) {
              _logs.removeAt(0);
            }
          });
          _scrollToBottom();
        });
      },
    );

    final filteredLogs = _searchFilter.isEmpty
        ? _logs
        : _logs.where((l) => l.text.toLowerCase().contains(_searchFilter.toLowerCase())).toList();

    final c = context.colors;
    final t = context.text;

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: c.inset,
        border: Border(
          top: BorderSide(
            color: c.border,
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          // Toolbar
          Container(
            height: AppSize.bar,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                Icon(Icons.terminal_outlined, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.sm),
                Text(
                  widget.jobId != null ? 'Log tiến trình [${widget.jobId}]' : 'System Console Logs',
                  style: t.label.copyWith(color: c.text),
                ),
                const SizedBox(width: AppSpace.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.inset,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: Text(
                    '${filteredLogs.length} dòng',
                    style: t.caption.copyWith(color: c.textMuted),
                  ),
                ),
                const Spacer(),

                // Search Filter
                AppSearchField(
                  width: 160,
                  height: AppSize.control,
                  hint: 'Tìm kiếm log...',
                  onChanged: (val) => setState(() => _searchFilter = val),
                ),
                const SizedBox(width: AppSpace.xs),

                // Auto Scroll Toggle
                IconButton(
                  tooltip: _autoScroll ? 'Tự cuộn: BẬT' : 'Tự cuộn: TẮT',
                  icon: Icon(
                    _autoScroll ? Icons.arrow_downward_outlined : Icons.pause_outlined,
                    size: 16,
                    color: _autoScroll ? c.accentText : c.textMuted,
                  ),
                  onPressed: () {
                    setState(() => _autoScroll = !_autoScroll);
                    if (_autoScroll) _scrollToBottom();
                  },
                ),

                // Copy All
                IconButton(
                  tooltip: 'Sao chép toàn bộ log',
                  icon: Icon(Icons.copy_outlined, size: 16, color: c.textSecondary),
                  onPressed: () {
                    final allText = filteredLogs.map((l) => '[${l.time}] ${l.text}').join('\n');
                    Clipboard.setData(ClipboardData(text: allText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã sao chép log vào Clipboard'), duration: Duration(seconds: 1)),
                    );
                  },
                ),

                // Clear
                IconButton(
                  tooltip: 'Xóa màn hình log',
                  icon: Icon(Icons.delete_sweep_outlined, size: 16, color: c.textSecondary),
                  onPressed: () => setState(() => _logs.clear()),
                ),

                if (widget.onClose != null)
                  IconButton(
                    tooltip: 'Đóng',
                    icon: Icon(Icons.close_outlined, size: 16, color: c.textSecondary),
                    onPressed: widget.onClose,
                  ),
              ],
            ),
          ),

          // Log Lines List
          Expanded(
            child: filteredLogs.isEmpty
                ? Center(
                    child: Text(
                      'Chưa có log đầu ra...',
                      style: t.label.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
                    ),
                  )
                : SelectionArea(
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
                      itemCount: filteredLogs.length,
                      itemBuilder: (context, index) {
                        final log = filteredLogs[index];
                        final color = _getLogColor(log, c);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '[${log.time}] ',
                                style: t.mono(size: 11, color: c.logTimestamp),
                              ),
                              Expanded(
                                child: Text(
                                  log.text,
                                  style: t.mono(size: 11, color: color, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
