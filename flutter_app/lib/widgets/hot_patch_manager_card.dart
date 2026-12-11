import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_constants.dart';
import '../core/engine_update_service.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../widgets/app_kit.dart';

class HotPatchManagerCard extends ConsumerStatefulWidget {
  const HotPatchManagerCard({super.key});

  @override
  ConsumerState<HotPatchManagerCard> createState() => _HotPatchManagerCardState();
}

class _HotPatchManagerCardState extends ConsumerState<HotPatchManagerCard> {
  final TextEditingController _sourceController = TextEditingController();
  ActiveEngineInfo? _engineInfo;
  bool _isLoading = false;
  bool _isChecking = false;
  bool _isApplying = false;
  double _applyProgress = 0.0;
  String _statusMessage = '';
  EngineUpdateInfo? _availableUpdate;
  bool _showSourceConfig = false;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final url = await EngineUpdateService.getManifestUrl();
    _sourceController.text = url;
    await _loadEngineInfo();
  }

  @override
  void dispose() {
    _sourceController.dispose();
    super.dispose();
  }

  Future<void> _loadEngineInfo() async {
    setState(() => _isLoading = true);
    final info = await EngineUpdateService.getActiveEngineInfo();
    if (mounted) {
      setState(() {
        _engineInfo = info;
        _isLoading = false;
      });
      // Synchronize global TopHeader patch badge
      ref.read(activeEngineRefreshProvider.notifier).state++;
    }
  }

  Future<void> _saveSource() async {
    await EngineUpdateService.setManifestUrl(_sourceController.text.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu nguồn cập nhật bản vá!')),
      );
    }
  }

  Future<void> _pickLocalSource() async {
    final result = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Chọn Thư Mục Bản Vá Cục Bộ (dist/engine_patch hoặc folder chứa binary)',
    );
    if (result != null && result.isNotEmpty) {
      setState(() {
        _sourceController.text = result;
        _showSourceConfig = true;
      });
      await _saveSource();
      await _checkUpdate();
    }
  }

  Future<void> _checkUpdate() async {
    final source = _sourceController.text.trim();
    await _saveSource();

    setState(() {
      _isChecking = true;
      _statusMessage = 'Đang kiểm tra nguồn bản vá ($source)...';
      _availableUpdate = null;
    });

    try {
      final update = await EngineUpdateService.checkUpdate(customSource: source);
      if (mounted) {
        setState(() {
          _isChecking = false;
          _availableUpdate = update;
          _statusMessage = update != null
              ? '✨ Đã tìm thấy bản vá mới: v${update.version.replaceAll(RegExp(r"^v"), "")}'
              : '✅ Lõi Engine hiện tại đang là phiên bản mới nhất (${_engineInfo?.version ?? ""}).';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isChecking = false;
          _statusMessage = '❌ Lỗi kiểm tra cập nhật: $e';
        });
      }
    }
  }

  Future<void> _applyUpdate() async {
    if (_availableUpdate == null) return;
    setState(() {
      _isApplying = true;
      _applyProgress = 0.0;
      _statusMessage = 'Đang chuẩn bị áp dụng bản vá...';
    });

    try {
      await EngineUpdateService.applyPatch(
        _availableUpdate!,
        onProgress: (progress, status) {
          if (mounted) {
            setState(() {
              _applyProgress = progress;
              _statusMessage = status;
            });
          }
        },
      );

      await _loadEngineInfo();
      if (mounted) {
        setState(() {
          _isApplying = false;
          _availableUpdate = null;
          _statusMessage = '🎉 Đã áp dụng thành công bản vá ${_engineInfo?.version}!';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isApplying = false;
          _statusMessage = '❌ Lỗi áp dụng bản vá: $e';
        });
      }
    }
  }

  Future<void> _applyLocalZip() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Chọn File Bản Vá Engine (.zip)',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );

    if (result != null && result.files.single.path != null) {
      setState(() {
        _isLoading = true;
        _statusMessage = 'Đang nạp bản vá từ file zip...';
      });

      try {
        await EngineUpdateService.applyLocalZipPatch(result.files.single.path!);
        await _loadEngineInfo();
        if (mounted) {
          setState(() {
            _isLoading = false;
            _statusMessage = '🎉 Đã nạp thành công bản vá từ file cục bộ!';
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _statusMessage = '❌ Nạp file thất bại: $e';
          });
        }
      }
    }
  }

  Future<void> _rollbackToBundled() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.border, width: 1),
          ),
          title: Text('Khôi Phục Lõi Mặc Định?', style: t.title.copyWith(color: c.text)),
          content: Text(
            'Thao tác này sẽ xoá bản vá hiện tại và quay về sử dụng lõi gốc đi kèm theo App.',
            style: t.body.copyWith(color: c.textSecondary),
          ),
          actions: [
            AppButton.ghost(
              label: 'Huỷ',
              height: AppSize.form,
              onPressed: () => Navigator.pop(ctx, false),
            ),
            const SizedBox(width: AppSpace.sm),
            AppButton.danger(
              label: 'Khôi Phục',
              height: AppSize.form,
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await EngineUpdateService.rollbackPatch();
      await _loadEngineInfo();
      if (mounted) {
        setState(() {
          _statusMessage = '↩️ Đã xoá bản vá và khôi phục lõi mặc định!';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isHotPatch = _engineInfo?.source == 'hot_patch';
    final isDevSource = _engineInfo?.source == 'dev_source';

    final badgeColor = isHotPatch ? c.accentText : (isDevSource ? c.ai : c.info);

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isHotPatch
              ? c.accent.tint(.4)
              : (isDevSource ? c.ai.tint(.4) : c.border),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isHotPatch
                    ? Icons.local_fire_department_outlined
                    : (isDevSource ? Icons.developer_mode_outlined : Icons.verified_outlined),
                color: isHotPatch ? c.accentText : (isDevSource ? c.ai : c.accentText),
                size: 18,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  'Lõi Xử Lý & Vá Lỗi Nhanh (Hot-Patch Engine)',
                  style: t.title.copyWith(color: c.text),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: AppSpace.xxs,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: badgeColor.tint(.28), width: 1),
                ),
                child: Text(
                  _engineInfo?.version ?? 'Đang tải...',
                  style: t.mono(
                    size: 11,
                    weight: FontWeight.w600,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.sm,
            ),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Row(
              children: [
                Icon(Icons.desktop_windows_outlined, size: 14, color: c.info),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'Ứng dụng: ${AppConstants.appName} ${AppConstants.appVersion}',
                  style: t.bodyStrong.copyWith(color: c.text),
                ),
                const Spacer(),
                Icon(Icons.memory_outlined, size: 14, color: isHotPatch ? c.accentText : c.ai),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'Lõi Core: ${_engineInfo?.version ?? "v1.0.0"}',
                  style: t.bodyStrong.copyWith(
                    color: isHotPatch ? c.accentText : c.ai,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            isHotPatch
                ? '🔥 Đang chạy Bản Vá Tự Động (Hot-Patch) ngoài thư mục App.'
                : (isDevSource
                    ? '⚡ Đang chạy Chế độ Phát triển (Dev Mode: đọc trực tiếp mã nguồn trên ổ cứng).'
                    : '📦 Đang chạy Lõi Gốc mặc định đi kèm trong bộ cài App.'),
            style: t.body.copyWith(color: c.textSecondary),
          ),
          if (_engineInfo != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              'Đường dẫn thực thi: ${_engineInfo!.executablePath}',
              style: t.mono(size: 11, color: c.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          // ── SOURCE CONFIG COLLAPSIBLE SECTION ─────────────────────────────
          const SizedBox(height: AppSpace.md),
          InkWell(
            onTap: () => setState(() => _showSourceConfig = !_showSourceConfig),
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
              child: Row(
                children: [
                  Icon(
                    _showSourceConfig ? Icons.arrow_drop_down : Icons.arrow_right,
                    color: c.accentText,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    'Cấu hình Nguồn Tải Bản Vá (Local Folder / Cloud URL)',
                    style: t.label.copyWith(
                      color: c.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_showSourceConfig) ...[
            const SizedBox(height: AppSpace.sm),
            Container(
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nguồn cập nhật bản vá (Đường dẫn folder cục bộ hoặc URL Cloud):',
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  AppInputGroup(
                    field: AppTextField(
                      controller: _sourceController,
                      height: AppSize.control,
                      isMonospace: true,
                      hint: '${AppConstants.defaultApiBaseUrl}/patches/latest hoặc /path/to/dist/engine_patch',
                      onSubmitted: (_) => _saveSource(),
                    ),
                    button: AppButton.secondary(
                      label: 'Chọn Folder',
                      icon: Icons.folder_open_outlined,
                      height: AppSize.control,
                      onPressed: _pickLocalSource,
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_statusMessage.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.sm,
              ),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Text(
                _statusMessage,
                style: t.label.copyWith(color: c.text),
              ),
            ),
          ],
          if (_isApplying) ...[
            const SizedBox(height: AppSpace.md),
            LinearProgressIndicator(
              value: _applyProgress,
              backgroundColor: c.border,
              valueColor: AlwaysStoppedAnimation<Color>(c.accent),
              minHeight: 2,
            ),
          ],
          if (_availableUpdate != null) ...[
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.accent.tint(.4), width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.new_releases_outlined,
                        color: c.accentText,
                        size: 16,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Text(
                        _availableUpdate!.isLocalSource
                            ? 'Bản Vá Cục Bộ: ${_availableUpdate!.version}'
                            : 'Bản Vá Cloud Mới: ${_availableUpdate!.version}',
                        style: t.bodyStrong.copyWith(color: c.accentText),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    _availableUpdate!.releaseNotes,
                    style: t.label.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AppButton.primary(
                    icon: _availableUpdate!.isLocalSource ? Icons.copy_outlined : Icons.download_outlined,
                    label: _availableUpdate!.isLocalSource ? '📥 Sao Chép & Áp Dụng Ngay' : '📥 Tải & Vá Lỗi Ngay',
                    height: AppSize.control,
                    onPressed: _isApplying ? null : _applyUpdate,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              AppButton.secondary(
                icon: Icons.cloud_sync_outlined,
                label: 'Kiểm Tra Cập Nhật',
                height: AppSize.control,
                isLoading: _isChecking,
                onPressed: _isChecking || _isApplying ? null : _checkUpdate,
              ),
              AppButton.secondary(
                icon: Icons.folder_zip_outlined,
                label: 'Nạp File Zip (.zip)',
                height: AppSize.control,
                onPressed: _isLoading || _isApplying ? null : _applyLocalZip,
              ),
              if (isHotPatch)
                AppButton.danger(
                  icon: Icons.restore_outlined,
                  label: '↩️ Khôi Phục Lõi Gốc',
                  height: AppSize.control,
                  onPressed: _rollbackToBundled,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
