import 'dart:async';
import 'package:flutter/material.dart';
import '../core/media_link_service.dart';
import '../models/media_link_info.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

enum LinkBarStatus {
  idle,
  probing,
  probed,
  downloading,
  downloaded,
  error,
}

class InternetVideoLinkBar extends StatefulWidget {
  final String targetDir;
  final void Function(MediaLinkInfo info)? onStreamPreviewReady;
  final void Function(MediaLinkInfo info)? onChannelVideosReady;
  final void Function(String localFilePath, String videoName)? onVideoDownloaded;
  final VoidCallback? onCleared;
  final Future<MediaLinkInfo> Function(String url)? customProber;

  const InternetVideoLinkBar({
    super.key,
    required this.targetDir,
    this.onStreamPreviewReady,
    this.onChannelVideosReady,
    this.onVideoDownloaded,
    this.onCleared,
    this.customProber,
  });

  @override
  State<InternetVideoLinkBar> createState() => InternetVideoLinkBarState();
}

class InternetVideoLinkBarState extends State<InternetVideoLinkBar> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  LinkBarStatus _status = LinkBarStatus.idle;
  MediaLinkInfo? _linkInfo;
  String _errorMessage = '';
  double _downloadProgress = 0.0;
  String _downloadStatusText = '';
  int _probeId = 0;

  MediaLinkInfo? get currentLinkInfo => _linkInfo;
  bool get isPreviewing => _status == LinkBarStatus.probed && _linkInfo?.streamUrl.isNotEmpty == true;
  bool get isDownloading => _status == LinkBarStatus.downloading;

  @override
  void dispose() {
    _probeId++;
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// External reset method: clear text and restore idle state
  void reset() {
    _probeId++;
    if (_status == LinkBarStatus.downloading) {
      MediaLinkService.cancelDownload();
    }
    _textController.clear();
    setState(() {
      _status = LinkBarStatus.idle;
      _linkInfo = null;
      _errorMessage = '';
      _downloadProgress = 0.0;
      _downloadStatusText = '';
    });
    widget.onCleared?.call();
  }

  /// Extract clean HTTP/HTTPS URL from any raw text (e.g. shared text or copy with caption)
  static String? extractUrl(String text) {
    final match = RegExp(r'https?://[^\s]+').firstMatch(text.trim());
    return match?.group(0);
  }

  /// Start probing the URL
  Future<void> probeUrl(String rawUrl) async {
    final url = extractUrl(rawUrl);
    if (url == null || url.isEmpty) return;

    final currentProbe = ++_probeId;
    setState(() {
      _status = LinkBarStatus.probing;
      _errorMessage = '';
      _linkInfo = null;
    });

    final info = widget.customProber != null
        ? await widget.customProber!(url)
        : await MediaLinkService.probeUrl(url);

    if (!mounted || currentProbe != _probeId) return;

    if (info.success) {
      setState(() {
        _status = LinkBarStatus.probed;
        _linkInfo = info;
      });
      if (info.isChannel && widget.onChannelVideosReady != null) {
        widget.onChannelVideosReady!.call(info);
      } else {
        widget.onStreamPreviewReady?.call(info);
      }
    } else {
      setState(() {
        _status = LinkBarStatus.error;
        _errorMessage = info.error ?? 'Không thể nhận diện link video';
      });
    }
  }

  /// Trigger download of currently probed video
  Future<void> startDownload({VoidCallback? onFinish}) async {
    if (_linkInfo == null || widget.targetDir.isEmpty) return;

    setState(() {
      _status = LinkBarStatus.downloading;
      _downloadProgress = 0.05;
      _downloadStatusText = 'Bắt đầu tải...';
    });

    await MediaLinkService.downloadVideo(
      url: _linkInfo!.rawUrl,
      targetDir: widget.targetDir,
      customFilename: _linkInfo!.title.isNotEmpty ? _linkInfo!.title : null,
      onProgress: (progress, statusText) {
        if (!mounted) return;
        setState(() {
          _downloadProgress = progress;
          _downloadStatusText = statusText;
        });
      },
      onCompleted: (savedFilePath) {
        if (!mounted) return;
        setState(() {
          _status = LinkBarStatus.downloaded;
          _downloadProgress = 1.0;
        });
        final fileName = savedFilePath.split(RegExp(r'[\\/]')).last;
        widget.onVideoDownloaded?.call(savedFilePath, fileName);
        onFinish?.call();
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _status = LinkBarStatus.error;
          _errorMessage = error;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      height: AppSize.bar,
      margin: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      decoration: BoxDecoration(
        color: c.inset,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: _status == LinkBarStatus.error
              ? c.danger.tint(0.6)
              : (_status == LinkBarStatus.probed
                  ? c.success.tint(0.4)
                  : c.border),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // 1. Icon Prefix
          Icon(
            Icons.link_rounded,
            size: 16,
            color: _status == LinkBarStatus.probed
                ? c.success
                : (_status == LinkBarStatus.error ? c.danger : c.accentText),
          ),
          const SizedBox(width: AppSpace.sm),

          // 2. Input TextField
          Expanded(
            child: TextField( // ui-exempt: custom inline URL bar inside hairline container
              controller: _textController,
              focusNode: _focusNode,
              style: t.body.copyWith(fontWeight: FontWeight.w500),
              decoration: InputDecoration(
                hintText: 'Dán link video Internet (YouTube, TikTok, Douyin, direct link)...',
                hintStyle: t.body.copyWith(color: c.textMuted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              ),
              onSubmitted: (val) {
                final clean = extractUrl(val);
                if (clean != null) {
                  probeUrl(clean);
                }
              },
              onChanged: (val) {
                // Auto probe if a full URL is pasted
                final clean = extractUrl(val);
                if (clean != null &&
                    clean != _linkInfo?.rawUrl &&
                    _status != LinkBarStatus.probing) {
                  probeUrl(clean);
                } else if (val.trim().isEmpty && _status != LinkBarStatus.idle) {
                  reset();
                }
              },
            ),
          ),

          // 3. Status Info / Badge
          if (_status == LinkBarStatus.probing) ...[
            const SizedBox(width: AppSpace.sm),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: c.accent,
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'Đang kiểm tra link...',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ] else if (_status == LinkBarStatus.probed && _linkInfo != null) ...[
            const SizedBox(width: AppSpace.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
              decoration: BoxDecoration(
                color: c.success.tint(),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.success.tint(0.28), width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outlined, size: 12, color: c.success),
                  const SizedBox(width: AppSpace.xs),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      _linkInfo!.title.isNotEmpty ? _linkInfo!.title : 'Video đã sẵn sàng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.success,
                      ),
                    ),
                  ),
                  if (_linkInfo!.formattedDuration.isNotEmpty) ...[
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      '• ${_linkInfo!.formattedDuration}',
                      style: t.label.copyWith(color: c.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
          ] else if (_status == LinkBarStatus.error) ...[
            const SizedBox(width: AppSpace.sm),
            Tooltip(
              message: _errorMessage,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: c.danger.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.danger.tint(0.28), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, size: 14, color: c.danger),
                    const SizedBox(width: AppSpace.xs),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(
                        _errorMessage.isNotEmpty ? _errorMessage : 'Lỗi tải video',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.label.copyWith(color: c.danger),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // 4. Clear Button (X)
          if (_textController.text.isNotEmpty) ...[
            const SizedBox(width: AppSpace.xs),
            Tooltip(
              message: 'Xóa link',
              child: InkWell(
                onTap: reset,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.xs),
                  child: Icon(Icons.close_rounded, size: 14, color: c.textMuted),
                ),
              ),
            ),
          ],

          // 5. Download Action Button (Mép phải)
          if (_status == LinkBarStatus.probed) ...[
            const SizedBox(width: AppSpace.sm),
            AppButton.primary(
              label: 'Tải xuống',
              icon: Icons.download_rounded,
              height: AppSize.control,
              fontSize: 11,
              onPressed: () => startDownload(),
            ),
          ] else if (_status == LinkBarStatus.error && _linkInfo != null) ...[
            const SizedBox(width: AppSpace.sm),
            AppButton.danger(
              label: 'Thử lại',
              icon: Icons.refresh_rounded,
              height: AppSize.control,
              fontSize: 11,
              onPressed: () => startDownload(),
            ),
          ] else if (_status == LinkBarStatus.downloading) ...[
            const SizedBox(width: AppSpace.sm),
            AppButton.primary(
              label: _downloadStatusText.isNotEmpty ? _downloadStatusText : 'Đang tải (${(_downloadProgress * 100).toInt()}%)',
              progress: _downloadProgress,
              height: AppSize.control,
              fontSize: 11,
              onPressed: null,
            ),
          ] else if (_status == LinkBarStatus.downloaded) ...[
            const SizedBox(width: AppSpace.sm),
            const AppButton.success(
              label: 'Đã lưu',
              icon: Icons.check_rounded,
              height: AppSize.control,
              fontSize: 11,
              onPressed: null,
            ),
          ],
        ],
      ),
    );
  }
}
