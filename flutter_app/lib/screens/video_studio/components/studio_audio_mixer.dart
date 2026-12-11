import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../core/studio_state_notifier.dart';
import '../../../models/studio_state.dart';

/// Audio Mixer Bottom Bar for Video Studio (Video, Music, SFX channels).
class StudioAudioMixerBar extends StatelessWidget {
  final StudioSnapshot state;
  final StudioStateNotifier notifier;
  final void Function(int vol, bool isMuted) onVideoVolumeChanged;
  final void Function(int vol, bool isMuted)? onMusicVolumeChanged;
  final void Function(int vol, bool isMuted)? onSfxVolumeChanged;

  const StudioAudioMixerBar({
    super.key,
    required this.state,
    required this.notifier,
    required this.onVideoVolumeChanged,
    this.onMusicVolumeChanged,
    this.onSfxVolumeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Container(
      height: AppSize.bar,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Text(
            'ÂM LƯỢNG VIDEO GỐC:',
            style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: AppSpace.md),

          _buildMixerChannel(
            context: context,
            c: c,
            t: t,
            label: 'Video',
            vol: state.mixState.origVolume,
            isMuted: state.mixState.origMuted,
            color: c.accentText,
            onChanged: (v) {
              final next = state.mixState.copyWith(origVolume: v);
              notifier.updateMixState(next);
              onVideoVolumeChanged(v, state.mixState.origMuted);
            },
            onToggleMute: () {
              notifier.toggleMuteVideo();
              final willMute = !state.mixState.origMuted;
              onVideoVolumeChanged(state.mixState.origVolume, willMute);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMixerChannel({
    required BuildContext context,
    required AppThemeColors c,
    required AppText t,
    required String label,
    required int vol,
    required bool isMuted,
    required Color color,
    required ValueChanged<int> onChanged,
    required VoidCallback onToggleMute,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onToggleMute,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xxs),
            child: Icon(
              isMuted ? Icons.volume_off : Icons.volume_up,
              size: 14,
              color: isMuted ? c.danger : color,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.xxs),
        Text(
          label,
          style: t.caption.copyWith(
            color: isMuted ? c.danger : c.text,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: AppSpace.xxs),
        SizedBox(
          width: 110,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
            ),
            child: Slider(
              value: (isMuted ? 0 : vol).toDouble(),
              min: 0,
              max: 200,
              activeColor: isMuted ? c.danger : color,
              inactiveColor: c.surfaceRaised,
              onChanged: (v) => onChanged(v.toInt()),
            ),
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            isMuted ? 'Tắt' : '$vol%',
            style: t.num(
              size: 10,
              weight: FontWeight.w600,
              color: isMuted ? c.danger : color,
            ),
          ),
        ),
      ],
    );
  }
}
