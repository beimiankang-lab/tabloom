import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

class AppSettings {
  const AppSettings({
    this.timbre = 'steel',
    this.metronomeOn = true,
    this.volume = 0.78,
    this.autoRecord = true,
    this.haptics = true,
    this.showGuidance = true,
    this.guideOffsetMs = 0,
    this.toleranceMs = 180,
    this.lightOffsetMs = 0,
  });

  final String timbre;
  final bool metronomeOn;
  final double volume;
  final bool autoRecord;
  final bool haptics;
  final bool showGuidance;
  final int guideOffsetMs;
  final int toleranceMs;

  /// Shifts the light earlier (negative) or later (positive) without changing
  /// audio timing. Forwarded to the practice clock as well.
  final int lightOffsetMs;

  AppSettings copyWith({
    String? timbre,
    bool? metronomeOn,
    double? volume,
    bool? autoRecord,
    bool? haptics,
    bool? showGuidance,
    int? guideOffsetMs,
    int? toleranceMs,
    int? lightOffsetMs,
  }) => AppSettings(
    timbre: timbre ?? this.timbre,
    metronomeOn: metronomeOn ?? this.metronomeOn,
    volume: volume ?? this.volume,
    autoRecord: autoRecord ?? this.autoRecord,
    haptics: haptics ?? this.haptics,
    showGuidance: showGuidance ?? this.showGuidance,
    guideOffsetMs: guideOffsetMs ?? this.guideOffsetMs,
    toleranceMs: toleranceMs ?? this.toleranceMs,
    lightOffsetMs: lightOffsetMs ?? this.lightOffsetMs,
  );

  Map<String, dynamic> toJson() => {
    'timbre': timbre,
    'metronomeOn': metronomeOn,
    'volume': volume,
    'autoRecord': autoRecord,
    'haptics': haptics,
    'showGuidance': showGuidance,
    'guideOffsetMs': guideOffsetMs,
    'toleranceMs': toleranceMs,
    'lightOffsetMs': lightOffsetMs,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    timbre: json['timbre']?.toString() ?? 'steel',
    metronomeOn: json['metronomeOn'] != false,
    volume: ((json['volume'] as num?)?.toDouble() ?? 0.78).clamp(0.0, 1.0),
    autoRecord: json['autoRecord'] != false,
    haptics: json['haptics'] != false,
    showGuidance: json['showGuidance'] != false,
    guideOffsetMs: (json['guideOffsetMs'] as num?)?.toInt() ?? 0,
    toleranceMs: ((json['toleranceMs'] as num?)?.toInt() ?? 180).clamp(80, 500),
    lightOffsetMs: (json['lightOffsetMs'] as num?)?.toInt() ?? 0,
  );
}

class PracticeSession {
  const PracticeSession({
    required this.id,
    required this.scoreId,
    required this.scoreTitle,
    required this.startedAt,
    required this.durationMs,
    required this.totalNotes,
    required this.perfect,
    required this.good,
    required this.missed,
    required this.wrong,
    required this.maxCombo,
    required this.shownGuidance,
    required this.usedMetronome,
    required this.calibrationMs,
    this.timbre = 'steel',
  });

  final String id;
  final String scoreId;
  final String scoreTitle;
  final int startedAt;
  final int durationMs;
  final int totalNotes;
  final int perfect;
  final int good;
  final int missed;
  final int wrong;
  final int maxCombo;
  final bool shownGuidance;
  final bool usedMetronome;
  final int calibrationMs;
  final String timbre;

  int get hits => perfect + good;
  int get accuracy => totalNotes <= 0 ? 0 : ((hits / totalNotes) * 100).round();

  Map<String, dynamic> toJson() => {
    'id': id,
    'scoreId': scoreId,
    'scoreTitle': scoreTitle,
    'startedAt': startedAt,
    'durationMs': durationMs,
    'totalNotes': totalNotes,
    'perfect': perfect,
    'good': good,
    'missed': missed,
    'wrong': wrong,
    'maxCombo': maxCombo,
    'shownGuidance': shownGuidance,
    'usedMetronome': usedMetronome,
    'calibrationMs': calibrationMs,
    'timbre': timbre,
  };

  factory PracticeSession.fromJson(Map<String, dynamic> json) =>
      PracticeSession(
        id: json['id']?.toString() ?? '',
        scoreId: json['scoreId']?.toString() ?? '',
        scoreTitle: json['scoreTitle']?.toString() ?? '未命名曲谱',
        startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
        totalNotes: (json['totalNotes'] as num?)?.toInt() ?? 0,
        perfect: (json['perfect'] as num?)?.toInt() ?? 0,
        good: (json['good'] as num?)?.toInt() ?? 0,
        missed: (json['missed'] as num?)?.toInt() ?? 0,
        wrong: (json['wrong'] as num?)?.toInt() ?? 0,
        maxCombo: (json['maxCombo'] as num?)?.toInt() ?? 0,
        shownGuidance: json['shownGuidance'] == true,
        usedMetronome: json['usedMetronome'] == true,
        calibrationMs: (json['calibrationMs'] as num?)?.toInt() ?? 0,
        timbre: json['timbre']?.toString() ?? 'steel',
      );
}

class AppRepository {
  AppRepository({this._rootOverride});

  final Directory? _rootOverride;
  late Directory root;
  List<Score> scores = [];
  List<PracticeSession> sessions = [];
  AppSettings settings = const AppSettings();
  String? activeId;
  bool initialized = false;
  bool recoveredFromCorruption = false;

  File get _libraryFile => File(p.join(root.path, 'library.json'));
  File get _sessionsFile => File(p.join(root.path, 'sessions.json'));
  Directory get sourcesDir => Directory(p.join(root.path, 'sources'));

  Future<void> init() async {
    if (initialized) return;
    root =
        _rootOverride ??
        Directory(
          p.join((await getApplicationDocumentsDirectory()).path, 'tabloom'),
        );
    await root.create(recursive: true);
    await sourcesDir.create(recursive: true);
    await _loadLibrary();
    await _loadSessions();
    initialized = true;
  }

  Future<void> _loadLibrary() async {
    try {
      if (!await _libraryFile.exists()) return;
      final raw = jsonDecode(await _libraryFile.readAsString());
      if (raw is! Map) return;
      final m = Map<String, dynamic>.from(raw);
      scores = ((m['scores'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Score.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty && e.measures.isNotEmpty)
          .toList();
      activeId = m['activeId']?.toString();
      if (m['settings'] is Map) {
        settings = AppSettings.fromJson(
          Map<String, dynamic>.from(m['settings'] as Map),
        );
      }
      if (activeId == null || !scores.any((s) => s.id == activeId)) {
        activeId = scores.isEmpty ? null : scores.first.id;
      }
    } catch (_) {
      recoveredFromCorruption = true;
      // Keep the unreadable file for manual recovery instead of silently
      // overwriting it on the next save.
      if (await _libraryFile.exists()) {
        final backup = File(
          p.join(
            root.path,
            'library.corrupt.${DateTime.now().millisecondsSinceEpoch}.json',
          ),
        );
        try {
          await _libraryFile.copy(backup.path);
        } catch (_) {}
      }
    }
  }

  Future<void> _loadSessions() async {
    try {
      if (!await _sessionsFile.exists()) return;
      final raw = jsonDecode(await _sessionsFile.readAsString());
      if (raw is! Map) return;
      final m = Map<String, dynamic>.from(raw);
      sessions = ((m['sessions'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => PracticeSession.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      recoveredFromCorruption = true;
      sessions = [];
    }
  }

  Future<void> _writeAtomic(File dest, String content) async {
    final tmp = File('${dest.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    if (await dest.exists()) {
      await dest.delete();
    }
    await tmp.rename(dest.path);
  }

  Future<void> saveLibrary() async {
    if (!initialized) return;
    await _writeAtomic(
      _libraryFile,
      const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': 1,
        'activeId': activeId,
        'settings': settings.toJson(),
        'scores': scores.map((e) => e.toJson()).toList(),
      }),
    );
  }

  Future<void> saveSessions() async {
    if (!initialized) return;
    await _writeAtomic(
      _sessionsFile,
      const JsonEncoder.withIndent(
        ' ',
      ).convert({'sessions': sessions.map((e) => e.toJson()).toList()}),
    );
  }

  Future<void> upsertScore(Score score) async {
    final i = scores.indexWhere((s) => s.id == score.id);
    if (i >= 0) {
      scores[i] = score;
    } else {
      scores.add(score);
    }
    activeId = score.id;
    await saveLibrary();
  }

  Future<void> deleteScore(String id) async {
    scores.removeWhere((s) => s.id == id);
    if (activeId == id) {
      activeId = scores.isEmpty ? null : scores.first.id;
    }
    await saveLibrary();
  }

  Future<void> saveSettings(AppSettings value) async {
    settings = value;
    await saveLibrary();
  }

  Future<void> addSession(PracticeSession session) async {
    sessions.insert(0, session);
    if (sessions.length > 200) sessions = sessions.sublist(0, 200);
    await saveSessions();
  }

  Future<void> clearSessions() async {
    sessions = [];
    await saveSessions();
  }

  /// Copies a picked PDF/image/text file into the app's private sources folder
  /// so the library keeps working after the picker's temporary cache is gone.
  Future<String> importSource(String path) async {
    final src = File(path);
    if (!await src.exists()) return path;
    final safeName = p
        .basename(path)
        .replaceAll(RegExp(r'[^A-Za-z0-9._\-一-龥]'), '_');
    final dest = File(
      p.join(
        sourcesDir.path,
        '${DateTime.now().millisecondsSinceEpoch}_$safeName',
      ),
    );
    await src.copy(dest.path);
    return dest.path;
  }
}
