import 'dart:async';

import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// A complete standalone metronome, separate from the optional click that can
/// accompany a score. It keeps time even when no song is open.
class MetronomeScreen extends StatefulWidget {
  const MetronomeScreen({super.key});

  @override
  State<MetronomeScreen> createState() => _MetronomeScreenState();
}

class _MetronomeScreenState extends State<MetronomeScreen> {
  AppController? _c;

  int _bpm = 100;
  int _beats = 4;
  int _beatUnit = 4;
  int _subdivision = 1;
  bool _accent = true;
  bool _running = false;

  Timer? _uiTimer;
  DateTime? _startedAt;
  int _activeBeat = -1;
  bool _pulseOn = false;
  final List<DateTime> _taps = <DateTime>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final c = AppScope.of(context);
    _c = c;
    _bpm = c.metroBpm.round();
    _beats = c.metroBeats;
    _beatUnit = c.metroBeatUnit;
    _subdivision = c.metroSubdivision;
    _accent = c.metroAccent;
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    final c = _c;
    if (_running && c != null) unawaited(c.stopMetronome());
    super.dispose();
  }

  void _startTicker() {
    _uiTimer?.cancel();
    _startedAt = DateTime.now();
    _activeBeat = -1;
    _pulseOn = false;
    _uiTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || !_running) return;
      final start = _startedAt;
      if (start == null) return;
      final beatMs = 60000.0 / _bpm * 4.0 / _beatUnit;
      final elapsed = DateTime.now().difference(start).inMilliseconds;
      final index = (elapsed / beatMs).floor() % _beats;
      final within = (elapsed % beatMs) / beatMs;
      final on = within < 0.3;
      if (index != _activeBeat || on != _pulseOn) {
        setState(() {
          _activeBeat = index;
          _pulseOn = on;
        });
      }
    });
  }

  void _stopTicker() {
    _uiTimer?.cancel();
    _uiTimer = null;
    _startedAt = null;
    _activeBeat = -1;
    _pulseOn = false;
  }

  Future<void> _toggle() async {
    final c = _c;
    if (c == null) return;
    if (_running) {
      setState(() {
        _running = false;
        _stopTicker();
      });
      await c.stopMetronome();
      return;
    }
    _taps.clear();
    setState(() => _running = true);
    _startTicker();
    await c.startMetronome(
      bpm: _bpm.toDouble(),
      beats: _beats,
      beatUnit: _beatUnit,
      subdivision: _subdivision,
      accent: _accent,
    );
  }

  Future<void> _update({
    int? bpm,
    int? beats,
    int? beatUnit,
    int? subdivision,
    bool? accent,
  }) async {
    final c = _c;
    if (c == null) return;
    setState(() {
      if (bpm != null) _bpm = bpm;
      if (beats != null) _beats = beats;
      if (beatUnit != null) _beatUnit = beatUnit;
      if (subdivision != null) _subdivision = subdivision;
      if (accent != null) _accent = accent;
    });
    await c.updateMetronome(
      bpm: _bpm.toDouble(),
      beats: _beats,
      beatUnit: _beatUnit,
      subdivision: _subdivision,
      accent: _accent,
    );
    if (_running && mounted) _startTicker();
  }

  void _tapTempo() {
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last).inMilliseconds > 2200) {
      _taps.clear();
    }
    _taps.add(now);
    if (_taps.length > 7) _taps.removeAt(0);
    if (_taps.length < 2) return;
    var total = 0;
    for (var i = 1; i < _taps.length; i++) {
      total += _taps[i].difference(_taps[i - 1]).inMilliseconds;
    }
    final avg = total / (_taps.length - 1);
    if (avg <= 0) return;
    final bpm = (60000 / avg).round().clamp(30, 300);
    _update(bpm: bpm);
  }

  String _subdivisionLabel(int value) {
    switch (value) {
      case 1:
        return '1× 拍';
      case 2:
        return '2× 八分';
      case 3:
        return '3× 三连音';
      default:
        return '4× 十六分';
    }
  }

  String get _accentLabel =>
      '${_beats == 1 ? '单拍' : '第 1 拍重音'} · ${_subdivisionLabel(_subdivision)}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('节拍器'),
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHero(),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: _tapTempo,
                        icon: const Icon(Icons.touch_app_rounded, size: 18),
                        label: const Text('Tap 定速'),
                      ),
                      const SizedBox(width: 8),
                      const Flexible(
                        child: Text(
                          '轻点 2 次以上，按平均间隔定速',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildBeats(),
                  const SizedBox(height: 14),
                  _buildTimeSignature(),
                  const SizedBox(height: 12),
                  _buildSubdivision(),
                  const SizedBox(height: 12),
                  _buildAccent(),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                      backgroundColor: _running
                          ? AppColors.teal
                          : AppColors.amber,
                      foregroundColor: _running
                          ? const Color(0xFF04231E)
                          : const Color(0xFF241707),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: _toggle,
                    icon: Icon(
                      _running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      size: 26,
                    ),
                    label: Text(
                      _running ? '停下节拍器' : '开始打拍',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _running ? '正在打拍；离开此页会自动停下。' : '不打开曲谱也能独立使用；点击音由本机实时合成。',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.line),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceHigh.withValues(alpha: 0.9),
            AppColors.surface,
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StepButton(
                icon: Icons.remove_rounded,
                label: '减 1 BPM',
                onTap: () => _update(bpm: (_bpm - 1).clamp(30, 300)),
              ),
              const SizedBox(width: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 90),
                width: 164,
                height: 164,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _pulseOn
                      ? AppColors.amber.withValues(alpha: 0.18)
                      : AppColors.bg.withValues(alpha: 0.62),
                  border: Border.all(
                    color: _pulseOn ? AppColors.amber : AppColors.line,
                    width: _pulseOn ? 3 : 1,
                  ),
                  boxShadow: _pulseOn
                      ? [
                          BoxShadow(
                            color: AppColors.amber.withValues(alpha: 0.22),
                            blurRadius: 36,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$_bpm',
                      style: serifDisplay(
                        context,
                        size: 62,
                        color: _pulseOn ? AppColors.amberSoft : AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'BPM',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        letterSpacing: 2.6,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _StepButton(
                icon: Icons.add_rounded,
                label: '加 1 BPM',
                onTap: () => _update(bpm: (_bpm + 1).clamp(30, 300)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Slider(
            value: _bpm.toDouble(),
            min: 30,
            max: 300,
            divisions: 270,
            label: '$_bpm BPM',
            onChanged: (value) => setState(() => _bpm = value.round()),
            onChangeEnd: (value) => _update(bpm: value.round()),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '30 · 慢练',
                  style: TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                Text(
                  '300 · 快速',
                  style: TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBeats() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '拍点',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$_beats/$_beatUnit · ${_subdivisionLabel(_subdivision)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.amberSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: List.generate(_beats, (i) {
              final active = _running && _activeBeat == i;
              final first = i == 0;
              final lit = active && _pulseOn;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 80),
                width: lit ? 34 : 26,
                height: lit ? 34 : 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: lit
                      ? (first && _accent ? AppColors.amber : AppColors.teal)
                      : (first && _accent
                            ? AppColors.amber.withValues(alpha: 0.16)
                            : AppColors.surfaceHigh),
                  border: Border.all(
                    color: lit
                        ? (first && _accent
                              ? AppColors.amberSoft
                              : AppColors.teal)
                        : (first && _accent
                              ? AppColors.amber.withValues(alpha: 0.6)
                              : AppColors.line),
                    width: lit ? 2 : 1,
                  ),
                ),
                child: Center(
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: lit ? AppColors.ink : AppColors.muted,
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          Text(
            _accentLabel,
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSignature() {
    const options = <(int, int)>[(2, 4), (3, 4), (4, 4), (6, 8), (12, 8)];
    return _Panel(
      title: '拍号',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in options)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _ChoicePill(
                  label: '${item.$1}/${item.$2}',
                  selected: _beats == item.$1 && _beatUnit == item.$2,
                  onTap: () => _update(beats: item.$1, beatUnit: item.$2),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubdivision() {
    return _Panel(
      title: '细分',
      hint: _subdivision == 1
          ? '每拍一声'
          : (_subdivision == 3 ? '三连音：一拍三等分' : '每拍 $_subdivision 个点击'),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 1; i <= 4; i++)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _ChoicePill(
                  label: _subdivisionLabel(i),
                  selected: _subdivision == i,
                  onTap: () => _update(subdivision: i),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccent() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '第一拍重音',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  _accent ? '重拍更高、更响，听清每小节从哪里开始。' : '所有拍点保持同一个音色和音量。',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _accent,
            onChanged: (value) => _update(accent: value),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.surfaceHigh,
        shape: const CircleBorder(side: BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, color: AppColors.text),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, this.hint, required this.child});

  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (hint != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hint!,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: AppColors.surfaceHigh,
      selectedColor: AppColors.amber,
      labelStyle: TextStyle(
        color: selected ? AppColors.ink : AppColors.muted,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      side: BorderSide(color: selected ? AppColors.amber : AppColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    );
  }
}
