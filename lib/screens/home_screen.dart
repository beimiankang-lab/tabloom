import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../core/chords.dart';
import '../core/compiler.dart';
import '../core/timbres.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/chord_diagram.dart';
import '../widgets/common.dart';
import '../widgets/guitar_tab_view.dart';
import '../widgets/light_path_sheet.dart';
import 'editor_screen.dart';
import 'metronome_screen.dart';
import 'scan_screen.dart';
import 'sound_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenPractice});
  final VoidCallback onOpenPractice;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final score = c.activeScore;
    final timeline = c.timeline;
    if (score == null || timeline == null) return _emptyLibrary(context, c);
    final timbre = timbreById(c.settings.timbre);
    final pathLabel = kLightPresetLabels[score.lightPath.preset] ?? '我的轨迹';
    final totalMs = timeline.totalMillis;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.75, -1.05),
                      radius: 1.25,
                      colors: [
                        AppColors.teal.withValues(alpha: 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
              children: [
                _TopBar(
                  onScan: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
                ),
                const SizedBox(height: 26),
                Eyebrow('NOW PLAYING  /  ${score.measureCount} 小节'),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        score.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: serifDisplay(context, size: 36),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, _) => Container(
                        width: 9,
                        height: 9,
                        margin: const EdgeInsets.only(bottom: 10, left: 8),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.amber.withValues(
                            alpha:
                                0.55 +
                                0.45 *
                                    math.sin(_pulse.value * math.pi * 2).abs(),
                          ),
                          boxShadow: const [
                            BoxShadow(color: Color(0x99F3A83B), blurRadius: 9),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${score.artist}  ·  ${score.source}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppPill(
                      label: '${score.beats}/${score.beatUnit} 拍',
                      icon: Icons.grid_view_rounded,
                      color: AppColors.teal,
                    ),
                    AppPill(
                      label: '${score.keyName} 调',
                      color: AppColors.text.withValues(alpha: 0.85),
                    ),
                    AppPill(
                      label: score.capo == 0 ? '标准定弦' : '变调夹 ${score.capo} 品',
                      icon: Icons.tune_rounded,
                      color: AppColors.text.withValues(alpha: 0.85),
                    ),
                    AppPill(
                      label: '$pathLabel · 调整',
                      icon: Icons.auto_awesome_rounded,
                      color: AppColors.amber,
                      onTap: () => showLightPathEditor(
                        context,
                        current: score.lightPath,
                        onSave: (path) => c.setLightPath(path),
                      ),
                    ),
                  ],
                ),
                if (!score.confirmed || score.unresolvedIssues > 0) ...[
                  const SizedBox(height: 14),
                  _ReviewBanner(
                    score: score,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => EditorScreen(score: score),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  child: GuitarTabView(
                    key: ValueKey(
                      '${score.id}-${score.updatedAt}-${score.lightPath.preset}-${score.updatedAt}',
                    ),
                    timeline: timeline,
                    tick: c.position,
                    onSeek: c.seek,
                    path: score.lightPath,
                    playing: c.playing,
                    showGuidance: c.settings.showGuidance,
                    lightOffsetTicks: timeline.millisToTick(
                      c.settings.lightOffsetMs,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(Icons.swipe_rounded, size: 13, color: AppColors.muted),
                    SizedBox(width: 6),
                    Text(
                      '左右滑动看谱 · 点按谱面任意处定位',
                      style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _TransportCard(
                  controller: c,
                  totalMs: totalMs,
                  totalTick: timeline.totalTicks.toDouble(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        icon: c.metroRunning
                            ? Icons.timer_rounded
                            : Icons.timer_outlined,
                        title: '节拍器',
                        value: c.metroRunning
                            ? '正在打拍'
                            : (c.settings.metronomeOn ? '随谱已开' : '独立练习'),
                        active: c.metroRunning || c.settings.metronomeOn,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const MetronomeScreen(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.graphic_eq_rounded,
                        title: '音色',
                        value: timbre.label,
                        active: true,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SoundScreen(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _NowCard(timeline: timeline, tick: c.position, score: score),
                const SizedBox(height: 16),
                _PracticeHook(
                  onTap: widget.onOpenPractice,
                  totalMs: totalMs,
                  timeline: timeline,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyLibrary(BuildContext context, AppController c) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.music_note_rounded,
                color: AppColors.amber,
                size: 52,
              ),
              const SizedBox(height: 16),
              Text('曲库还是空的', style: serifDisplay(context, size: 30)),
              const SizedBox(height: 8),
              const Text(
                '从文本六线谱开始，或手动新建第一份谱。',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('导入第一份谱'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onScan});
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: AppColors.amber,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38F3A83B),
              blurRadius: 16,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: const Icon(Icons.waves_rounded, color: AppColors.ink, size: 23),
      ),
      const SizedBox(width: 11),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tabloom', style: serifDisplay(context, size: 24)),
          const Text(
            '让光，替你数拍。',
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.muted,
              letterSpacing: 1.6,
            ),
          ),
        ],
      ),
      const Spacer(),
      AppPill(
        label: '离线可用',
        icon: Icons.offline_bolt_rounded,
        color: AppColors.teal,
      ),
      const SizedBox(width: 8),
      SoftIconButton(
        icon: Icons.add_rounded,
        onTap: onScan,
        tooltip: '导入或新建曲谱',
      ),
    ],
  );
}

class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner({required this.score, required this.onTap});
  final Score score;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TabloomCard(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    color: AppColors.amber.withValues(alpha: 0.10),
    borderColor: AppColors.amber.withValues(alpha: 0.35),
    radius: 16,
    onTap: onTap,
    child: Row(
      children: [
        const Icon(Icons.fact_check_outlined, color: AppColors.amber, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            score.unresolvedIssues > 0
                ? '这份谱有 ${score.unresolvedIssues} 处待校对，点这里核对'
                : '这份谱还没人工校对，确认后再跟弹更稳',
            style: const TextStyle(
              color: AppColors.amberSoft,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.amber,
          size: 20,
        ),
      ],
    ),
  );
}

class _TransportCard extends StatelessWidget {
  const _TransportCard({
    required this.controller,
    required this.totalMs,
    required this.totalTick,
  });
  final AppController controller;
  final int totalMs;
  final double totalTick;

  @override
  Widget build(BuildContext context) {
    final score = controller.activeScore!;
    return TabloomCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      radius: 24,
      child: Column(
        children: [
          _ProgressRow(
            controller: controller,
            totalMs: totalMs,
            totalTick: totalTick,
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _TransportIcon(
                label: '上一小节',
                icon: Icons.skip_previous_rounded,
                onTap: () => controller.stepMeasure(-1),
              ),
              _TransportIcon(
                label: '循环',
                icon: Icons.repeat_rounded,
                active: controller.loop,
                onTap: controller.toggleLoop,
              ),
              _PlayButton(
                playing: controller.playing,
                onTap: controller.togglePlay,
              ),
              _TransportIcon(
                label: '回到开头',
                icon: Icons.restart_alt_rounded,
                onTap: controller.stop,
              ),
              _TransportIcon(
                label: '下一小节',
                icon: Icons.skip_next_rounded,
                onTap: () => controller.stepMeasure(1),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Divider(height: 1, color: AppColors.line),
          const SizedBox(height: 12),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('TEMPO  /  速度'),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${score.bpm}',
                        style: serifDisplay(context, size: 31),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(left: 5, bottom: 5),
                        child: Text(
                          'BPM',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              SoftIconButton(
                icon: Icons.remove_rounded,
                onTap: score.bpm > 30
                    ? () => controller.setBpm(score.bpm - 2)
                    : null,
                tooltip: '慢一点',
              ),
              const SizedBox(width: 8),
              SoftIconButton(
                icon: Icons.add_rounded,
                onTap: score.bpm < 300
                    ? () => controller.setBpm(score.bpm + 2)
                    : null,
                tooltip: '快一点',
              ),
              const SizedBox(width: 8),
              _TapTempoButton(controller: controller),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProgressRow extends StatefulWidget {
  const _ProgressRow({
    required this.controller,
    required this.totalMs,
    required this.totalTick,
  });
  final AppController controller;
  final int totalMs;
  final double totalTick;

  @override
  State<_ProgressRow> createState() => _ProgressRowState();
}

class _ProgressRowState extends State<_ProgressRow> {
  double? _drag;
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final tl = c.timeline;
    return ValueListenableBuilder<double>(
      valueListenable: c.position,
      builder: (context, tick, _) {
        final safeMax = widget.totalTick <= 0 ? 1.0 : widget.totalTick;
        final value = (_drag ?? tick).clamp(0.0, safeMax);
        final ms = tl == null ? 0 : tl.tickToMillis(tick).round();
        String fmt(int m) =>
            '${(m ~/ 60000).toString().padLeft(2, '0')}:${((m ~/ 1000) % 60).toString().padLeft(2, '0')}';
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Row(
                children: [
                  Text(
                    fmt(ms),
                    style: const TextStyle(
                      color: AppColors.amberSoft,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    fmt(widget.totalMs),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3.5,
                activeTrackColor: AppColors.amber,
                inactiveTrackColor: AppColors.line,
                thumbColor: AppColors.amberSoft,
                overlayColor: AppColors.amber.withValues(alpha: 0.15),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                value: value,
                min: 0,
                max: safeMax,
                onChanged: (v) => setState(() => _drag = v),
                onChangeEnd: (v) async {
                  setState(() => _drag = null);
                  await c.seek(v);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onTap});
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: playing ? '暂停' : '播放',
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: playing ? AppColors.amberSoft : AppColors.amber,
          border: Border.all(
            color: AppColors.ink.withValues(alpha: 0.12),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.amber.withValues(alpha: playing ? 0.45 : 0.24),
              blurRadius: playing ? 24 : 16,
              spreadRadius: 1,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Icon(
          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          size: 34,
          color: AppColors.ink,
        ),
      ),
    ),
  );
}

class _TransportIcon extends StatelessWidget {
  const _TransportIcon({
    required this.icon,
    required this.onTap,
    required this.label,
    this.active = false,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            size: 22,
            color: active
                ? AppColors.amber
                : AppColors.text.withValues(alpha: 0.82),
          ),
        ),
      ),
    ),
  );
}

class _TapTempoButton extends StatefulWidget {
  const _TapTempoButton({required this.controller});
  final AppController controller;

  @override
  State<_TapTempoButton> createState() => _TapTempoButtonState();
}

class _TapTempoButtonState extends State<_TapTempoButton> {
  final List<DateTime> _taps = [];

  void _tap() {
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last).inMilliseconds > 1800) {
      _taps.clear();
    }
    _taps.add(now);
    if (_taps.length > 5) _taps.removeAt(0);
    if (_taps.length >= 2) {
      final diffs = <int>[];
      for (var i = 1; i < _taps.length; i++) {
        diffs.add(_taps[i].difference(_taps[i - 1]).inMilliseconds);
      }
      final avg = diffs.reduce((a, b) => a + b) / diffs.length;
      if (avg > 250) widget.controller.setBpm((60000 / avg).round());
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _tap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: _taps.isEmpty
            ? AppColors.surfaceHigh
            : AppColors.amber.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: _taps.isEmpty
              ? AppColors.line
              : AppColors.amber.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        'TAP',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: _taps.isEmpty ? AppColors.muted : AppColors.amber,
          letterSpacing: 1.2,
        ),
      ),
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.value,
    required this.active,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TabloomCard(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    radius: 18,
    onTap: onTap,
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: (active ? AppColors.amber : AppColors.muted).withValues(
              alpha: 0.12,
            ),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            icon,
            size: 18,
            color: active ? AppColors.amber : AppColors.muted,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.muted,
          size: 18,
        ),
      ],
    ),
  );
}

class _NowCard extends StatelessWidget {
  const _NowCard({
    required this.timeline,
    required this.tick,
    required this.score,
  });
  final CompiledTimeline timeline;
  final ValueListenable<double> tick;
  final Score score;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: tick,
    builder: (context, value, _) {
      final currentTick = value.round();
      final current = timeline.latestAtOrBefore(currentTick + 2);
      TimelineEvent? next;
      for (final e in timeline.events) {
        if (e.tick > currentTick + 2) {
          next = e;
          break;
        }
      }
      final chordDef = current?.chord == null
          ? null
          : ChordLibrary.byName(current!.chord!, custom: score.customChords);
      final chordText =
          chordDef?.name ??
          current?.chord ??
          (current == null ? '准备开始' : current.kind.label);
      final technique = current?.technique.label;
      final nextChord = next?.chord;
      final nextText = next == null
          ? '尾声'
          : (nextChord == null ? next.kind.label : '和弦 $nextChord');
      return TabloomCard(
        radius: 22,
        child: Row(
          children: [
            if (chordDef != null)
              ChordDiagram(
                chord: chordDef,
                width: 96,
                onPaper: false,
                showName: false,
              )
            else
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.line),
                ),
                child: Icon(
                  current == null
                      ? Icons.hourglass_empty_rounded
                      : Icons.music_note_rounded,
                  color: AppColors.amber,
                  size: 30,
                ),
              ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('正在发光'),
                  const SizedBox(height: 4),
                  Text(
                    chordText,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 5),
                  if (technique != null && technique != '普通音')
                    Text(
                      technique,
                      style: const TextStyle(
                        color: AppColors.amberSoft,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else
                    Text(
                      current?.lyric?.isNotEmpty == true
                          ? current!.lyric!
                          : (current == null
                                ? '轻点乐谱任意位置，从那里开始'
                                : (current.kind == EventKind.rest
                                      ? '这一拍留白，听见呼吸。'
                                      : '让指尖落在数字上。')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 13,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '接下来 · $nextText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _PracticeHook extends StatelessWidget {
  const _PracticeHook({
    required this.onTap,
    required this.totalMs,
    required this.timeline,
  });
  final VoidCallback onTap;
  final int totalMs;
  final CompiledTimeline timeline;

  @override
  Widget build(BuildContext context) => TabloomCard(
    radius: 22,
    color: AppColors.teal.withValues(alpha: 0.09),
    borderColor: AppColors.teal.withValues(alpha: 0.28),
    onTap: onTap,
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.teal.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.mic_rounded, color: AppColors.teal, size: 24),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('听听自己弹得怎么样', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                '麦克风跟弹 · 单音识别 · 约 ${(totalMs / 1000).round()} 秒',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const Icon(
          Icons.arrow_forward_rounded,
          color: AppColors.teal,
          size: 22,
        ),
      ],
    ),
  );
}
