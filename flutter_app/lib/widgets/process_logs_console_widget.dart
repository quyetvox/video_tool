import 'package:flutter/material.dart';
import '../core/app_colors.dart';
import '../models/job_info.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class ProcessLogsConsoleWidget extends StatefulWidget {
  final List<LogEntry> logs;
  final bool isProcessRunning;
  final VoidCallback onClearLogs;
  final VoidCallback onStopProcess;

  const ProcessLogsConsoleWidget({
    super.key,
    required this.logs,
    required this.isProcessRunning,
    required this.onClearLogs,
    required this.onStopProcess,
  });

  @override
  State<ProcessLogsConsoleWidget> createState() => _ProcessLogsConsoleWidgetState();
}

class _ProcessLogsConsoleWidgetState extends State<ProcessLogsConsoleWidget> {
  String _levelFilter = 'all'; // 'all' | 'info' | 'success' | 'error'
  final ScrollController _scrollController = ScrollController();
  final bool _autoScroll = true;

  @override
  void didUpdateWidget(covariant ProcessLogsConsoleWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_autoScroll && widget.logs.length != oldWidget.logs.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final filteredLogs = widget.logs.where((log) {
      if (_levelFilter == 'all') return true;
      if (_levelFilter == 'error') return log.isError;
      if (_levelFilter == 'success') return log.isSuccess;
      if (_levelFilter == 'warning') {
        final lower = log.text.toLowerCase();
        return log.type == 'system-warning' || lower.contains('warning') || lower.contains('cảnh báo');
      }
      if (_levelFilter == 'info') {
        final lower = log.text.toLowerCase();
        final isWarning = log.type == 'system-warning' || lower.contains('warning') || lower.contains('cảnh báo');
        return !log.isError && !log.isSuccess && !isWarning;
      }
      return true;
    }).toList();

    return Container(
      color: c.inset,
      child: Column(
        children: [
          // Header Bar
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
                const SizedBox(width: AppSpace.xs),
                Text(
                  'ENGINE CONSOLE',
                  style: t.label.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                if (widget.isProcessRunning)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.warning.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.warning.tint(0.28)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 8,
                          height: 8,
                          child: CircularProgressIndicator(strokeWidth: 1.5, color: c.warning),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Text('RUNNING', style: t.caption.copyWith(color: c.warning, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),

                const Spacer(),

                // Level Filter
                SizedBox(
                  width: 132,
                  child: AppDropdown<String>(
                    height: AppSize.control,
                    value: _levelFilter,
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All Levels')),
                      DropdownMenuItem(value: 'info', child: Text('INFO only')),
                      DropdownMenuItem(value: 'success', child: Text('SUCCESS only')),
                      DropdownMenuItem(value: 'warning', child: Text('WARNING only')),
                      DropdownMenuItem(value: 'error', child: Text('ERROR only')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _levelFilter = v);
                    },
                  ),
                ),

                // Stop Button (Only visible when process is active)
                if (widget.isProcessRunning) ...[
                  const SizedBox(width: AppSpace.xs),
                  AppButton.danger(
                    label: 'Stop',
                    icon: Icons.stop_circle_outlined,
                    height: AppSize.control,
                    fontSize: 11,
                    onPressed: widget.onStopProcess,
                  ),
                ],
                const SizedBox(width: AppSpace.xs),

                // Clear Button
                IconButton(
                  icon: Icon(Icons.delete_outline, size: 14, color: c.textSecondary),
                  tooltip: 'Xóa log',
                  onPressed: widget.onClearLogs,
                ),
              ],
            ),
          ),

          // Monospace Logs Output
          Expanded(
            child: filteredLogs.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.terminal_outlined, size: 20, color: c.textMuted),
                        const SizedBox(height: AppSpace.xs),
                        Text('Chưa có logs tiến trình nào', style: t.label.copyWith(color: c.textMuted)),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(AppSpace.sm),
                    itemCount: filteredLogs.length,
                    itemBuilder: (ctx, idx) {
                      final log = filteredLogs[idx];
                      final textColor = AppColors.resolveLogColor(
                        log.text,
                        type: log.type,
                        isError: log.isError,
                        isSuccess: log.isSuccess,
                        palette: c,
                      );

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: SelectableText.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '[${log.timeStr}] ',
                                style: t.mono(size: 11, color: c.logTimestamp),
                              ),
                              TextSpan(
                                text: log.message,
                                style: t.mono(size: 11, color: textColor, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
