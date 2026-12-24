import 'dart:math' as math;

import '../models/models.dart';
import 'compiler.dart';

enum Grade { perfect, good, miss, wrong }

class PracticeTarget {
  const PracticeTarget({
    required this.index,
    required this.event,
    required this.tick,
    required this.midis,
    required this.isGroup,
    required this.sourceNotes,
  });

  final int index;
  final TimelineEvent event;
  final int tick;
  final List<int> midis;
  final bool isGroup;
  final List<GuitarNote> sourceNotes;
}

List<PracticeTarget> buildPracticeTargets(CompiledTimeline timeline) {
  final out = <PracticeTarget>[];
  for (final e in timeline.events) {
    if (e.midiNotes.isEmpty) continue;
    if (e.kind == EventKind.percussion || e.kind == EventKind.mute) continue;
    final unique = <int>{...e.midiNotes}.toList()..sort();
    out.add(
      PracticeTarget(
        index: out.length,
        event: e,
        tick: e.tick,
        midis: unique,
        isGroup: e.kind == EventKind.strum || unique.length > 1,
        sourceNotes: e.notes,
      ),
    );
  }
  return out;
}

class DetectedNote {
  const DetectedNote({
    required this.midi,
    required this.timestampMs,
    this.confidence = 1.0,
    this.source = 'mic',
  });

  final int midi;

  /// Time since the practice clock started (count-in excluded).
  final double timestampMs;
  final double confidence;
  final String source;
}

class PracticeFeedback {
  const PracticeFeedback({
    required this.grade,
    this.targetIndex,
    this.deltaMs,
    this.message,
  });

  final Grade grade;
  final int? targetIndex;
  final double? deltaMs;
  final String? message;
}

class TargetResult {
  TargetResult(this.target);

  final PracticeTarget target;
  Grade? grade;
  final Set<int> matched = {};
  final List<double> deltas = [];

  bool get pending => grade == null;
}

class PracticeSummary {
  const PracticeSummary({
    required this.total,
    required this.perfect,
    required this.good,
    required this.missed,
    required this.wrong,
    required this.maxCombo,
  });

  final int total;
  final int perfect;
  final int good;
  final int missed;
  final int wrong;
  final int maxCombo;

  int get hits => perfect + good;
  int get accuracy => total <= 0 ? 0 : ((hits / total) * 100).round();
}

class PracticeUpdate {
  const PracticeUpdate({this.feedback = const [], this.expired = const []});
  final List<PracticeFeedback> feedback;
  final List<int> expired;
}

/// Deterministic, UI-independent practice scoring. It compares detected MIDI
/// note onsets with the expanded timeline, never raw audio, so it is easy to
/// unit test and can be fed by a tuner/microphone detector or a simulation.
class PracticeEngine {
  PracticeEngine({
    required this.timeline,
    this.toleranceMs = 180,
    this.offsetMs = 0,
  }) : targets = buildPracticeTargets(timeline),
       results = buildPracticeTargets(timeline).map(TargetResult.new).toList();

  final CompiledTimeline timeline;
  final int toleranceMs;
  final int offsetMs;
  final List<PracticeTarget> targets;
  final List<TargetResult> results;

  int combo = 0;
  int maxCombo = 0;
  int wrongCount = 0;
  bool _finished = false;

  double expectedMs(PracticeTarget t) =>
      timeline.tickToMillis(t.tick) + offsetMs;

  int _required(PracticeTarget t) =>
      t.midis.isEmpty ? 0 : math.max(1, (t.midis.length * 0.6).ceil());

  PracticeUpdate advance(double nowMs) {
    final feedback = <PracticeFeedback>[];
    final expired = <int>[];
    for (final r in results) {
      if (!r.pending) continue;
      final expected = expectedMs(r.target);
      if (nowMs > expected + toleranceMs) {
        final matchedCount = r.matched.length;
        final required = _required(r.target);
        if (matchedCount >= required) {
          _finalizeHit(r, feedback);
        } else {
          r.grade = Grade.miss;
          combo = 0;
          feedback.add(
            PracticeFeedback(
              grade: Grade.miss,
              targetIndex: r.target.index,
              message: matchedCount > 0 ? '这组音还不太齐，再试一次' : '漏掉了这个音',
            ),
          );
        }
      }
    }
    return PracticeUpdate(feedback: feedback, expired: expired);
  }

  PracticeUpdate addDetection(DetectedNote note) {
    final feedback = <PracticeFeedback>[];
    if (_finished) return const PracticeUpdate();

    // First mark targets that timed out before this detection.
    for (final r in results) {
      if (r.pending && expectedMs(r.target) + toleranceMs < note.timestampMs) {
        final matchedCount = r.matched.length;
        if (matchedCount >= _required(r.target) && matchedCount > 0) {
          _finalizeHit(r, feedback);
        } else {
          r.grade = Grade.miss;
          combo = 0;
          feedback.add(
            PracticeFeedback(
              grade: Grade.miss,
              targetIndex: r.target.index,
              message: matchedCount > 0 ? '这组音还不太齐，再试一次' : '漏掉了这个音',
            ),
          );
        }
      }
    }

    TargetResult? match;
    double? delta;
    for (final r in results) {
      if (!r.pending) continue;
      final expected = expectedMs(r.target);
      if (note.timestampMs < expected - toleranceMs) {
        // Targets are ordered by time; nothing later can be in the past window.
        break;
      }
      if (note.timestampMs > expected + toleranceMs) continue;
      if (!r.target.midis.contains(note.midi)) continue;
      if (r.matched.contains(note.midi)) continue;
      match = r;
      delta = note.timestampMs - expected;
      break;
    }

    if (match == null) {
      wrongCount++;
      combo = 0;
      feedback.add(PracticeFeedback(grade: Grade.wrong, message: '这个音不在当前乐句里'));
      return PracticeUpdate(feedback: feedback);
    }

    match.matched.add(note.midi);
    match.deltas.add(delta!);
    if (match.matched.length >= _required(match.target)) {
      _finalizeHit(match, feedback);
    }
    return PracticeUpdate(feedback: feedback);
  }

  void _finalizeHit(TargetResult r, List<PracticeFeedback> feedback) {
    final avgAbs = r.deltas.isEmpty
        ? 0.0
        : r.deltas.map((d) => d.abs()).reduce((a, b) => a + b) /
              r.deltas.length;
    final grade = avgAbs <= toleranceMs * 0.42 ? Grade.perfect : Grade.good;
    r.grade = grade;
    combo++;
    if (combo > maxCombo) maxCombo = combo;
    feedback.add(
      PracticeFeedback(
        grade: grade,
        targetIndex: r.target.index,
        deltaMs: r.deltas.isEmpty ? null : r.deltas.last,
        message: grade == Grade.perfect ? '好准！' : '跟上了，再稳一点',
      ),
    );
  }

  PracticeSummary finish(double nowMs) {
    if (!_finished) {
      advance(nowMs + toleranceMs + 1);
      for (final r in results) {
        if (!r.pending) continue;
        if (r.matched.length >= _required(r.target) && r.matched.isNotEmpty) {
          final fb = <PracticeFeedback>[];
          _finalizeHit(r, fb);
        } else {
          r.grade = Grade.miss;
          combo = 0;
        }
      }
      _finished = true;
    }
    var perfect = 0;
    var good = 0;
    var missed = 0;
    for (final r in results) {
      if (r.grade == Grade.perfect) perfect++;
      if (r.grade == Grade.good) good++;
      if (r.grade == Grade.miss) missed++;
    }
    return PracticeSummary(
      total: results.length,
      perfect: perfect,
      good: good,
      missed: missed,
      wrong: wrongCount,
      maxCombo: maxCombo,
    );
  }
}
