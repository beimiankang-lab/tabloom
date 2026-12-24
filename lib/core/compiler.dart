import '../models/models.dart';

class TimelineEvent {
  const TimelineEvent({
    required this.tick,
    required this.duration,
    required this.kind,
    required this.notes,
    required this.midiNotes,
    required this.technique,
    required this.measureIndex,
    this.chord,
    this.direction,
    this.label,
    this.lyric,
  });

  /// Absolute tick in the expanded playback timeline.
  final int tick;
  final int duration;
  final EventKind kind;
  final List<GuitarNote> notes;

  /// Sounding MIDI notes, already ordered low → high (or reversed for an
  /// up-strum) and with tuning, capo and fret applied.
  final List<int> midiNotes;
  final Technique technique;

  /// Index into the expanded playback measure list, not the source measure.
  final int measureIndex;
  final String? chord;
  final String? direction;
  final String? label;
  final String? lyric;
}

class CompiledTimeline {
  const CompiledTimeline({
    required this.score,
    required this.events,
    required this.totalTicks,
    required this.ticksPerMeasure,
    required this.measureOrder,
  });

  final Score score;
  final List<TimelineEvent> events;
  final int totalTicks;
  final int ticksPerMeasure;

  /// Source measure index for every played measure (repeats expand this list).
  final List<int> measureOrder;

  /// 960 ticks = one quarter note. At 120 BPM that is 1.92 ticks per ms.
  double get ticksPerMs => score.bpm * ticksPerBeat / 60000.0;
  double get ticksPerSecond => ticksPerMs * 1000.0;
  int get totalMillis => (totalTicks / ticksPerMs).round();
  double millisToTick(num ms) => ms * ticksPerMs;
  double tickToMillis(num tick) => tick / ticksPerMs;

  double get ticksPerBeat => kTicksPerQuarter * 4 / score.beatUnit;

  TimelineEvent? eventAt(int tick) {
    TimelineEvent? found;
    for (final e in events) {
      if (e.tick == tick) found = e;
      if (e.tick > tick) break;
    }
    return found;
  }

  TimelineEvent? latestAtOrBefore(int tick) {
    TimelineEvent? found;
    for (final e in events) {
      if (e.tick <= tick) found = e;
      if (e.tick > tick) break;
    }
    return found;
  }
}

class ScoreCompiler {
  ScoreCompiler._();

  static CompiledTimeline compile(Score score) {
    final ticksPerMeasure = score.ticksPerMeasure;
    final measureOrder = <int>[];
    var repeatStart = 0;
    for (var i = 0; i < score.measures.length; i++) {
      final m = score.measures[i];
      if (m.repeatStart) repeatStart = i;
      measureOrder.add(i);
      final plays = (m.repeatEnd ?? 1).clamp(1, 12);
      if (plays > 1 && i >= repeatStart) {
        for (var play = 1; play < plays; play++) {
          for (var j = repeatStart; j <= i; j++) {
            measureOrder.add(j);
          }
          if (measureOrder.length > 2000) break;
        }
      }
      if (plays > 1) repeatStart = i + 1;
    }

    final events = <TimelineEvent>[];
    for (var em = 0; em < measureOrder.length; em++) {
      final sourceIndex = measureOrder[em];
      if (sourceIndex < 0 || sourceIndex >= score.measures.length) continue;
      final measure = score.measures[sourceIndex];
      final base = em * ticksPerMeasure;
      for (final e in measure.events) {
        final duration = (e.duration <= 0 ? ticksPerMeasure : e.duration).clamp(
          30,
          ticksPerMeasure,
        );
        final midis = <int>[];
        if (e.kind == EventKind.note ||
            e.kind == EventKind.strum ||
            e.kind == EventKind.pick) {
          for (final n in e.notes) {
            if (n.fret < 0 || n.string < 1 || n.string > score.tuning.length) {
              continue;
            }
            final open = score.tuning[6 - n.string] + score.capo;
            midis.add(open + n.fret);
          }
          if (e.kind == EventKind.strum) {
            if (e.direction == 'up') {
              midis.sort((a, b) => b.compareTo(a));
            } else {
              midis.sort();
            }
          } else {
            midis.sort();
          }
        }
        events.add(
          TimelineEvent(
            tick: base + e.tick.clamp(0, ticksPerMeasure),
            duration: duration,
            kind: e.kind,
            notes: e.notes,
            midiNotes: midis,
            technique: e.technique,
            measureIndex: em,
            chord: e.chord,
            direction: e.direction,
            label: e.label,
            lyric: e.lyric,
          ),
        );
      }
    }
    events.sort((a, b) => a.tick.compareTo(b.tick));
    return CompiledTimeline(
      score: score,
      events: events,
      totalTicks: measureOrder.length * ticksPerMeasure,
      ticksPerMeasure: ticksPerMeasure,
      measureOrder: measureOrder,
    );
  }
}
