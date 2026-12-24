import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_controller.dart';
import '../core/audio_service.dart';
import '../core/compiler.dart';
import '../core/mic_service.dart';
import '../core/practice_engine.dart';
import '../core/repository.dart';
import '../core/tuner.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _PracticeStage { idle, countIn, running, done }

class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key});

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  final MicService _mic = MicService();
  final Stopwatch _watch = Stopwatch();
  final ValueNotifier<PitchReading?> _reading = ValueNotifier<PitchReading?>(
    null,
  );

  _PracticeStage _stage = _PracticeStage.idle;
  PracticeEngine? _engine;
  CompiledTimeline? _runTimeline;
  PracticeSummary? _summary;
  PracticeSession? _lastSession;
  bool _saved = false;
  bool _tunerOn = false;
  bool _micBusy = false;
  int _runSerial = 0;
  int _countBeat = 0;
  int _countBeats = 4;
  double _beatMs = 500;
  int _lastBeatPlayed = 0;
  int _lastEmittedMidi = -1;
  int _lastEmittedAt = -100000;
  int? _candidateMidi;
  int _stableFrames = 0;
  Grade? _feedbackGrade;
  String _feedbackText = '准备好琴，听预备拍，然后跟着光弹。';
  String? _micError;
  Timer? _countTimer;
  Timer? _tickTimer;
  List<int> _pcm = <int>[];

  @override
  void dispose() {
    _runSerial++;
    _countTimer?.cancel();
    _tickTimer?.cancel();
    _watch.stop();
    unawaited(_mic.stop());
    _reading.dispose();
    super.dispose();
  }

  double get _nowMs => _watch.elapsedMilliseconds.toDouble();

  Future<bool> _ensureMic() async {
    if (await _mic.ensurePermission()) return true;
    if (!mounted) return false;
    setState(
      () => _micError = _mic.lastError ?? '没有拿到麦克风权限，请到系统设置里为本应用打开“麦克风”。',
    );
    return false;
  }

  Future<void> _toggleTuner() async {
    if (_micBusy ||
        _stage == _PracticeStage.running ||
        _stage == _PracticeStage.countIn) {
      return;
    }
    if (_tunerOn) {
      await _stopMic();
      if (!mounted) return;
      setState(() => _tunerOn = false);
      return;
    }
    setState(() {
      _micBusy = true;
      _micError = null;
    });
    final ok = await _ensureMic();
    if (!ok) {
      if (mounted) setState(() => _micBusy = false);
      return;
    }
    _pcm = <int>[];
    _resetPitchState();
    final serial = ++_runSerial;
    final started = await _mic.start(
      onData: (chunk) => _onChunk(chunk, serial, tuner: true),
      onError: (error) {
        if (mounted && serial == _runSerial) {
          setState(() {
            _tunerOn = false;
            _micError = error;
          });
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _micBusy = false;
      _tunerOn = started;
      if (!started) _micError = _mic.lastError ?? '无法开始收音';
    });
    if (!started) _reading.value = null;
  }

  Future<void> _stopMic() async {
    await _mic.stop();
    _reading.value = null;
    _pcm = <int>[];
    _resetPitchState();
  }

  void _resetPitchState() {
    _candidateMidi = null;
    _stableFrames = 0;
    _lastEmittedMidi = -1;
    _lastEmittedAt = -100000;
  }

  Future<void> _startPractice() async {
    if (_micBusy ||
        _stage == _PracticeStage.countIn ||
        _stage == _PracticeStage.running) {
      return;
    }
    final c = AppScope.of(context);
    final tl = c.timeline;
    final score = c.activeScore;
    if (tl == null || score == null) {
      showAppToast(context, '先在曲库里选一首曲谱');
      return;
    }
    final targets = buildPracticeTargets(tl);
    if (targets.isEmpty) {
      showAppToast(context, '这首谱还没有可发声的音符，先去校对里加入至少一个音符');
      return;
    }
    if (c.playing) await c.pause();
    if (!mounted) return;
    setState(() {
      _micBusy = true;
      _micError = null;
      _summary = null;
      _lastSession = null;
      _saved = false;
    });
    final ok = await _ensureMic();
    if (!ok) {
      if (mounted) setState(() => _micBusy = false);
      return;
    }
    // The tuner stream and the practice detector never run together.
    await _stopMic();
    if (!mounted) return;
    _runSerial++;
    _runTimeline = tl;
    _engine = PracticeEngine(
      timeline: tl,
      toleranceMs: c.settings.toleranceMs,
      offsetMs: c.settings.guideOffsetMs,
    );
    _beatMs = 60000.0 / score.bpm * (tl.ticksPerBeat / kTicksPerQuarter);
    _countBeats = score.beats.clamp(2, 6);
    _countBeat = 0;
    _lastBeatPlayed = 0;
    _feedbackGrade = null;
    _feedbackText = '预备，听拍子…';
    _tunerOn = false;
    _watch.reset();
    _pcm = <int>[];
    _resetPitchState();
    setState(() {
      _stage = _PracticeStage.countIn;
      _micBusy = false;
    });
    _playCountIn();
  }

  void _playCountIn() {
    _countTimer?.cancel();
    final serial = _runSerial;
    void tick() {
      if (!mounted || serial != _runSerial || _stage != _PracticeStage.countIn) {
        return;
      }
      final accent = _countBeat == 0;
      unawaited(AudioService.instance.click(accent: accent));
      _countBeat++;
      if (_countBeat >= _countBeats) {
        _countTimer?.cancel();
        _beginRunning(serial);
      } else if (mounted) {
        setState(() {});
      }
    }

    tick();
    _countTimer = Timer.periodic(
      Duration(milliseconds: math.max(180, _beatMs.round())),
      (_) => tick(),
    );
  }

  Future<void> _beginRunning(int serial) async {
    if (!mounted || serial != _runSerial) return;
    _pcm = <int>[];
    _resetPitchState();
    _lastBeatPlayed = 0;
    final started = await _mic.start(
      onData: (chunk) => _onChunk(chunk, serial),
      onError: (error) => _onMicFailure(error, serial),
    );
    if (!mounted || serial != _runSerial) return;
    if (!started) {
      _abortToIdle(_mic.lastError ?? '无法开始收音');
      return;
    }
    _watch
      ..reset()
      ..start();
    setState(() {
      _stage = _PracticeStage.running;
      _feedbackText = '开始！跟着节奏弹';
      _micError = null;
    });
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => _onTick(serial),
    );
  }

  void _onMicFailure(String error, int serial) {
    if (!mounted || serial != _runSerial) return;
    if (_stage == _PracticeStage.running || _stage == _PracticeStage.countIn) {
      _abortToIdle(error);
    } else if (_tunerOn) {
      setState(() {
        _tunerOn = false;
        _micError = error;
      });
    }
  }

  void _abortToIdle(String message) {
    _runSerial++;
    _countTimer?.cancel();
    _tickTimer?.cancel();
    _watch.stop();
    unawaited(_mic.stop());
    _reading.value = null;
    if (!mounted) return;
    setState(() {
      _stage = _PracticeStage.idle;
      _feedbackText = '本次没有开始计时，调整后再试一次。';
      _micError = message;
    });
  }

  void _onTick(int serial) {
    if (!mounted || serial != _runSerial || _stage != _PracticeStage.running) {
      return;
    }
    final tl = _runTimeline;
    final engine = _engine;
    if (tl == null || engine == null) return;
    final now = _nowMs;
    if (AppScope.of(context).settings.metronomeOn) {
      final beat = (now / _beatMs).floor();
      if (beat > _lastBeatPlayed && beat > 0) {
        _lastBeatPlayed = beat;
        unawaited(
          AudioService.instance.click(accent: beat % tl.score.beats == 0),
        );
      }
    }
    final update = engine.advance(now);
    if (update.feedback.isNotEmpty) _applyFeedback(update.feedback.last);
    final offset = engine.offsetMs;
    final endMs =
        tl.totalMillis + engine.toleranceMs + 650 + math.max(0, offset);
    if (now >= endMs) _finishPractice();
  }

  void _onChunk(Uint8List chunk, int serial, {bool tuner = false}) {
    if (!mounted || serial != _runSerial) return;
    if (tuner && !_tunerOn) return;
    if (!tuner && _stage != _PracticeStage.running) return;
    _pcm.addAll(chunk);
    while (_pcm.length >= MicService.frameSamples * 2 * 2) {
      final frame = _pcm.sublist(0, MicService.frameSamples * 2);
      _pcm.removeRange(0, MicService.frameSamples * 2 ~/ 2);
      _processFrame(frame, tuner: tuner);
    }
  }

  void _processFrame(List<int> bytes, {required bool tuner}) {
    final samples = List<double>.generate(MicService.frameSamples, (i) {
      var s = bytes[i * 2] | (bytes[i * 2 + 1] << 8);
      if (s >= 0x8000) s -= 0x10000;
      return s / 32768.0;
    });
    final reading = PitchDetector.detect(
      samples,
      MicService.sampleRate,
      threshold: 0.45,
    );
    _reading.value = reading;
    if (tuner) return;
    if (_engine == null || _stage != _PracticeStage.running) return;
    if (reading == null || reading.clarity < 0.55) {
      _stableFrames = 0;
      _candidateMidi = null;
      return;
    }
    if (_candidateMidi == reading.midi) {
      _stableFrames++;
    } else {
      _candidateMidi = reading.midi;
      _stableFrames = 1;
    }
    final now = _nowMs.round();
    final sameRecent =
        reading.midi == _lastEmittedMidi && now - _lastEmittedAt < 300;
    if (_stableFrames >= 2 && !sameRecent) {
      _lastEmittedMidi = reading.midi;
      _lastEmittedAt = now;
      final update = _engine!.addDetection(
        DetectedNote(
          midi: reading.midi,
          timestampMs: _nowMs,
          confidence: reading.clarity,
          source: 'mic',
        ),
      );
      if (update.feedback.isNotEmpty) _applyFeedback(update.feedback.last);
    }
  }

  void _applyFeedback(PracticeFeedback feedback) {
    if (!mounted) return;
    final c = AppScope.of(context);
    if (c.settings.haptics) {
      if (feedback.grade == Grade.perfect || feedback.grade == Grade.good) {
        unawaited(HapticFeedback.selectionClick());
      } else {
        unawaited(HapticFeedback.mediumImpact());
      }
    }
    setState(() {
      _feedbackGrade = feedback.grade;
      _feedbackText = switch (feedback.grade) {
        Grade.perfect => '好准！就是这个音',
        Grade.good => '跟上了，再稳一点',
        Grade.miss => feedback.message ?? '漏掉了这个音',
        Grade.wrong => '这个音不在当前乐句里，听听参考音再找准位置',
      };
    });
  }

  Future<void> _finishPractice({bool aborted = false}) async {
    if (_stage != _PracticeStage.running && _stage != _PracticeStage.countIn) {
      return;
    }
    final engine = _engine;
    final tl = _runTimeline;
    final serial = _runSerial;
    _tickTimer?.cancel();
    _countTimer?.cancel();
    _watch.stop();
    await _stopMic();
    if (!mounted || serial != _runSerial) return;
    if (engine == null || tl == null) {
      _abortToIdle('练习异常结束，请重试');
      return;
    }
    final summary = engine.finish(aborted ? 0 : _nowMs);
    final c = AppScope.of(context);
    final score = tl.score;
    final duration = aborted ? 0 : _nowMs.round();
    final session = PracticeSession(
      id: 'session-${DateTime.now().millisecondsSinceEpoch}',
      scoreId: score.id,
      scoreTitle: score.title,
      startedAt: DateTime.now().millisecondsSinceEpoch - duration,
      durationMs: duration,
      totalNotes: summary.total,
      perfect: summary.perfect,
      good: summary.good,
      missed: summary.missed,
      wrong: summary.wrong,
      maxCombo: summary.maxCombo,
      shownGuidance: c.settings.showGuidance,
      usedMetronome: c.settings.metronomeOn,
      calibrationMs: c.settings.guideOffsetMs,
      timbre: c.settings.timbre,
    );
    var saved = false;
    if (!aborted && c.settings.autoRecord) {
      try {
        await c.addSession(session);
        saved = true;
      } catch (_) {
        saved = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _stage = aborted ? _PracticeStage.idle : _PracticeStage.done;
      _summary = aborted ? null : summary;
      _lastSession = aborted ? null : session;
      _saved = saved;
      _feedbackGrade = null;
      _feedbackText = aborted ? '练习已中止。' : '这一段弹完了，看看耳朵和手指配合得怎么样。';
    });
  }

  Future<void> _saveCurrentSession() async {
    final session = _lastSession;
    if (session == null || _saved) return;
    final c = AppScope.of(context);
    try {
      await c.addSession(session);
      if (!mounted) return;
      setState(() => _saved = true);
      showAppToast(context, '已记入练习记录');
    } catch (_) {
      if (mounted) showAppToast(context, '保存记录失败，请稍后再试');
    }
  }

  void _resetToIdle() {
    if (_stage != _PracticeStage.done) return;
    setState(() {
      _stage = _PracticeStage.idle;
      _summary = null;
      _lastSession = null;
      _saved = false;
      _feedbackGrade = null;
      _feedbackText = '准备好琴，听预备拍，然后跟着光弹。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final score = c.activeScore;
    final tl = _runTimeline ?? c.timeline;
    final targets = tl == null ? <PracticeTarget>[] : buildPracticeTargets(tl);
    return PageScaffold(
      title: '跟弹纠错',
      subtitle: '把琴声交给麦克风，让耳朵多一个帮手',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 36),
        children: [
          _buildHero(c, score, tl, targets),
          const SizedBox(height: 14),
          _buildControl(c),
          if (_stage == _PracticeStage.running) ...[
            const SizedBox(height: 14),
            _buildLiveFeedback(c),
          ],
          if (_stage == _PracticeStage.done && _summary != null) ...[
            const SizedBox(height: 14),
            _buildSummaryCard(c),
          ],
          const SizedBox(height: 14),
          _buildMicCard(c),
          const SizedBox(height: 12),
          const _PracticeNote(),
        ],
      ),
    );
  }

  Widget _buildHero(
    AppController c,
    Score? score,
    CompiledTimeline? tl,
    List<PracticeTarget> targets,
  ) {
    return TabloomCard(
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
      color: AppColors.teal.withValues(alpha: 0.09),
      borderColor: AppColors.teal.withValues(alpha: 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.hearing_rounded,
                  color: AppColors.teal,
                  size: 23,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      score?.title ?? '还没有选曲谱',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16.5,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      score == null
                          ? '到“曲库”里选一首曲谱再来'
                          : '${score.artist}  ·  ${score.bpm} BPM  ·  ${score.beats}/${score.beatUnit}  ·  ${score.keyName} 调',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 8,
            runSpacing: 7,
            children: [
              _TinyChip(
                icon: Icons.my_library_music_rounded,
                label: '${targets.length} 个目标音',
              ),
              const _TinyChip(icon: Icons.mic_none_rounded, label: '麦克风只在本机分析'),
              if (score != null && !score.confirmed)
                const _TinyChip(
                  icon: Icons.rate_review_outlined,
                  label: '草稿谱，先校对',
                  warm: true,
                ),
            ],
          ),
          if (score != null && !score.confirmed) ...[
            const SizedBox(height: 10),
            const Text(
              '注意：这是一份尚未确认的草稿或自动识别谱。若音高判断与你的弹法对不上，请先到“校对曲谱”检查弦号、品位与节奏；别让错谱影响你的耳朵。',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11.5,
                height: 1.55,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildControl(AppController c) {
    final running = _stage == _PracticeStage.running;
    final counting = _stage == _PracticeStage.countIn;
    final done = _stage == _PracticeStage.done;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _micBusy || counting
                ? null
                : running
                ? () => _finishPractice()
                : done
                ? _resetToIdle
                : _startPractice,
            icon: Icon(
              _micBusy
                  ? Icons.hourglass_top_rounded
                  : running
                  ? Icons.stop_circle_outlined
                  : done
                  ? Icons.refresh_rounded
                  : counting
                  ? Icons.timer_outlined
                  : Icons.mic_rounded,
              size: 20,
            ),
            label: Text(
              _micBusy
                  ? '正在准备麦克风…'
                  : counting
                  ? '预备拍 $_countBeat / $_countBeats'
                  : running
                  ? '结束并结算'
                  : done
                  ? '收起结果，再练一次'
                  : '开始跟弹 · 预备 $_countBeats 拍',
            ),
          ),
        ),
        if (counting) ...[
          const SizedBox(height: 7),
          TextButton(
            onPressed: () => _finishPractice(aborted: true),
            child: const Text('取消预备拍'),
          ),
        ],
        if (_stage == _PracticeStage.idle && !_micBusy) ...[
          const SizedBox(height: 6),
          Text(
            '建议戴一只耳机听参考音，避免扬声器的声音被麦克风误判为你的弹奏。',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLiveFeedback(AppController c) {
    final tl = _runTimeline;
    final engine = _engine;
    if (tl == null || engine == null) return const SizedBox.shrink();
    final now = _nowMs;
    PracticeTarget? upcoming;
    for (final r in engine.results) {
      if (r.pending) {
        upcoming = r.target;
        break;
      }
    }
    final progress = (now / tl.totalMillis).clamp(0.0, 1.0);
    final gradeColor = switch (_feedbackGrade) {
      Grade.perfect => AppColors.amber,
      Grade.good => AppColors.teal,
      Grade.miss || Grade.wrong => AppColors.rose,
      null => AppColors.muted,
    };
    final guideOn = c.settings.showGuidance;
    return TabloomCard(
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 16),
      borderColor: (upcoming == null
          ? AppColors.line
          : AppColors.amber.withValues(alpha: 0.4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _StatPill(
                label: '连击',
                value: '${engine.combo}',
                color: AppColors.amber,
              ),
              const SizedBox(width: 8),
              _StatPill(
                label: '最高连击',
                value: '${engine.maxCombo}',
                color: AppColors.teal,
              ),
              const SizedBox(width: 8),
              _StatPill(
                label: '偏差音',
                value: '${engine.wrongCount}',
                color: AppColors.rose,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (guideOn && upcoming != null) ...[
            Text(
              '接下来',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  upcoming.midis.map(midiName).join('  +  '),
                  style: const TextStyle(
                    color: AppColors.amberSoft,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '第 ${(upcoming.tick / tl.ticksPerMeasure).floor() + 1} 小节',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (upcoming.isGroup) ...[
              const SizedBox(height: 4),
              const Text(
                '和弦/扫弦：至少 60% 的音同时命中才算通过（实际上检测会受泛音与扫弦先后影响）。',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.3,
                  height: 1.45,
                ),
              ),
            ],
          ] else if (!guideOn) ...[
            const Text(
              '引导提示已关闭',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 4),
            const Text(
              '凭记忆弹奏。可以在“设置”里打开“显示目标音与和弦提示”。',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ] else ...[
            const Text(
              '最后几个音啦，坚持住',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ],
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              color: AppColors.amber,
              backgroundColor: AppColors.line,
            ),
          ),
          const SizedBox(height: 13),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: gradeColor.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _feedbackGrade == Grade.perfect
                      ? Icons.auto_awesome_rounded
                      : _feedbackGrade == Grade.good
                      ? Icons.thumb_up_alt_outlined
                      : _feedbackGrade == null
                      ? Icons.graphic_eq_rounded
                      : Icons.record_voice_over_outlined,
                  color: gradeColor,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _feedbackText,
                    style: TextStyle(
                      color: _feedbackGrade == null
                          ? AppColors.muted
                          : AppColors.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<PitchReading?>(
            valueListenable: _reading,
            builder: (_, reading, _) => Row(
              children: [
                const Icon(Icons.mic_rounded, color: AppColors.muted, size: 16),
                const SizedBox(width: 5),
                const Text(
                  '麦克风听到：',
                  style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                ),
                Expanded(
                  child: Text(
                    reading == null
                        ? '等待琴声…'
                        : '${reading.noteName}  ·  ${reading.frequency.toStringAsFixed(1)} Hz  ·  ${reading.cents >= 0 ? '+' : ''}${reading.cents.toStringAsFixed(0)} 音分',
                    style: TextStyle(
                      color: reading == null
                          ? AppColors.muted
                          : AppColors.amberSoft,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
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

  Widget _buildSummaryCard(AppController c) {
    final s = _summary!;
    final session = _lastSession;
    final accuracyColor = s.accuracy >= 85
        ? AppColors.teal
        : (s.accuracy >= 60 ? AppColors.amber : AppColors.rose);
    return TabloomCard(
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 16),
      color: accuracyColor.withValues(alpha: 0.08),
      borderColor: accuracyColor.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.insights_rounded,
                color: AppColors.amber,
                size: 21,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '这一次的表现',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              Text(
                '${s.accuracy}%',
                style: TextStyle(
                  color: accuracyColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 25,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.hits == s.total
                ? '整段都跟上了，注意保持音色和节奏的稳定。'
                : (s.total == 0
                      ? '没有可判定的音符。'
                      : '${s.hits} / ${s.total} 个目标音命中。看漏掉与偏差的类型，下一次只改一个小地方。'),
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatPill(
                label: '很准',
                value: '${s.perfect}',
                color: AppColors.amber,
              ),
              _StatPill(label: '跟上', value: '${s.good}', color: AppColors.teal),
              _StatPill(
                label: '漏音',
                value: '${s.missed}',
                color: AppColors.rose,
              ),
              _StatPill(
                label: '偏差音',
                value: '${s.wrong}',
                color: AppColors.rose,
              ),
              _StatPill(
                label: '最高连击',
                value: '${s.maxCombo}',
                color: AppColors.amberSoft,
              ),
            ],
          ),
          if (session != null) ...[
            const SizedBox(height: 10),
            Text(
              '用时 ${(session.durationMs / 1000).toStringAsFixed(1)} 秒 · 容差 ${c.settings.toleranceMs} ms · 偏移 ${c.settings.guideOffsetMs >= 0 ? '+' : ''}${c.settings.guideOffsetMs} ms',
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
          ],
          if (session != null && !c.settings.autoRecord) ...[
            const SizedBox(height: 11),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _saved ? null : _saveCurrentSession,
                icon: Icon(
                  _saved ? Icons.check_rounded : Icons.bookmark_add_outlined,
                  size: 18,
                ),
                label: Text(_saved ? '已记入练习记录' : '保存这次练习记录'),
              ),
            ),
          ] else if (_saved) ...[
            const SizedBox(height: 7),
            const Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.teal,
                  size: 16,
                ),
                SizedBox(width: 6),
                Text(
                  '已保存到“记录”',
                  style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMicCard(AppController c) {
    final busy =
        _stage == _PracticeStage.running || _stage == _PracticeStage.countIn;
    return TabloomCard(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.graphic_eq_rounded,
                  color: AppColors.teal,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '麦克风音高测试 · 先调准弦',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      busy ? '跟弹进行中，麦克风正在听你的琴' : '单音拨弦，看它能不能听准',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11.4,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: busy || _micBusy ? null : _toggleTuner,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(_tunerOn ? '关闭' : '听一下'),
              ),
            ],
          ),
          if (_micError != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.rose.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _micError!,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 11.8,
                  height: 1.5,
                ),
              ),
            ),
          ],
          const SizedBox(height: 11),
          ValueListenableBuilder<PitchReading?>(
            valueListenable: _reading,
            builder: (_, reading, _) {
              final active =
                  reading != null &&
                  (_tunerOn || _stage == _PracticeStage.running);
              final target = reading == null
                  ? null
                  : nearestTunerTarget(reading.midi);
              final inTune =
                  reading != null &&
                  reading.cents.abs() <= 12 &&
                  target != null &&
                  target.midi == reading.midi;
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    Icon(
                      active
                          ? Icons.multitrack_audio_rounded
                          : Icons.mic_off_outlined,
                      color: active
                          ? (inTune ? AppColors.teal : AppColors.amber)
                          : AppColors.muted,
                      size: 23,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            active
                                ? reading.noteName
                                : (_tunerOn ? '正在听…拨一根弦试试' : '麦克风未开启'),
                            style: TextStyle(
                              color: active
                                  ? AppColors.amberSoft
                                  : AppColors.muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            active
                                ? '${target!.string} 弦附近 · ${reading.frequency.toStringAsFixed(1)} Hz · ${reading.cents >= 0 ? '+' : ''}${reading.cents.toStringAsFixed(0)} 音分${inTune ? ' · 音准不错' : ''}'
                                : '只在点击“听一下”或开始跟弹后才采集声音；不上传、不保存录音。',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11.3,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (active)
                      SizedBox(
                        width: 42,
                        child: LinearProgressIndicator(
                          value: reading.clarity.clamp(0.0, 1.0),
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(4),
                          color: inTune ? AppColors.teal : AppColors.amber,
                          backgroundColor: AppColors.line,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(11),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 10.8),
        ),
      ],
    ),
  );
}

class _TinyChip extends StatelessWidget {
  const _TinyChip({required this.icon, required this.label, this.warm = false});
  final IconData icon;
  final String label;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final color = warm ? AppColors.amber : AppColors.teal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: warm ? AppColors.amberSoft : AppColors.teal,
              fontSize: 10.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PracticeNote extends StatelessWidget {
  const _PracticeNote();

  @override
  Widget build(BuildContext context) => const Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(Icons.info_outline_rounded, color: AppColors.muted, size: 16),
      SizedBox(width: 7),
      Expanded(
        child: Text(
          '自动评分只依据麦克风收到的基频起点和预设节奏，不等于人类老师对音色、力度、指法的判断。它最适合单音旋律与分解和弦；扫弦、拍弦、击勾弦、滑音等复合音可能只被部分识别。需要更精确时，请使用节拍器与“听参考音”逐句核对。',
          style: TextStyle(color: AppColors.muted, fontSize: 11.4, height: 1.6),
        ),
      ),
    ],
  );
}
