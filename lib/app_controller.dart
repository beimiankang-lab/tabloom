import 'dart:async';

import 'package:flutter/foundation.dart';

import 'core/audio_service.dart';
import 'core/compiler.dart';
import 'core/repository.dart';
import 'core/seed.dart';
import 'models/models.dart';

class AppController extends ChangeNotifier {
  AppController(this.repo);

  final AppRepository repo;

  bool initialized = false;
  String? initError;
  bool _disposed = false;

  CompiledTimeline? _timeline;
  final ValueNotifier<double> position = ValueNotifier<double>(0);

  bool _playing = false;
  bool _loop = false;
  Timer? _timer;
  DateTime _anchorWall = DateTime.now();
  DateTime _lastNativeTickAt = DateTime.now();
  double _anchorTick = 0;
  int _playSerial = 0;
  StreamSubscription<AudioPosition>? _positionSub;

  bool _metroRunning = false;
  double _metroBpm = 100;
  int _metroBeats = 4;
  int _metroBeatUnit = 4;
  int _metroSubdivision = 1;
  bool _metroAccent = true;

  CompiledTimeline? get timeline => _timeline;
  Score? get activeScore {
    final id = repo.activeId;
    if (id == null) return null;
    for (final s in repo.scores) {
      if (s.id == id) return s;
    }
    return repo.scores.isEmpty ? null : repo.scores.first;
  }

  bool get playing => _playing;
  bool get loop => _loop;
  bool get metroRunning => _metroRunning;
  double get metroBpm => _metroBpm;
  int get metroBeats => _metroBeats;
  int get metroBeatUnit => _metroBeatUnit;
  int get metroSubdivision => _metroSubdivision;
  bool get metroAccent => _metroAccent;
  List<Score> get scores => repo.scores;
  AppSettings get settings => repo.settings;
  List<PracticeSession> get sessions => repo.sessions;

  double get currentTick => position.value;
  double get progress {
    final t = _timeline?.totalTicks ?? 0;
    return t <= 0 ? 0 : (currentTick / t).clamp(0.0, 1.0);
  }

  Future<void> init() async {
    try {
      await repo.init();
      if (repo.scores.isEmpty) {
        repo.scores = seedScores();
        repo.activeId = repo.scores.first.id;
        await repo.saveLibrary();
      }
      await AudioService.instance.attach();
      _positionSub = AudioService.instance.positions.listen(_onAudioPosition);
      _compileActive();
      position.value = _clampTick((activeScore?.lastTick ?? 0));
      initialized = true;
      if (_disposed) return;
      notifyListeners();
    } catch (e) {
      initError = '初始化失败：$e';
      initialized = true;
      if (!_disposed) notifyListeners();
    }
  }

  void _compileActive() {
    final score = activeScore;
    if (score == null) {
      _timeline = null;
      return;
    }
    _timeline = ScoreCompiler.compile(score);
  }

  double _clampTick(double value) {
    final total = _timeline?.totalTicks ?? 0;
    if (total <= 0) return 0;
    return value.clamp(0.0, total.toDouble());
  }

  Future<void> selectScore(String id) async {
    if (repo.activeId == id && _timeline != null) return;
    await _haltTransport();
    repo.activeId = id;
    _compileActive();
    position.value = _clampTick((activeScore?.lastTick ?? 0));
    await repo.saveLibrary();
    notifyListeners();
  }

  Future<void> _haltTransport() async {
    _playSerial++;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    try {
      await AudioService.instance.pause();
    } catch (_) {}
  }

  void _onAudioPosition(AudioPosition pos) {
    if (_disposed) return;
    if (pos.completed) {
      if (_playing) {
        _handleCompletion();
      }
      return;
    }
    if (pos.playing && _playing) {
      _lastNativeTickAt = DateTime.now();
      _anchorWall = _lastNativeTickAt;
      _anchorTick = pos.tick;
      position.value = _clampTick(pos.tick);
    }
  }

  void _handleCompletion() {
    _timer?.cancel();
    _timer = null;
    if (_loop) {
      final total = _timeline?.totalTicks ?? 0;
      if (total > 0) {
        _playing = false;
        position.value = 0;
        play();
        return;
      }
    }
    _playing = false;
    position.value = (_timeline?.totalTicks ?? 0).toDouble();
    _persistLastTick();
    notifyListeners();
  }

  Future<void> togglePlay() async {
    if (_playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    final tl = _timeline;
    if (!initialized || tl == null || tl.totalTicks <= 0 || _playing) return;
    if (_metroRunning) await stopMetronome();
    if (position.value >= tl.totalTicks - 0.5) position.value = 0;
    _playing = true;
    final serial = ++_playSerial;
    notifyListeners();
    try {
      await AudioService.instance.configure(
        timeline: tl,
        timbre: settings.timbre,
        metronome: settings.metronomeOn,
        bpm: tl.score.bpm.toDouble(),
        volume: settings.volume,
      );
      if (serial != _playSerial || !_playing) return;
      await AudioService.instance.play(fromTick: position.value);
    } catch (_) {}
    if (serial != _playSerial || !_playing) return;
    _anchorTick = position.value;
    _anchorWall = DateTime.now();
    _lastNativeTickAt = _anchorWall;
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _onFrame(),
    );
  }

  void _onFrame() {
    if (!_playing || _disposed) return;
    final tl = _timeline;
    if (tl == null) return;
    final now = DateTime.now();
    final elapsed = now.difference(_anchorWall).inMilliseconds;
    final estimated = _anchorTick + tl.millisToTick(elapsed);
    final total = tl.totalTicks.toDouble();
    if (estimated >= total) {
      position.value = total;
      // If the native synth stopped reporting (or is unavailable), let the
      // visual transport finish by itself after a short grace period.
      if (!AudioService.instance.available ||
          now.difference(_lastNativeTickAt).inMilliseconds > 450) {
        _handleCompletion();
      }
      return;
    }
    position.value = estimated.clamp(0.0, total);
  }

  Future<void> pause() async {
    if (!_playing) return;
    final tl = _timeline;
    if (tl != null) {
      final elapsed = DateTime.now().difference(_anchorWall).inMilliseconds;
      position.value = _clampTick(_anchorTick + tl.millisToTick(elapsed));
    }
    _playSerial++;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    await AudioService.instance.pause();
    _persistLastTick();
    if (!_disposed) notifyListeners();
  }

  Future<void> stop() async {
    _playSerial++;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    position.value = 0;
    await AudioService.instance.stop();
    _persistLastTick();
    if (!_disposed) notifyListeners();
  }

  Future<void> seek(double tick) async {
    final wasPlaying = _playing;
    if (wasPlaying) {
      _playSerial++;
      _playing = false;
      _timer?.cancel();
      _timer = null;
      await AudioService.instance.stop();
    }
    position.value = _clampTick(tick);
    _persistLastTick();
    if (!_disposed) notifyListeners();
    if (wasPlaying) await play();
  }

  Future<void> stepMeasure(int delta) async {
    final tl = _timeline;
    if (tl == null) return;
    final cur = currentTick;
    final measure = (cur / tl.ticksPerMeasure).floor();
    final next = (measure + delta).clamp(0, tl.score.measures.length - 1);
    await seek(next * tl.ticksPerMeasure.toDouble());
  }

  void toggleLoop() {
    _loop = !_loop;
    notifyListeners();
  }

  void _persistLastTick() {
    final s = activeScore;
    if (s == null) return;
    final updated = s.copyWith(
      lastTick: currentTick,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _replaceInMemory(updated);
    unawaited(repo.saveLibrary());
  }

  void _replaceInMemory(Score score) {
    final i = repo.scores.indexWhere((s) => s.id == score.id);
    if (i >= 0) repo.scores[i] = score;
  }

  Future<void> _restartIfPlaying(double tick) async {
    final wasPlaying = _playing;
    _playSerial++;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    try {
      await AudioService.instance.pause();
    } catch (_) {}
    position.value = _clampTick(tick);
    if (wasPlaying) await play();
  }

  Future<void> setBpm(int bpm) async {
    final s = activeScore;
    if (s == null) return;
    final next = bpm.clamp(30, 240);
    if (next == s.bpm) return;
    final tick = currentTick;
    final updated = s.copyWith(
      bpm: next,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _replaceInMemory(updated);
    repo.activeId = updated.id;
    _compileActive();
    position.value = _clampTick(tick);
    notifyListeners();
    await repo.saveLibrary();
    await _restartIfPlaying(position.value);
  }

  Future<void> setTimbre(String timbre) async {
    repo.settings = repo.settings.copyWith(timbre: timbre);
    await repo.saveLibrary();
    notifyListeners();
    await _restartIfPlaying(currentTick);
  }

  Future<void> setMetronome(bool enabled) async {
    repo.settings = repo.settings.copyWith(metronomeOn: enabled);
    await repo.saveLibrary();
    await AudioService.instance.setMetronome(enabled);
    notifyListeners();
  }

  Future<void> _startNativeMetronome() async {
    try {
      await AudioService.instance.startMetronome(
        bpm: _metroBpm,
        beats: _metroBeats,
        beatUnit: _metroBeatUnit,
        subdivision: _metroSubdivision,
        accent: _metroAccent,
        volume: settings.volume,
      );
    } catch (_) {}
  }

  Future<void> startMetronome({
    double? bpm,
    int? beats,
    int? beatUnit,
    int? subdivision,
    bool? accent,
  }) async {
    if (bpm != null) _metroBpm = bpm.clamp(30, 300);
    if (beats != null) _metroBeats = beats.clamp(1, 12);
    if (beatUnit != null) _metroBeatUnit = beatUnit.clamp(2, 16);
    if (subdivision != null) _metroSubdivision = subdivision.clamp(1, 4);
    if (accent != null) _metroAccent = accent;
    if (_playing) await pause();
    _metroRunning = true;
    if (!_disposed) notifyListeners();
    await _startNativeMetronome();
  }

  Future<void> updateMetronome({
    double? bpm,
    int? beats,
    int? beatUnit,
    int? subdivision,
    bool? accent,
  }) async {
    if (bpm != null) _metroBpm = bpm.clamp(30, 300);
    if (beats != null) _metroBeats = beats.clamp(1, 12);
    if (beatUnit != null) _metroBeatUnit = beatUnit.clamp(2, 16);
    if (subdivision != null) _metroSubdivision = subdivision.clamp(1, 4);
    if (accent != null) _metroAccent = accent;
    if (!_disposed) notifyListeners();
    if (_metroRunning) await _startNativeMetronome();
  }

  Future<void> stopMetronome() async {
    if (!_metroRunning) return;
    _metroRunning = false;
    if (!_disposed) notifyListeners();
    await AudioService.instance.stopMetronome();
  }

  Future<void> setVolume(double volume) async {
    final v = volume.clamp(0.0, 1.0);
    repo.settings = repo.settings.copyWith(volume: v);
    await AudioService.instance.setVolume(v);
    notifyListeners();
  }

  Future<void> commitVolume() => repo.saveLibrary();

  Future<void> updateSettings(AppSettings value) async {
    repo.settings = value;
    await repo.saveLibrary();
    notifyListeners();
  }

  Future<void> setLightPath(LightPath path, {bool persist = true}) async {
    final s = activeScore;
    if (s == null) return;
    final updated = s.copyWith(
      lightPath: path,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _replaceInMemory(updated);
    if (persist) await repo.saveLibrary();
    notifyListeners();
  }

  Future<void> saveEditedScore(Score edited, {bool activate = true}) async {
    _playSerial++;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    try {
      await AudioService.instance.stop();
    } catch (_) {}
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = edited.copyWith(
      updatedAt: now,
      createdAt: edited.createdAt == 0 ? now : edited.createdAt,
    );
    final i = repo.scores.indexWhere((s) => s.id == updated.id);
    if (i >= 0) {
      repo.scores[i] = updated;
    } else {
      repo.scores.add(updated);
    }
    if (activate) {
      repo.activeId = updated.id;
      _compileActive();
      position.value = 0;
    }
    await repo.saveLibrary();
    if (!_disposed) notifyListeners();
  }

  Future<void> deleteScore(String id) async {
    if (repo.activeId == id) {
      await _haltTransport();
    }
    await repo.deleteScore(id);
    _compileActive();
    position.value = _clampTick((activeScore?.lastTick ?? 0));
    if (!_disposed) notifyListeners();
  }

  Future<void> markReviewed() async {
    final s = activeScore;
    if (s == null) return;
    final updated = s.copyWith(
      confirmed: true,
      issues: s.issues
          .map((e) => e.copyWith(resolved: true))
          .toList(growable: false),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await saveEditedScore(updated);
  }

  Future<void> addSession(PracticeSession session) async {
    await repo.addSession(session);
    if (!_disposed) notifyListeners();
  }

  Future<void> clearSessions() async {
    await repo.clearSessions();
    if (!_disposed) notifyListeners();
  }

  Score? scoreById(String id) {
    for (final s in repo.scores) {
      if (s.id == id) return s;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (_metroRunning) unawaited(AudioService.instance.stopMetronome());
    _positionSub?.cancel();
    position.dispose();
    super.dispose();
  }
}
