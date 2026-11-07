import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

import '../../core/app_colors.dart';
import '../../core/custom_voice_service.dart';
import '../../core/providers.dart';
import '../../core/python_bridge.dart';
import '../../utils/app_path_utils.dart';
import '../../widgets/app_kit.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/rename_voice_dialog.dart';
import '../../widgets/settings_section_card.dart';
import '../../widgets/tool_header_toolbar.dart';

class VoiceTrainingScreen extends ConsumerStatefulWidget {
  final void Function(int tabIndex)? onNavigateTab;

  const VoiceTrainingScreen({
    super.key,
    this.onNavigateTab,
  });

  @override
  ConsumerState<VoiceTrainingScreen> createState() => _VoiceTrainingScreenState();
}

class _VoiceTrainingScreenState extends ConsumerState<VoiceTrainingScreen> {
  // Controller cho form Huấn Luyện Mới
  final _nameCtrl = TextEditingController();
  final _sampleTextCtrl = TextEditingController(
    text: 'Xin chào, đây là giọng đọc AI được huấn luyện từ bản ghi âm của tôi.',
  );
  String? _selectedAudioPath;
  String? _selectedAudioName;
  bool _enableInDropdown = true;
  bool _isTraining = false;
  double _trainProgress = 0.0;
  String _trainStatusMsg = '';
  String? _trainErrorMsg;

  // Trình phát âm thanh mẫu
  Player? _audioPlayer;
  bool _isPlayingSample = false;
  String? _currentlyPlayingVoiceId;

  @override
  void initState() {
    super.initState();
    _initPlayerSafe();
  }

  void _initPlayerSafe() {
    if (_audioPlayer != null) return;
    try {
      _audioPlayer = Player();
      _audioPlayer!.stream.playing.listen((playing) {
        if (mounted) {
          setState(() => _isPlayingSample = playing);
        }
      });
      _audioPlayer!.stream.completed.listen((completed) {
        if (completed && mounted) {
          setState(() {
            _isPlayingSample = false;
            _currentlyPlayingVoiceId = null;
          });
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _audioPlayer?.dispose();
    _nameCtrl.dispose();
    _sampleTextCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAudioFile() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['m4a', 'mp3', 'wav', 'flac', 'ogg', 'aac'],
        dialogTitle: 'Chọn file ghi âm giọng mẫu để huấn luyện',
        initialDirectory: AppPathUtils.getDownloadsDirectory(),
      );

      if (res != null && res.files.isNotEmpty && res.files.single.path != null) {
        setState(() {
          _selectedAudioPath = res.files.single.path;
          _selectedAudioName = res.files.single.name;
          if (_nameCtrl.text.trim().isEmpty) {
            final stem = res.files.single.name.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
            _nameCtrl.text = stem;
          }
          _trainErrorMsg = null;
        });
      }
    } catch (e) {
      setState(() => _trainErrorMsg = 'Lỗi chọn file: $e');
    }
  }

  Future<void> _startTraining() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _trainErrorMsg = 'Vui lòng nhập tên cho giọng đọc.');
      return;
    }
    if (_selectedAudioPath == null || !File(_selectedAudioPath!).existsSync()) {
      setState(() => _trainErrorMsg = 'Vui lòng chọn một file ghi âm mẫu.');
      return;
    }

    setState(() {
      _isTraining = true;
      _trainProgress = 0.1;
      _trainStatusMsg = 'Đang trích xuất đặc trưng âm sắc (VieNeu-TTS)...';
      _trainErrorMsg = null;
    });

    try {
      final notifier = ref.read(customVoicesProvider.notifier);
      final newVoice = await notifier.trainVoice(
        name: name,
        audioPath: _selectedAudioPath!,
        isEnabled: _enableInDropdown,
        onProgress: (pct, stage, msg) {
          if (mounted) {
            setState(() {
              _trainProgress = pct;
              _trainStatusMsg = msg;
            });
          }
        },
      );

      if (newVoice != null && mounted) {
        setState(() {
          _isTraining = false;
          _trainProgress = 1.0;
          _trainStatusMsg = 'Đã hoàn tất huấn luyện giọng "${newVoice.name}"!';
          _selectedAudioPath = null;
          _selectedAudioName = null;
          _nameCtrl.clear();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _enableInDropdown
                  ? '✨ Đã hoàn tất training giọng "$name" và thêm vào danh sách thuyết minh!'
                  : '✨ Đã lưu giọng "$name" vào thư viện cá nhân!',
            ),
            backgroundColor: AppColors.statusCompleted,
            duration: const Duration(seconds: 3),
          ),
        );
      } else if (mounted) {
        setState(() {
          _isTraining = false;
          _trainErrorMsg = 'Huấn luyện thất bại. Vui lòng kiểm tra lại file âm thanh mẫu.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isTraining = false;
          _trainErrorMsg = 'Lỗi huấn luyện: $e';
        });
      }
    }
  }

  Future<void> _playVoiceSample(String voiceId, {String? customText}) async {
    await _audioPlayer?.stop();
    setState(() {
      _currentlyPlayingVoiceId = voiceId;
      _isPlayingSample = true;
    });

    try {
      final rootDir = PythonBridge.resolveRootDir();
      final pythonBin = PythonBridge.resolvePythonBin();
      final scriptPath = p.join(rootDir, 'py_engine', 'engine', 'features', 'tts_studio', 'tts_studio_tool.py');
      final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);

      final textToSpeak = customText ?? _sampleTextCtrl.text.trim();
      final text = textToSpeak.isNotEmpty
          ? textToSpeak
          : 'Xin chào, đây là giọng đọc thử nghiệm của Sub-Video.';

      final res = await Process.run(
        pythonBin,
        [
          scriptPath,
          '--action',
          'preview_segment',
          '--text',
          text,
          '--voice',
          voiceId.startsWith('custom:') ? voiceId : 'custom:$voiceId',
          '--speed',
          '1.0',
        ],
        environment: env,
        workingDirectory: rootDir,
      );

      if (res.exitCode == 0) {
        final Map<String, dynamic> data = json.decode(res.stdout);
        if (data['success'] == true && data['audio_path'] != null) {
          final audioFile = File(data['audio_path']);
          if (audioFile.existsSync() && mounted) {
            _initPlayerSafe();
            if (_audioPlayer != null) {
              await _audioPlayer!.setVolume(100.0);
              await _audioPlayer!.open(Media(audioFile.path), play: true);
              return;
            }
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isPlayingSample = false;
        _currentlyPlayingVoiceId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final allVoices = ref.watch(customVoicesProvider);
    final enabledCount = allVoices.where((v) => v.isEnabled).length;

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        children: [
          // ── TOOL HEADER TOOLBAR (44PX) ──
          ToolHeaderToolbar(
            icon: Icon(Icons.psychology_rounded, size: 16, color: c.primary),
            title: 'Training Giọng Nói AI (VieNeu-TTS)',
            breadcrumb: '$enabledCount/${allVoices.length} giọng kích hoạt • Chuẩn Neural 48kHz',
            badge: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: c.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: c.primary.withOpacity(0.4), width: 0.8),
              ),
              child: Text(
                'Neural Local AI',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: c.primary),
              ),
            ),
            actions: [
              AppButton.secondary(
                icon: Icons.refresh_rounded,
                label: 'Làm Mới',
                height: 30,
                onPressed: () => ref.read(customVoicesProvider.notifier).refresh(),
              ),
              const SizedBox(width: 6),
              AppButton.outlined(
                icon: Icons.folder_open_rounded,
                label: 'Mở Thư Mục Giọng',
                height: 30,
                onPressed: () => AppPathUtils.openLocalFolder(
                  CustomVoiceService.getVoicesDirectory().path,
                ),
              ),
              if (widget.onNavigateTab != null) ...[
                const SizedBox(width: 6),
                AppButton.ghost(
                  icon: Icons.record_voice_over_outlined,
                  label: 'Soạn Kịch Bản TTS',
                  height: 30,
                  onPressed: () => widget.onNavigateTab!(10), // Nav 10: TTS Studio
                ),
              ],
            ],
          ),

          // ── BODY: 2 KHU VỰC TRỰC QUAN ──
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── CỘT 1: KHU VỰC HUẤN LUYỆN MỚI ──
                Expanded(
                  flex: 5,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border(right: BorderSide(color: c.border)),
                    ),
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        SettingsSectionCard(
                          title: '1. Nạp File Ghi Âm & Huấn Luyện',
                          icon: Icons.psychology_rounded,
                          subtitle: 'Trích xuất đặc trưng âm sắc Neural 48kHz từ 30s-60s mẫu audio',
                          children: [
                            // 1. Chọn file audio
                            Text(
                              'File âm thanh giọng mẫu (.m4a, .mp3, .wav, .flac):',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.textPrimary),
                            ),
                            const SizedBox(height: 8),
                            InkWell(
                              onTap: _isTraining ? null : _pickAudioFile,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: c.surfaceLight.withOpacity(0.5),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _selectedAudioPath != null ? c.primary : c.border,
                                    width: _selectedAudioPath != null ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: (_selectedAudioPath != null ? c.primary : c.textMuted).withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        _selectedAudioPath != null ? Icons.audio_file_rounded : Icons.upload_file_rounded,
                                        color: _selectedAudioPath != null ? c.primary : c.textMuted,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _selectedAudioName ?? 'Bấm để chọn file ghi âm từ máy tính...',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: _selectedAudioPath != null ? FontWeight.bold : FontWeight.normal,
                                              color: _selectedAudioPath != null ? c.textPrimary : c.textSecondary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            _selectedAudioPath ?? 'Khuyên dùng giọng đọc rõ ràng, ít tạp âm nền',
                                            style: TextStyle(fontSize: 10.5, color: c.textMuted),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    AppButton.outlined(
                                      icon: Icons.folder_open_rounded,
                                      label: 'Chọn File',
                                      height: 30,
                                      onPressed: _isTraining ? null : _pickAudioFile,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // 2. Tên giọng nói
                            AppTextField(
                              controller: _nameCtrl,
                              label: 'Tên hiển thị của giọng đọc:',
                              hint: 'Ví dụ: Giọng Thuyết Minh Ban Mai, Giọng Đọc Trầm Ấm...',
                              enabled: !_isTraining,
                            ),
                            const SizedBox(height: 12),

                            // 3. Checkbox kích hoạt
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: c.surfaceDark,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: c.border.withOpacity(0.6)),
                              ),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: _enableInDropdown,
                                    activeColor: c.primary,
                                    onChanged: _isTraining
                                        ? null
                                        : (val) => setState(() => _enableInDropdown = val ?? true),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Kích hoạt và đưa vào danh sách giọng thuyết minh',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textPrimary),
                                        ),
                                        Text(
                                          'Tự động hiển thị trong dropdown chọn giọng của HTML to MP4, Movie Review, Vlog Story',
                                          style: TextStyle(fontSize: 10.5, color: c.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Báo lỗi nếu có
                            if (_trainErrorMsg != null) ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: c.statusFailedBg,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: c.statusFailed.withOpacity(0.4)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.error_outline_rounded, size: 16, color: c.statusFailed),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _trainErrorMsg!,
                                        style: TextStyle(fontSize: 11.5, color: c.statusFailed),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],

                            // Thanh tiến trình
                            if (_isTraining) ...[
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      _trainStatusMsg.isNotEmpty ? _trainStatusMsg : 'Đang xử lý...',
                                      style: TextStyle(fontSize: 11, color: c.primary, fontWeight: FontWeight.w500),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    '${(_trainProgress * 100).toInt()}%',
                                    style: TextStyle(fontSize: 11, color: c.primary, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: _trainProgress > 0 ? _trainProgress : null,
                                  minHeight: 6,
                                  backgroundColor: c.border.withOpacity(0.3),
                                  valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],

                            // Nút Bắt đầu Training
                            AppButton.primary(
                              icon: Icons.auto_awesome_rounded,
                              label: _isTraining ? 'Đang Huấn Luyện Giọng...' : '🚀 Bắt Đầu Training Giọng (VieNeu-TTS)',
                              isLoading: _isTraining,
                              height: 38,
                              onPressed: _isTraining ? null : _startTraining,
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // ── BỘ NGHE THỬ NHANH MẪU GIỌNG ──
                        SettingsSectionCard(
                          title: '2. Thử Nghiệm Giọng Đọc Vừa Tạo',
                          icon: Icons.volume_up_rounded,
                          subtitle: 'Nhập câu văn bất kỳ để tổng hợp và nghe thử độ tự nhiên',
                          children: [
                            AppTextField(
                              controller: _sampleTextCtrl,
                              maxLines: 3,
                              hint: 'Nhập câu văn bản để nghe thử giọng...',
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AppButton.ghost(
                                      label: '🇻🇳 Tiếng Việt',
                                      height: 26,
                                      fontSize: 10.5,
                                      onPressed: () => setState(() => _sampleTextCtrl.text =
                                          'Xin chào, đây là giọng đọc AI được huấn luyện từ bản ghi âm của tôi.'),
                                    ),
                                    const SizedBox(width: 6),
                                    AppButton.ghost(
                                      label: '🇺🇸 Tiếng Anh',
                                      height: 26,
                                      fontSize: 10.5,
                                      onPressed: () => setState(() => _sampleTextCtrl.text =
                                          'Hello, this is my custom AI voice trained with VieNeu-TTS.'),
                                    ),
                                  ],
                                ),
                                if (allVoices.isNotEmpty)
                                  AppButton.primary(
                                    icon: _isPlayingSample ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                    label: _isPlayingSample ? 'Dừng' : '🔊 Nghe Thử',
                                    height: 28,
                                    fontSize: 11,
                                    onPressed: () {
                                      if (_isPlayingSample) {
                                        _audioPlayer?.stop();
                                        setState(() => _isPlayingSample = false);
                                      } else {
                                        _playVoiceSample(allVoices.first.id);
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // ── CỘT 2: THƯ VIỆN GIỌNG ĐÃ HUẤN LUYỆN ──
                Expanded(
                  flex: 6,
                  child: Container(
                    color: c.surfaceDark,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header danh sách
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                          decoration: BoxDecoration(
                            color: c.surface,
                            border: Border(bottom: BorderSide(color: c.border)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: c.primary.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(Icons.library_music_rounded, size: 18, color: c.primary),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Thư Viện Giọng Đã Huấn Luyện (${allVoices.length})',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Bật công tắc để hiển thị giọng trong danh sách chọn của các công cụ thuyết minh',
                                      style: TextStyle(fontSize: 11, color: c.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // List of voices
                        Expanded(
                          child: allVoices.isEmpty
                              ? _buildEmptyVoicesState(c)
                              : ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: allVoices.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final voice = allVoices[index];
                                    final isPlayingThis = _isPlayingSample && _currentlyPlayingVoiceId == voice.id;

                                    return Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: voice.isEnabled ? c.surface : c.surface.withOpacity(0.5),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: voice.isEnabled
                                              ? c.border
                                              : c.border.withOpacity(0.4),
                                          width: voice.isEnabled ? 1 : 0.8,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(8),
                                                decoration: BoxDecoration(
                                                  color: (voice.isEnabled ? c.primary : c.textMuted).withOpacity(0.12),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Icon(
                                                  Icons.record_voice_over_rounded,
                                                  size: 18,
                                                  color: voice.isEnabled ? c.primary : c.textMuted,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Flexible(
                                                          child: Text(
                                                            voice.name,
                                                            style: TextStyle(
                                                              fontSize: 13,
                                                              fontWeight: FontWeight.bold,
                                                              color: voice.isEnabled ? c.textPrimary : c.textSecondary,
                                                            ),
                                                            overflow: TextOverflow.ellipsis,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                          decoration: BoxDecoration(
                                                            color: c.primary.withOpacity(0.15),
                                                            borderRadius: BorderRadius.circular(4),
                                                          ),
                                                          child: Text(
                                                            'VieNeu 48kHz',
                                                            style: TextStyle(
                                                              fontSize: 9.5,
                                                              fontWeight: FontWeight.bold,
                                                              color: c.primary,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      'ID: ${voice.id}${voice.createdAt != null ? ' • ${voice.createdAt!.toLocal().toString().substring(0, 16)}' : ''}',
                                                      style: TextStyle(fontSize: 10.5, color: c.textMuted),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              // Toggle Switch: Kích hoạt thuyết minh
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    voice.isEnabled ? 'Đang dùng' : 'Tạm ẩn',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w600,
                                                      color: voice.isEnabled ? c.statusCompleted : c.textMuted,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Switch(
                                                    value: voice.isEnabled,
                                                    activeColor: c.statusCompleted,
                                                    onChanged: (val) async {
                                                      await ref
                                                          .read(customVoicesProvider.notifier)
                                                          .toggleVoiceEnabled(voice.id, val);
                                                    },
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Divider(color: c.border.withOpacity(0.5), height: 1),
                                          const SizedBox(height: 8),

                                          // Actions Bar của Card
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            children: [
                                              // Nghe mẫu
                                              AppButton(
                                                icon: isPlayingThis ? Icons.stop_rounded : Icons.volume_up_rounded,
                                                label: isPlayingThis ? 'Dừng' : 'Nghe Mẫu',
                                                height: 28,
                                                fontSize: 11,
                                                variant: isPlayingThis ? AppButtonVariant.primary : AppButtonVariant.secondary,
                                                onPressed: () {
                                                  if (isPlayingThis) {
                                                    _audioPlayer?.stop();
                                                    setState(() {
                                                      _isPlayingSample = false;
                                                      _currentlyPlayingVoiceId = null;
                                                    });
                                                  } else {
                                                    _playVoiceSample(voice.id);
                                                  }
                                                },
                                              ),
                                              const SizedBox(width: 8),

                                              // Sửa tên
                                              AppButton(
                                                icon: Icons.edit_note_rounded,
                                                label: 'Sửa Tên',
                                                height: 28,
                                                fontSize: 11,
                                                variant: AppButtonVariant.secondary,
                                                onPressed: () => RenameVoiceDialog.show(
                                                  context,
                                                  voiceId: voice.id,
                                                  currentName: voice.name,
                                                ),
                                              ),
                                              const SizedBox(width: 8),

                                              // Xóa
                                              AppIconButton(
                                                icon: Icons.delete_outline_rounded,
                                                tooltip: 'Xóa giọng này',
                                                buttonSize: 28,
                                                size: 15,
                                                color: c.statusFailed.withOpacity(0.85),
                                                onPressed: () async {
                                                  final ok = await ConfirmDialog.show(
                                                    context,
                                                    title: 'Xóa Giọng Đọc?',
                                                    message: 'Bạn có chắc chắn muốn xóa giọng "${voice.name}" khỏi hệ thống?',
                                                    isDestructive: true,
                                                  );
                                                  if (ok == true) {
                                                    await ref
                                                        .read(customVoicesProvider.notifier)
                                                        .deleteVoice(voice.id);
                                                  }
                                                },
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyVoicesState(AppFallbackPalette c) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.surface,
              shape: BoxShape.circle,
              border: Border.all(color: c.border),
            ),
            child: Icon(Icons.mic_none_rounded, size: 42, color: c.textMuted.withOpacity(0.6)),
          ),
          const SizedBox(height: 16),
          Text(
            'Chưa có giọng cá nhân nào được huấn luyện',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Hãy nạp file ghi âm mẫu ở cột bên trái và bấm "Bắt Đầu Training" để tạo giọng.',
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
