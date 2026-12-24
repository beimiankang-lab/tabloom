import 'package:flutter/material.dart';

import '../core/audio_service.dart';
import '../core/timbres.dart';
import '../theme.dart';
import '../widgets/common.dart';

class SoundScreen extends StatelessWidget {
  const SoundScreen({super.key});

  Future<void> _preview(BuildContext context, String id) async {
    final profile = timbreById(id);
    try {
      await AudioService.instance.previewNotes(
        profile.previewMidis,
        timbre: id,
      );
    } catch (_) {
      if (context.mounted) showAppToast(context, '试听暂时不可用，请稍后再点一次');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final selected = c.settings.timbre;
    return PageScaffold(
      title: '音色',
      subtitle: '挑一把顺耳的琴，给每一次拨弦一点性格',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 36),
        children: [
          TabloomCard(
            color: AppColors.teal.withValues(alpha: 0.10),
            borderColor: AppColors.teal.withValues(alpha: 0.25),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.headphones_rounded,
                  color: AppColors.teal,
                  size: 20,
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: Text(
                    '所有音色都在本机实时合成，不下载素材、不联网也能试听。\n戴耳机能听见更多拨弦的呼吸。',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('琴的音色', subtitle: '点亮即可切换；播放中会从当前位置重新发声。'),
          const SizedBox(height: 12),
          ...kTimbres.map((t) {
            final isSelected = t.id == selected;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TabloomCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                radius: 19,
                color: isSelected
                    ? AppColors.amber.withValues(alpha: 0.10)
                    : null,
                borderColor: isSelected
                    ? AppColors.amber.withValues(alpha: 0.6)
                    : null,
                onTap: () {
                  c.setTimbre(t.id);
                  _preview(context, t.id);
                },
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: (isSelected ? AppColors.amber : AppColors.teal)
                            .withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        _iconFor(t.id),
                        color: isSelected ? AppColors.amber : AppColors.teal,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: isSelected
                                  ? AppColors.amberSoft
                                  : AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            t.caption,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SoftIconButton(
                      icon: Icons.play_arrow_rounded,
                      size: 36,
                      color: isSelected ? AppColors.amber : AppColors.teal,
                      tooltip: '试听${t.label}',
                      onTap: () => _preview(context, t.id),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected ? AppColors.amber : AppColors.line,
                      size: 21,
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 14),
          SectionTitle(
            '总音量',
            trailing: Text(
              '${(c.settings.volume * 100).round()}%',
              style: const TextStyle(
                color: AppColors.amberSoft,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: AppColors.amber,
              inactiveTrackColor: AppColors.line,
              thumbColor: AppColors.amberSoft,
              overlayColor: AppColors.amber.withValues(alpha: 0.15),
            ),
            child: Slider(
              value: c.settings.volume.clamp(0.0, 1.0),
              onChanged: c.setVolume,
              onChangeEnd: (_) => c.commitVolume(),
            ),
          ),
          const SizedBox(height: 8),
          TabloomCard(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            radius: 18,
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.timer_rounded,
                    color: AppColors.teal,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '节拍器',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        '只在你需要时出声，重拍有独立音高',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: c.settings.metronomeOn,
                  activeTrackColor: AppColors.amber,
                  activeThumbColor: AppColors.ink,
                  onChanged: c.setMetronome,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => _preview(context, selected),
            icon: const Icon(Icons.volume_up_rounded),
            label: const Text('试听当前音色 · 一轮分解和弦'),
          ),
          const SizedBox(height: 10),
          const Text(
            '试听与播放均为内置合成器，并非真实吉他录音；和弦音色会随合成参数的细微变化而不同。',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }

  IconData _iconFor(String id) => switch (id) {
    'steel' => Icons.grain_rounded,
    'nylon' => Icons.spa_outlined,
    'clean' => Icons.bolt_rounded,
    'warm' => Icons.nightlight_round,
    'overdrive' => Icons.electric_bolt_rounded,
    _ => Icons.music_note_rounded,
  };
}
