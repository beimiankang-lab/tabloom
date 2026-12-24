import 'package:flutter_test/flutter_test.dart';
import 'package:tabloom/core/compiler.dart';
import 'package:tabloom/core/practice_engine.dart';
import 'package:tabloom/core/tab_parser.dart';
import 'package:tabloom/models/models.dart';

Score _score({int bpm = 120, List<Measure>? measures, int capo = 0}) => Score(
  id: 'test',
  title: '测试曲',
  artist: 'Tabloom',
  bpm: bpm,
  beats: 4,
  beatUnit: 4,
  keyName: 'C',
  tuning: kStandardTuning,
  measures: measures ?? const [Measure()],
  lightPath: LightPath.sweep,
  capo: capo,
  confirmed: true,
);

TabEvent _note(int tick, int string, int fret, {int duration = 480}) =>
    TabEvent(
      kind: EventKind.note,
      tick: tick,
      duration: duration,
      notes: [GuitarNote(string: string, fret: fret)],
    );

void main() {
  group('Timeline timing and compilation', () {
    test('120 BPM means a quarter-note beat lasts 500 ms', () {
      final timeline = ScoreCompiler.compile(_score());
      expect(timeline.ticksPerMs, closeTo(1.92, 1e-9));
      expect(timeline.tickToMillis(960), closeTo(500, 1e-9));
      expect(timeline.totalMillis, 2000);
      expect(timeline.ticksPerBeat, 960);
    });

    test('open strings, capo and up-strums produce the right MIDI notes', () {
      final score = _score(
        capo: 2,
        measures: [
          Measure(
            events: [
              _note(0, 1, 0),
              TabEvent(
                kind: EventKind.strum,
                tick: 960,
                duration: 480,
                direction: 'up',
                notes: const [
                  GuitarNote(string: 6, fret: 0),
                  GuitarNote(string: 1, fret: 0),
                ],
              ),
            ],
          ),
        ],
      );
      final events = ScoreCompiler.compile(score).events;
      expect(events[0].midiNotes, [66]);
      // Up-strum sounds high string first.
      expect(events[1].midiNotes, [66, 42]);
    });

    test('repeats expand measures in order and shift event ticks', () {
      final score = _score(
        measures: [
          Measure(repeatStart: true, events: [_note(0, 1, 0)]),
          Measure(repeatEnd: 2, events: [_note(0, 6, 0)]),
        ],
      );
      final timeline = ScoreCompiler.compile(score);
      expect(timeline.measureOrder, [0, 1, 0, 1]);
      expect(timeline.totalTicks, 4 * 3840);
      expect(timeline.events.map((e) => e.tick).toList(), [
        0,
        3840,
        7680,
        11520,
      ]);
      expect(timeline.events.map((e) => e.midiNotes.single).toList(), [
        64,
        40,
        64,
        40,
      ]);
    });
  });

  group('AsciiTabParser', () {
    const sample = '''Title: 午后练习
BPM: 78
Key: C
e|--0---1---0---1--|--3---1---0-------|
B|--1---1---1---1--|--0---1---1---1---|
G|--0---2---2---2--|--0---2---2---0---|
D|--2---3---3---3--|--0---3---2---0---|
A|--3---3---3---3--|--2---3---2---2---|
E|-----------------|--3-------0-------|''';

    test('reads metadata, six lines and more than one measure', () {
      final parsed = AsciiTabParser.parse(sample, fallbackTitle: '备用');
      expect(parsed.score.title, '午后练习');
      expect(parsed.score.bpm, 78);
      expect(parsed.score.measures.length, 2);
      expect(
        parsed.score.measures
            .expand((m) => m.events)
            .where((e) => e.notes.isNotEmpty),
        isNotEmpty,
      );
      expect(parsed.score.confirmed, isFalse);
    });

    test('falls back cleanly and rejects incomplete input', () {
      final singleLine = sample.split('\n').first;
      expect(() => AsciiTabParser.parse(singleLine), throwsFormatException);
    });
  });

  group('PracticeEngine', () {
    final score = _score(
      measures: [
        Measure(events: [_note(0, 1, 0), _note(960, 2, 0)]),
      ],
    );
    final timeline = ScoreCompiler.compile(score);

    test('grades an on-time note as perfect and a late note as good', () {
      final engine = PracticeEngine(timeline: timeline, toleranceMs: 180);
      expect(engine.targets.length, 2);
      expect(engine.targets[0].midis, [64]);
      expect(engine.targets[1].midis, [59]);

      engine.addDetection(const DetectedNote(midi: 64, timestampMs: 0));
      engine.addDetection(const DetectedNote(midi: 59, timestampMs: 600));
      final summary = engine.finish(700);
      expect(summary.total, 2);
      expect(summary.perfect, 1);
      expect(summary.good, 1);
      expect(summary.missed, 0);
      expect(summary.wrong, 0);
      expect(summary.accuracy, 100);
      expect(summary.maxCombo, 2);
    });

    test('rejects a wrong pitch and counts an untouched note as missed', () {
      final engine = PracticeEngine(timeline: timeline, toleranceMs: 180);
      engine.addDetection(const DetectedNote(midi: 40, timestampMs: 20));
      final pending = engine.addDetection(
        const DetectedNote(midi: 59, timestampMs: 500),
      );
      expect(engine.wrongCount, 1);
      expect(pending.feedback.first.grade, Grade.miss);
      expect(pending.feedback.first.targetIndex, 0);
      final summary = engine.finish(1000);
      expect(summary.total, 2);
      // The following valid C-string note is still graded, so only the first
      // target is missed while the stray E-string note is counted as wrong.
      expect(summary.perfect, 1);
      expect(summary.good, 0);
      expect(summary.missed, 1);
      expect(summary.wrong, 1);
      expect(summary.accuracy, 50);
    });

    test('applies the calibration offset to expected onset time', () {
      final engine = PracticeEngine(
        timeline: timeline,
        toleranceMs: 180,
        offsetMs: 100,
      );
      expect(engine.expectedMs(engine.targets[0]), 100);
      engine.addDetection(const DetectedNote(midi: 64, timestampMs: 130));
      expect(engine.results[0].grade, Grade.perfect);
      expect(engine.results[0].deltas.single, closeTo(30, 1e-9));
    });

    test(
      'a chord is accepted after 60 percent of its notes arrive in time',
      () {
        final chordScore = _score(
          measures: [
            Measure(
              events: [
                TabEvent(
                  kind: EventKind.strum,
                  tick: 0,
                  duration: 480,
                  notes: const [
                    GuitarNote(string: 1, fret: 0),
                    GuitarNote(string: 2, fret: 0),
                    GuitarNote(string: 3, fret: 0),
                  ],
                ),
              ],
            ),
          ],
        );
        final chordTimeline = ScoreCompiler.compile(chordScore);
        final engine = PracticeEngine(timeline: chordTimeline);
        expect(engine.targets.single.midis.length, 3);
        engine.addDetection(const DetectedNote(midi: 64, timestampMs: 0));
        expect(engine.results.single.grade, isNull);
        engine.addDetection(const DetectedNote(midi: 59, timestampMs: 10));
        expect(engine.results.single.grade, Grade.perfect);
      },
    );
  });

  group('LightPath', () {
    test('polyline sampling uses constant arc-length speed', () {
      const path = LightPath(
        preset: 'custom',
        points: [
          LightPoint(0.0, 0.0),
          LightPoint(0.0, 0.3),
          LightPoint(0.4, 0.3),
        ],
      );
      final p0 = path.sample(0.0);
      final p25 = path.sample(0.25);
      final p50 = path.sample(0.5);
      final p75 = path.sample(0.75);
      final p100 = path.sample(1.0);
      // Total length is 0.7 (0.3 vertical, then 0.4 horizontal); each
      // quarter of parameter space advances 0.175 along that polyline.
      expect(p0.x, closeTo(0.0, 1e-9));
      expect(p0.y, closeTo(0.0, 1e-9));
      expect(p25.x, closeTo(0.0, 1e-9));
      expect(p25.y, closeTo(0.175, 1e-9));
      expect(p50.x, closeTo(0.05, 1e-9));
      expect(p50.y, closeTo(0.3, 1e-9));
      expect(p75.x, closeTo(0.225, 1e-9));
      expect(p75.y, closeTo(0.3, 1e-9));
      expect(p100.x, closeTo(0.4, 1e-9));
      expect(p100.y, closeTo(0.3, 1e-9));
    });

    test('clamps out-of-range inputs and handles degenerate paths', () {
      expect(
        LightPath.diagonal.sample(-2).x,
        LightPath.diagonal.points.first.x,
      );
      expect(LightPath.diagonal.sample(4).x, LightPath.diagonal.points.last.x);
      const degenerate = LightPath(
        preset: 'custom',
        points: [LightPoint(0.5, 0.5), LightPoint(0.5, 0.5)],
      );
      expect(degenerate.sample(0.5).x, 0.5);
    });
  });
}
