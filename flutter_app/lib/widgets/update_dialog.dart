import 'dart:io';
import 'package:flutter/material.dart';
import '../core/app_constants.dart';
import '../core/app_update_service.dart';
import '../core/engine_update_service.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const UpdateDialog(),
    );
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isChecking = false;

  // Core Engine Info
  ActiveEngineInfo? _coreInfo;
  EngineUpdateInfo? _coreUpdate;
  bool _isApplyingCore = false;
  double _coreProgress = 0.0;
  String _coreStatus = '';

  // App GUI Info
  AppUpdateRelease? _appUpdate;
  bool _isDownloadingApp = false;
  double _appProgress = 0.0;
  String _appStatus = '';

  @override
  void initState() {
    super.initState();
    _checkAllUpdates();
  }

  Future<void> _checkAllUpdates() async {
    setState(() {
      _isChecking = true;
      _coreStatus = 'Đang kiểm tra bản vá lõi...';
      _appStatus = 'Đang kiểm tra bản phát hành Sub-Video...';
    });

    try {
      final coreInfo = await EngineUpdateService.getActiveEngineInfo();
      _coreInfo = coreInfo;

      // Check Core update
      final coreUpdate = await EngineUpdateService.checkUpdate();
      _coreUpdate = coreUpdate;
      _coreStatus = coreUpdate != null
          ? '✨ Có bản vá lõi mới: ${coreUpdate.version}'
          : '✅ Lõi xử lý đang ở phiên bản mới nhất.';
    } catch (e) {
      _coreStatus = 'Không thể kiểm tra lõi: $e';
    }

    try {
      // Check App update
      final appUpdate = await AppUpdateService.checkAppUpdate();
      _appUpdate = appUpdate;
      _appStatus = appUpdate != null
          ? '🚀 Đã có bản phát hành mới: ${appUpdate.tagName}'
          : '✅ Ứng dụng Desktop đang ở phiên bản mới nhất.';
    } catch (e) {
      _appStatus = 'Không thể kiểm tra ứng dụng: $e';
    }

    if (mounted) {
      setState(() {
        _isChecking = false;
      });
    }
  }

  Future<void> _applyCorePatch() async {
    if (_coreUpdate == null) return;

    setState(() {
      _isApplyingCore = true;
      _coreProgress = 0.1;
      _coreStatus = 'Đang tải bản vá lõi...';
    });

    try {
      await EngineUpdateService.applyPatch(
        _coreUpdate!,
        onProgress: (p, s) {
          if (mounted) {
            setState(() {
              _coreProgress = p;
              _coreStatus = s;
            });
          }
        },
      );

      final updatedInfo = await EngineUpdateService.getActiveEngineInfo();
      if (mounted) {
        setState(() {
          _coreInfo = updatedInfo;
          _isApplyingCore = false;
          _coreUpdate = null;
          _coreStatus = '🎉 Đã nâng cấp Lõi lên ${_coreInfo?.version} thành công!';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isApplyingCore = false;
          _coreStatus = '❌ Cập nhật lõi thất bại: $e';
        });
      }
    }
  }

  Future<void> _downloadAndInstallApp() async {
    if (_appUpdate == null) return;

    setState(() {
      _isDownloadingApp = true;
      _appProgress = 0.05;
      _appStatus = 'Bắt đầu tải bản cài đặt...';
    });

    try {
      await AppUpdateService.downloadAndInstallUpdate(
        _appUpdate!,
        onProgress: (p, s) {
          if (mounted) {
            setState(() {
              _appProgress = p;
              _appStatus = s;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isDownloadingApp = false;
          _appStatus = Platform.isWindows
              ? '🎉 Đang khởi chạy bộ cài đặt tự động...'
              : '🎉 Đã mở tệp DMG cài đặt!';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloadingApp = false;
          _appStatus = '❌ Lỗi tải bản cập nhật: $e';
        });
      }
    }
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
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xl, vertical: AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.info.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(Icons.system_update_alt_outlined, color: c.info, size: 20),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Trung Tâm Cập Nhật Sub-Video AI',
                          style: t.heading.copyWith(color: c.text),
                        ),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          'Quản lý phiên bản Lõi Video Engine và Ứng dụng Desktop',
                          style: t.body.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (_isChecking)
                    SizedBox(
                      width: AppSize.compact,
                      height: AppSize.compact,
                      child: Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.info),
                        ),
                      ),
                    )
                  else
                    AppIconButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Kiểm tra lại',
                      onPressed: _checkAllUpdates,
                    ),
                  const SizedBox(width: AppSpace.xs),
                  AppIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              const AppDivider(),
              const SizedBox(height: AppSpace.lg),

              // ── CARD 1: CORE ENGINE UPDATE ───────────────────────────────
              _buildSectionCard(
                context,
                icon: Icons.memory_outlined,
                iconColor: c.success,
                title: '1. Lõi Xử Lý Video (Core Engine)',
                currentLabel: 'Bản vá hiện tại:',
                currentValue: _coreInfo?.version ?? 'Đang tải...',
                hasUpdate: _coreUpdate != null,
                updateVersion: _coreUpdate?.version,
                updateSize: 'Bản vá siêu nhẹ (~1MB)',
                statusMessage: _coreStatus,
                isProcessing: _isApplyingCore,
                progress: _coreProgress,
                actionButtonText: 'Nạp Bản Vá Core Ngay',
                onAction: _applyCorePatch,
              ),

              const SizedBox(height: AppSpace.md),

              // ── CARD 2: APP GUI DESKTOP UPDATE ──────────────────────────
              _buildSectionCard(
                context,
                icon: Icons.desktop_windows_outlined,
                iconColor: c.info,
                title: '2. Ứng Dụng Desktop',
                currentLabel: 'Phiên bản hiện tại:',
                currentValue: AppConstants.appVersion,
                hasUpdate: _appUpdate != null,
                updateVersion: _appUpdate?.tagName,
                updateSize: _appUpdate?.assetName != null ? '${_appUpdate!.assetName}' : null,
                statusMessage: _appStatus,
                isProcessing: _isDownloadingApp,
                progress: _appProgress,
                actionButtonText: Platform.isWindows
                    ? 'Tải & Cài Đặt Tự Động (.exe)'
                    : 'Tải Bản Cập Nhật (.dmg)',
                onAction: _downloadAndInstallApp,
              ),

              const SizedBox(height: AppSpace.lg),
              Align(
                alignment: Alignment.centerRight,
                child: AppButton.ghost(
                  label: 'Đóng',
                  height: AppSize.form,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String currentLabel,
    required String currentValue,
    required bool hasUpdate,
    required String? updateVersion,
    String? updateSize,
    required String statusMessage,
    required bool isProcessing,
    required double progress,
    required String actionButtonText,
    required VoidCallback onAction,
  }) {
    final c = context.colors;
    final t = context.text;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: hasUpdate ? iconColor.tint(.4) : c.border,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: AppSpace.sm),
              Text(
                title,
                style: t.subtitle.copyWith(color: c.text),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: AppSpace.xxs,
                ),
                decoration: BoxDecoration(
                  color: c.inset,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.border, width: 1),
                ),
                child: Text(
                  '$currentLabel $currentValue',
                  style: t.mono(size: 11, weight: FontWeight.w500, color: c.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),

          Text(
            statusMessage,
            style: t.body.copyWith(
              color: hasUpdate ? c.text : c.textSecondary,
              fontWeight: hasUpdate ? FontWeight.w600 : FontWeight.w400,
            ),
          ),

          if (isProcessing) ...[
            const SizedBox(height: AppSpace.sm),
            LinearProgressIndicator(
              value: progress > 0 ? progress : null,
              backgroundColor: c.border,
              color: iconColor,
              minHeight: 2,
            ),
          ],

          if (hasUpdate && !isProcessing) ...[
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                if (updateSize != null) ...[
                  Text(
                    updateSize,
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                  const Spacer(),
                ],
                AppButton.primary(
                  icon: Icons.download_outlined,
                  label: actionButtonText,
                  height: AppSize.form,
                  onPressed: onAction,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
