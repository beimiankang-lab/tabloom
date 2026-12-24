import '../models/models.dart';
import 'chords.dart';

GuitarNote _n(
  int string,
  int fret, {
  Technique technique = Technique.none,
  int? toFret,
}) => GuitarNote(
  string: string,
  fret: fret,
  technique: technique,
  toFret: toFret,
);

TabEvent _e(
  int tick,
  int duration,
  EventKind kind,
  List<GuitarNote> notes, {
  String? chord,
  String? direction,
  String? label,
  String? lyric,
}) => TabEvent(
  kind: kind,
  tick: tick,
  duration: duration,
  notes: notes,
  chord: chord,
  direction: direction,
  label: label,
  lyric: lyric,
);

List<GuitarNote> chordNotes(String name) {
  final chord = ChordLibrary.byName(name);
  if (chord == null) return const [];
  final out = <GuitarNote>[];
  for (var i = 0; i < chord.frets.length; i++) {
    if (chord.frets[i] < 0) continue;
    out.add(_n(6 - i, chord.frets[i]));
  }
  return out;
}

List<GuitarNote> _strum(String chord, {Technique technique = Technique.none}) =>
    chordNotes(
      chord,
    ).map((n) => n.copyWith(technique: technique)).toList(growable: false);

/// A gentle finger-picked study in G with hammer-ons, a pull-off, a slide and a
/// harmonic. It is an original exercise written for this app.
Score buildMorningGrain() {
  final measures = <Measure>[
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(6, 3)], chord: 'G'),
        _e(480, 480, EventKind.pick, [_n(4, 0)]),
        _e(960, 480, EventKind.pick, [_n(3, 0)]),
        _e(1440, 480, EventKind.pick, [_n(2, 0)]),
        _e(1920, 480, EventKind.pick, [_n(1, 3)]),
        _e(2400, 480, EventKind.pick, [_n(2, 0)]),
        _e(2880, 480, EventKind.pick, [_n(3, 0)]),
        _e(3360, 480, EventKind.pick, [_n(4, 0)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(6, 0)], chord: 'Em'),
        _e(480, 480, EventKind.pick, [_n(4, 2)]),
        _e(960, 480, EventKind.pick, [_n(3, 0)]),
        _e(1440, 480, EventKind.pick, [_n(2, 0)]),
        _e(1920, 480, EventKind.pick, [_n(1, 0)]),
        _e(2400, 480, EventKind.pick, [
          _n(2, 0, technique: Technique.hammerOn, toFret: 3),
        ]),
        _e(2880, 480, EventKind.pick, [_n(2, 3)]),
        _e(3360, 480, EventKind.pick, [_n(4, 2)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(5, 3)], chord: 'C'),
        _e(480, 480, EventKind.pick, [_n(4, 2)]),
        _e(960, 480, EventKind.pick, [_n(3, 0)]),
        _e(1440, 480, EventKind.pick, [_n(2, 1)]),
        _e(1920, 480, EventKind.pick, [_n(1, 0)]),
        _e(2400, 480, EventKind.pick, [
          _n(2, 1, technique: Technique.hammerOn, toFret: 3),
        ]),
        _e(2880, 480, EventKind.pick, [_n(2, 3)]),
        _e(3360, 480, EventKind.pick, [_n(4, 2)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(4, 0)], chord: 'D'),
        _e(480, 480, EventKind.pick, [_n(3, 2)]),
        _e(960, 480, EventKind.pick, [_n(2, 3)]),
        _e(1440, 480, EventKind.pick, [_n(1, 2)]),
        _e(1920, 480, EventKind.pick, [_n(1, 5, technique: Technique.vibrato)]),
        _e(2400, 480, EventKind.pick, [
          _n(1, 5, technique: Technique.slideDown, toFret: 3),
        ]),
        _e(2880, 480, EventKind.pick, [_n(1, 3)]),
        _e(3360, 480, EventKind.pick, [_n(2, 3)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(6, 3)], chord: 'G'),
        _e(480, 480, EventKind.pick, [_n(4, 0)]),
        _e(960, 480, EventKind.pick, [_n(3, 0)]),
        _e(1440, 480, EventKind.pick, [_n(2, 0)]),
        _e(1920, 480, EventKind.pick, [_n(1, 3)]),
        _e(2400, 480, EventKind.pick, [_n(2, 0)]),
        _e(2880, 480, EventKind.pick, [_n(3, 0)]),
        _e(3360, 480, EventKind.pick, [_n(4, 0)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(6, 0)], chord: 'Em'),
        _e(480, 480, EventKind.pick, [_n(4, 2)]),
        _e(960, 480, EventKind.pick, [_n(3, 0)]),
        _e(1440, 480, EventKind.pick, [_n(2, 0)]),
        _e(1920, 480, EventKind.pick, [_n(1, 3, technique: Technique.vibrato)]),
        _e(2400, 480, EventKind.pick, [
          _n(1, 3, technique: Technique.pullOff, toFret: 0),
        ]),
        _e(2880, 480, EventKind.pick, [_n(1, 0)]),
        _e(3360, 480, EventKind.pick, [_n(3, 0)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 480, EventKind.pick, [_n(5, 3)], chord: 'C'),
        _e(480, 480, EventKind.pick, [_n(4, 2)]),
        _e(960, 480, EventKind.pick, [_n(3, 0)]),
        _e(1440, 480, EventKind.pick, [_n(2, 1)]),
        _e(1920, 480, EventKind.pick, [_n(1, 0)]),
        _e(2400, 480, EventKind.pick, [_n(2, 1)]),
        _e(2880, 480, EventKind.pick, [_n(3, 0)]),
        _e(3360, 480, EventKind.pick, [_n(4, 2)]),
      ],
    ),
    Measure(
      events: [
        _e(0, 960, EventKind.strum, _strum('D'), chord: 'D', direction: 'down'),
        _e(960, 960, EventKind.rest, const []),
        _e(1920, 960, EventKind.pick, [
          _n(1, 12, technique: Technique.harmonic),
        ], label: '泛音'),
        _e(2880, 960, EventKind.strum, _strum('D'), direction: 'down'),
      ],
    ),
  ];

  return Score(
    id: 'seed-morning-grain',
    title: 'Morning Grain',
    artist: 'Tabloom Study',
    source: '原创指弹练习',
    bpm: 78,
    beats: 4,
    beatUnit: 4,
    keyName: 'G',
    tuning: kStandardTuning,
    capo: 0,
    measures: measures,
    lightPath: LightPath.sweep,
    confirmed: true,
    createdAt: 1700000000000,
    updatedAt: 1700000000000,
  );
}

/// A mellow strumming study with chord changes, up/down strums, a 拍弦 and a
/// 切音. It is an original exercise written for this app.
Score buildSlowTide() {
  const chords = ['G', 'D/F#', 'Em', 'C', 'G', 'D/F#', 'C', 'G'];
  final measures = <Measure>[];
  for (var m = 0; m < chords.length; m++) {
    final chord = chords[m];
    final events = <TabEvent>[
      _e(
        0,
        480,
        EventKind.strum,
        _strum(chord),
        chord: chord,
        direction: 'down',
      ),
      _e(480, 480, EventKind.strum, _strum(chord), direction: 'down'),
      _e(960, 480, EventKind.strum, _strum(chord), direction: 'up'),
      _e(1440, 480, EventKind.strum, _strum(chord), direction: 'up'),
      _e(1920, 480, EventKind.strum, _strum(chord), direction: 'down'),
      _e(2400, 480, EventKind.strum, _strum(chord), direction: 'up'),
      _e(2880, 480, EventKind.rest, const []),
      _e(3360, 240, EventKind.rest, const []),
    ];
    if (m == 3) {
      events.removeWhere((e) => e.tick == 2880);
      events.add(
        _e(2880, 480, EventKind.percussion, const [], chord: 'C', label: '拍弦'),
      );
    }
    if (m == 7) {
      events.removeWhere((e) => e.tick >= 2880);
      events.add(
        _e(2880, 480, EventKind.percussion, const [], chord: 'G', label: '拍弦'),
      );
      events.add(_e(3360, 480, EventKind.mute, const [], label: '切音'));
    }
    measures.add(Measure(events: events));
  }

  return Score(
    id: 'seed-slow-tide',
    title: 'Slow Tide',
    artist: 'Tabloom Study',
    source: '原创扫弦练习',
    bpm: 68,
    beats: 4,
    beatUnit: 4,
    keyName: 'G',
    tuning: kStandardTuning,
    capo: 0,
    measures: measures,
    lightPath: LightPath.wave,
    confirmed: true,
    createdAt: 1700000000001,
    updatedAt: 1700000000001,
  );
}

List<Score> seedScores() => [buildMorningGrain(), buildSlowTide()];
