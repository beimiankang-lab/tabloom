import 'dart:math' as math;

const int kTicksPerQuarter = 960;
const int kTicksPerSixteenth = 240;
const List<int> kStandardTuning = [40, 45, 50, 55, 59, 64];
const Object _unset = Object();

double midiToFreq(num midi) => 440.0 * math.pow(2, (midi - 69) / 12.0);

enum EventKind { note, rest, strum, pick, percussion, mute }

enum Technique {
  none,
  hammerOn,
  pullOff,
  slideUp,
  slideDown,
  bendHalf,
  bendFull,
  bendRelease,
  vibrato,
  harmonic,
  palmMute,
  choke,
  tap,
}

Technique parseTechnique(Object? value) {
  final name = value?.toString();
  for (final t in Technique.values) {
    if (t.name == name) return t;
  }
  return Technique.none;
}

EventKind parseEventKind(Object? value) {
  final name = value?.toString();
  for (final k in EventKind.values) {
    if (k.name == name) return k;
  }
  return EventKind.note;
}

extension TechniqueLabel on Technique {
  String get label => switch (this) {
    Technique.none => '普通音',
    Technique.hammerOn => '击弦 H',
    Technique.pullOff => '勾弦 P',
    Technique.slideUp => '上滑音 /',
    Technique.slideDown => '下滑音 \\',
    Technique.bendHalf => '半音推弦 ½',
    Technique.bendFull => '全音推弦 1',
    Technique.bendRelease => '推弦释放',
    Technique.vibrato => '揉弦 ~',
    Technique.harmonic => '泛音 ◇',
    Technique.palmMute => '掌闷音 PM',
    Technique.choke => '切音',
    Technique.tap => '点弦 T',
  };

  String get badge => switch (this) {
    Technique.none => '',
    Technique.hammerOn => 'H',
    Technique.pullOff => 'P',
    Technique.slideUp => '/',
    Technique.slideDown => '\\',
    Technique.bendHalf => '½',
    Technique.bendFull => '↑',
    Technique.bendRelease => '↕',
    Technique.vibrato => '~',
    Technique.harmonic => '◇',
    Technique.palmMute => 'PM',
    Technique.choke => '×',
    Technique.tap => 'T',
  };
}

extension EventKindLabel on EventKind {
  String get label => switch (this) {
    EventKind.note => '音符',
    EventKind.rest => '休止',
    EventKind.strum => '扫弦',
    EventKind.pick => '分解 / 拨弦',
    EventKind.percussion => '打板 / 拍弦',
    EventKind.mute => '切音 / 止音',
  };
}

class GuitarNote {
  const GuitarNote({
    required this.string,
    required this.fret,
    this.technique = Technique.none,
    this.toFret,
  });

  /// 1 is the high E string, 6 is the low E string — exactly like printed TAB.
  final int string;
  final int fret;
  final Technique technique;

  /// Optional destination for a slide / bend. For bends, the distance is
  /// interpreted by the technique: half = 1 semitone, full = 2 semitones.
  final int? toFret;

  Map<String, dynamic> toJson() => {
    'string': string,
    'fret': fret,
    'technique': technique.name,
    if (toFret != null) 'toFret': toFret,
  };

  factory GuitarNote.fromJson(Map<String, dynamic> json) => GuitarNote(
    string: ((json['string'] as num?)?.toInt() ?? 1).clamp(1, 6),
    fret: ((json['fret'] as num?)?.toInt() ?? 0).clamp(-1, 24),
    technique: parseTechnique(json['technique']),
    toFret: (json['toFret'] as num?)?.toInt(),
  );

  GuitarNote copyWith({
    int? string,
    int? fret,
    Technique? technique,
    Object? toFret = _unset,
  }) => GuitarNote(
    string: string ?? this.string,
    fret: fret ?? this.fret,
    technique: technique ?? this.technique,
    toFret: identical(toFret, _unset) ? this.toFret : toFret as int?,
  );
}

class TabEvent {
  const TabEvent({
    required this.kind,
    required this.tick,
    required this.duration,
    this.notes = const [],
    this.chord,
    this.direction,
    this.label,
    this.lyric,
    this.technique = Technique.none,
  });

  /// Tick offset from the beginning of its measure.
  final int tick;
  final int duration;
  final EventKind kind;
  final List<GuitarNote> notes;
  final String? chord;
  final String? direction;
  final String? label;
  final String? lyric;
  final Technique technique;

  bool get sounds =>
      kind == EventKind.note ||
      kind == EventKind.strum ||
      kind == EventKind.pick;

  TabEvent copyWith({
    EventKind? kind,
    int? tick,
    int? duration,
    List<GuitarNote>? notes,
    Object? chord = _unset,
    Object? direction = _unset,
    Object? label = _unset,
    Object? lyric = _unset,
    Technique? technique,
  }) => TabEvent(
    kind: kind ?? this.kind,
    tick: tick ?? this.tick,
    duration: duration ?? this.duration,
    notes: notes ?? this.notes,
    chord: identical(chord, _unset) ? this.chord : chord as String?,
    direction: identical(direction, _unset)
        ? this.direction
        : direction as String?,
    label: identical(label, _unset) ? this.label : label as String?,
    lyric: identical(lyric, _unset) ? this.lyric : lyric as String?,
    technique: technique ?? this.technique,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'tick': tick,
    'duration': duration,
    'notes': notes.map((e) => e.toJson()).toList(),
    if (chord != null) 'chord': chord,
    if (direction != null) 'direction': direction,
    if (label != null) 'label': label,
    if (lyric != null) 'lyric': lyric,
    'technique': technique.name,
  };

  factory TabEvent.fromJson(Map<String, dynamic> json) => TabEvent(
    kind: parseEventKind(json['kind']),
    tick: ((json['tick'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
    duration: ((json['duration'] as num?)?.toInt() ?? kTicksPerQuarter).clamp(
      30,
      1 << 30,
    ),
    notes: ((json['notes'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => GuitarNote.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false),
    chord: json['chord']?.toString(),
    direction: json['direction']?.toString(),
    label: json['label']?.toString(),
    lyric: json['lyric']?.toString(),
    technique: parseTechnique(json['technique']),
  );
}

class Measure {
  const Measure({
    this.events = const [],
    this.repeatStart = false,
    this.repeatEnd,
  });

  final List<TabEvent> events;

  /// For a simple, non-nested repeat: mark the opening measure and put the total
  /// number of plays on the closing measure (2 = play the section twice).
  final bool repeatStart;
  final int? repeatEnd;

  Map<String, dynamic> toJson() => {
    'events': events.map((e) => e.toJson()).toList(),
    if (repeatStart) 'repeatStart': true,
    if (repeatEnd != null) 'repeatEnd': repeatEnd,
  };

  factory Measure.fromJson(Map<String, dynamic> json) => Measure(
    events: ((json['events'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => TabEvent.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false),
    repeatStart: json['repeatStart'] == true,
    repeatEnd: (json['repeatEnd'] as num?)?.toInt(),
  );

  Measure copyWith({
    List<TabEvent>? events,
    bool? repeatStart,
    Object? repeatEnd = _unset,
  }) => Measure(
    events: events ?? this.events,
    repeatStart: repeatStart ?? this.repeatStart,
    repeatEnd: identical(repeatEnd, _unset)
        ? this.repeatEnd
        : repeatEnd as int?,
  );
}

class ChordDef {
  const ChordDef({
    required this.name,
    required this.frets,
    required this.quality,
    required this.root,
    this.baseFret = 1,
    this.isCustom = false,
  });

  final String name;

  /// Low E → high E. -1 = do not play, 0 = open, positive = absolute fret.
  final List<int> frets;
  final String quality;
  final String root;
  final int baseFret;
  final bool isCustom;

  Map<String, dynamic> toJson() => {
    'name': name,
    'frets': frets,
    'quality': quality,
    'root': root,
    'baseFret': baseFret,
    'isCustom': isCustom,
  };

  factory ChordDef.fromJson(Map<String, dynamic> json) => ChordDef(
    name: json['name']?.toString() ?? 'C',
    frets: ((json['frets'] as List?) ?? const [0, 0, 0, 0, 0, 0])
        .map((e) => (e as num).toInt())
        .toList(growable: false),
    quality: json['quality']?.toString() ?? 'custom',
    root: json['root']?.toString() ?? '',
    baseFret: (json['baseFret'] as num?)?.toInt() ?? 1,
    isCustom: json['isCustom'] == true,
  );
}

class LightPoint {
  const LightPoint(this.x, this.y);
  final double x;
  final double y;

  Map<String, dynamic> toJson() => {'x': x, 'y': y};
  factory LightPoint.fromJson(Map<String, dynamic> json) => LightPoint(
    ((json['x'] as num?)?.toDouble() ?? 0).clamp(0.0, 1.0),
    ((json['y'] as num?)?.toDouble() ?? 0).clamp(0.0, 1.0),
  );
}

class LightPath {
  const LightPath({required this.preset, required this.points});

  final String preset;
  final List<LightPoint> points;

  bool get isSweep => preset == 'sweep';

  static const sweep = LightPath(
    preset: 'sweep',
    points: [LightPoint(0.04, 0.55), LightPoint(0.96, 0.55)],
  );
  static const diagonal = LightPath(
    preset: 'diagonal',
    points: [LightPoint(0.05, 0.30), LightPoint(0.95, 0.74)],
  );
  static const wave = LightPath(
    preset: 'wave',
    points: [
      LightPoint(0.05, 0.54),
      LightPoint(0.19, 0.32),
      LightPoint(0.33, 0.68),
      LightPoint(0.48, 0.34),
      LightPoint(0.63, 0.70),
      LightPoint(0.79, 0.36),
      LightPoint(0.95, 0.55),
    ],
  );

  static LightPath fromPreset(String preset) => switch (preset) {
    'diagonal' => diagonal,
    'wave' => wave,
    'sweep' => sweep,
    _ => LightPath(
      preset: 'custom',
      points: const [
        LightPoint(0.06, 0.5),
        LightPoint(0.5, 0.35),
        LightPoint(0.94, 0.6),
      ],
    ),
  };

  LightPath copyWith({String? preset, List<LightPoint>? points}) =>
      LightPath(preset: preset ?? this.preset, points: points ?? this.points);

  /// Constant-speed (arc-length) sampling along the polyline; t is 0..1.
  LightPoint sample(double t) {
    final safe = points.length < 2
        ? const [LightPoint(0.04, 0.5), LightPoint(0.96, 0.5)]
        : points;
    final clamped = t.clamp(0.0, 1.0);
    if (clamped <= 0) return safe.first;
    if (clamped >= 1) return safe.last;
    final lengths = <double>[];
    var total = 0.0;
    for (var i = 1; i < safe.length; i++) {
      final d = math.sqrt(
        math.pow(safe[i].x - safe[i - 1].x, 2) +
            math.pow(safe[i].y - safe[i - 1].y, 2),
      );
      lengths.add(d);
      total += d;
    }
    if (total <= 0) return safe.first;
    var remaining = clamped * total;
    for (var i = 0; i < lengths.length; i++) {
      if (remaining <= lengths[i] || i == lengths.length - 1) {
        final local = lengths[i] <= 0
            ? 0.0
            : (remaining / lengths[i]).clamp(0.0, 1.0);
        return LightPoint(
          safe[i].x + (safe[i + 1].x - safe[i].x) * local,
          safe[i].y + (safe[i + 1].y - safe[i].y) * local,
        );
      }
      remaining -= lengths[i];
    }
    return safe.last;
  }

  Map<String, dynamic> toJson() => {
    'preset': preset,
    'points': points.map((e) => e.toJson()).toList(),
  };

  factory LightPath.fromJson(Map<String, dynamic>? json) {
    if (json == null) return sweep;
    final pts = ((json['points'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => LightPoint.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
    final preset = json['preset']?.toString() ?? 'sweep';
    if (pts.length >= 2) return LightPath(preset: preset, points: pts);
    return fromPreset(preset);
  }
}

class ReviewIssue {
  const ReviewIssue({
    required this.id,
    required this.message,
    this.isWarning = true,
    this.resolved = false,
    this.page,
  });

  final String id;
  final String message;
  final bool isWarning;
  final bool resolved;
  final int? page;

  ReviewIssue copyWith({bool? resolved}) => ReviewIssue(
    id: id,
    message: message,
    isWarning: isWarning,
    resolved: resolved ?? this.resolved,
    page: page,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'message': message,
    'isWarning': isWarning,
    'resolved': resolved,
    if (page != null) 'page': page,
  };

  factory ReviewIssue.fromJson(Map<String, dynamic> json) => ReviewIssue(
    id: json['id']?.toString() ?? '',
    message: json['message']?.toString() ?? '',
    isWarning: json['isWarning'] != false,
    resolved: json['resolved'] == true,
    page: (json['page'] as num?)?.toInt(),
  );
}

class Score {
  const Score({
    required this.id,
    required this.title,
    required this.artist,
    required this.bpm,
    required this.beats,
    required this.beatUnit,
    required this.keyName,
    required this.tuning,
    required this.measures,
    required this.lightPath,
    this.capo = 0,
    this.source = '原创练习',
    this.issues = const [],
    this.customChords = const [],
    this.confirmed = false,
    this.lastTick = 0,
    this.sourcePath,
    this.sourcePage,
    this.sourceText,
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  final String id;
  final String title;
  final String artist;
  final String source;
  final int bpm;
  final int beats;
  final int beatUnit;
  final String keyName;

  /// MIDI numbers from low E to high E.
  final List<int> tuning;
  final int capo;
  final List<Measure> measures;
  final LightPath lightPath;
  final List<ReviewIssue> issues;
  final List<ChordDef> customChords;
  final bool confirmed;
  final double lastTick;
  final String? sourcePath;
  final int? sourcePage;
  final String? sourceText;
  final int createdAt;
  final int updatedAt;

  int get ticksPerMeasure => kTicksPerQuarter * 4 * beats ~/ beatUnit;
  int get totalTicks => ticksPerMeasure * measures.length;
  int get measureCount => measures.length;

  Iterable<TabEvent> get allEvents sync* {
    for (final m in measures) {
      yield* m.events;
    }
  }

  int get noteCount => allEvents
      .where((e) => e.kind == EventKind.note)
      .fold(0, (sum, e) => sum + e.notes.length);

  int get unresolvedIssues =>
      issues.where((e) => !e.resolved && e.isWarning).length;

  Score copyWith({
    String? id,
    String? title,
    String? artist,
    String? source,
    int? bpm,
    int? beats,
    int? beatUnit,
    String? keyName,
    List<int>? tuning,
    int? capo,
    List<Measure>? measures,
    LightPath? lightPath,
    List<ReviewIssue>? issues,
    List<ChordDef>? customChords,
    bool? confirmed,
    double? lastTick,
    Object? sourcePath = _unset,
    Object? sourcePage = _unset,
    Object? sourceText = _unset,
    int? createdAt,
    int? updatedAt,
  }) => Score(
    id: id ?? this.id,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    source: source ?? this.source,
    bpm: bpm ?? this.bpm,
    beats: beats ?? this.beats,
    beatUnit: beatUnit ?? this.beatUnit,
    keyName: keyName ?? this.keyName,
    tuning: tuning ?? this.tuning,
    capo: capo ?? this.capo,
    measures: measures ?? this.measures,
    lightPath: lightPath ?? this.lightPath,
    issues: issues ?? this.issues,
    customChords: customChords ?? this.customChords,
    confirmed: confirmed ?? this.confirmed,
    lastTick: lastTick ?? this.lastTick,
    sourcePath: identical(sourcePath, _unset)
        ? this.sourcePath
        : sourcePath as String?,
    sourcePage: identical(sourcePage, _unset)
        ? this.sourcePage
        : sourcePage as int?,
    sourceText: identical(sourceText, _unset)
        ? this.sourceText
        : sourceText as String?,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'id': id,
    'title': title,
    'artist': artist,
    'source': source,
    'bpm': bpm,
    'beats': beats,
    'beatUnit': beatUnit,
    'keyName': keyName,
    'tuning': tuning,
    'capo': capo,
    'measures': measures.map((e) => e.toJson()).toList(),
    'lightPath': lightPath.toJson(),
    'issues': issues.map((e) => e.toJson()).toList(),
    'customChords': customChords.map((e) => e.toJson()).toList(),
    'confirmed': confirmed,
    'lastTick': lastTick,
    if (sourcePath != null) 'sourcePath': sourcePath,
    if (sourcePage != null) 'sourcePage': sourcePage,
    if (sourceText != null) 'sourceText': sourceText,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };

  factory Score.fromJson(Map<String, dynamic> json) => Score(
    id: json['id']?.toString() ?? '',
    title: json['title']?.toString() ?? '未命名曲谱',
    artist: json['artist']?.toString() ?? '未知作者',
    source: json['source']?.toString() ?? '本地曲谱',
    bpm: ((json['bpm'] as num?)?.toInt() ?? 80).clamp(30, 300),
    beats: ((json['beats'] as num?)?.toInt() ?? 4).clamp(1, 16),
    beatUnit: ((json['beatUnit'] as num?)?.toInt() ?? 4).clamp(1, 16),
    keyName: json['keyName']?.toString() ?? 'C',
    tuning: ((json['tuning'] as List?) ?? kStandardTuning)
        .map((e) => (e as num).toInt())
        .toList(growable: false),
    capo: (json['capo'] as num?)?.toInt() ?? 0,
    measures: ((json['measures'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Measure.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false),
    lightPath: LightPath.fromJson(
      json['lightPath'] == null
          ? null
          : Map<String, dynamic>.from(json['lightPath'] as Map),
    ),
    issues: ((json['issues'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => ReviewIssue.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false),
    customChords: ((json['customChords'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => ChordDef.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false),
    confirmed: json['confirmed'] == true,
    lastTick: (json['lastTick'] as num?)?.toDouble() ?? 0,
    sourcePath: json['sourcePath']?.toString(),
    sourcePage: (json['sourcePage'] as num?)?.toInt(),
    sourceText: json['sourceText']?.toString(),
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
  );
}

List<TabEvent> sortedEvents(Iterable<TabEvent> events) {
  final list = events.toList();
  list.sort((a, b) => a.tick.compareTo(b.tick));
  return list;
}
