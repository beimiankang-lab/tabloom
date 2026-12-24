import 'dart:math' as math;

const List<String> kNoteNames = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

String midiName(int midi) =>
    '${kNoteNames[((midi % 12) + 12) % 12]}${(midi ~/ 12) - 1}';

double centsBetween(double frequency, double reference) =>
    1200.0 * (math.log(frequency / reference) / math.ln2);

int nearestMidi(double frequency) =>
    (69 + 12 * (math.log(frequency / 440.0) / math.ln2)).round();

class PitchReading {
  const PitchReading({
    required this.frequency,
    required this.midi,
    required this.cents,
    required this.clarity,
  });

  final double frequency;
  final int midi;
  final double cents;
  final double clarity;

  String get noteName => midiName(midi);
}

class PitchDetector {
  PitchDetector._();

  /// Normalised autocorrelation with parabolic peak refinement. Returns null for
  /// silence or noisy frames. Designed for a 1024-sample mono frame at 16 kHz,
  /// but works at any sample rate where maxLag fits.
  static PitchReading? detect(
    List<double> samples,
    int sampleRate, {
    double threshold = 0.45,
  }) {
    final n = samples.length;
    if (n < 256) return null;
    var mean = 0.0;
    for (final s in samples) {
      mean += s;
    }
    mean /= n;
    final x = List<double>.generate(
      n,
      (i) => samples[i] - mean,
      growable: false,
    );
    var energy = 0.0;
    for (final s in x) {
      energy += s * s;
    }
    if (energy < 1e-6) return null;

    final minLag = math.max(8, (sampleRate / 1200).floor());
    final maxLag = math.min(n ~/ 2, (sampleRate / 68).ceil());
    if (maxLag <= minLag + 2) return null;

    final nsdf = List<double>.filled(maxLag + 2, 0);
    var firstZeroCrossAfterPeak = -1;
    var movedPastZero = false;
    for (var lag = minLag; lag <= maxLag; lag++) {
      var corr = 0.0;
      var norm = 0.0;
      final limit = n - lag;
      for (var i = 0; i < limit; i++) {
        final a = x[i];
        final b = x[i + lag];
        corr += a * b;
        norm += a * a + b * b;
      }
      nsdf[lag] = norm <= 1e-12 ? 0 : 2 * corr / norm;
    }

    var bestLag = -1;
    var bestVal = 0.0;
    for (var lag = minLag + 1; lag < maxLag; lag++) {
      final v = nsdf[lag];
      if (v > nsdf[lag - 1] && v >= nsdf[lag + 1]) {
        if (firstZeroCrossAfterPeak < 0) {
          if (v > 0.0) firstZeroCrossAfterPeak = lag;
        }
        if (v > bestVal) {
          bestVal = v;
          bestLag = lag;
          if (!movedPastZero && v >= threshold) break;
        }
      }
      if (nsdf[lag] <= 0) movedPastZero = true;
    }

    // If no lag cleared the threshold, fail rather than return a bad pitch.
    if (bestLag < 0 || bestVal < 0.25) return null;
    // Prefer the first strong peak when a later octave peak is higher only
    // because of cancellation at the fundamental.
    if (firstZeroCrossAfterPeak > 0 && firstZeroCrossAfterPeak < bestLag) {
      final first = nsdf[firstZeroCrossAfterPeak];
      if (first >= threshold * 0.8 && first > 0) {
        bestLag = firstZeroCrossAfterPeak;
        bestVal = first;
      }
    }
    var refined = bestLag.toDouble();
    if (bestLag > minLag && bestLag < maxLag) {
      final a = nsdf[bestLag - 1];
      final b = nsdf[bestLag];
      final c = nsdf[bestLag + 1];
      final denom = a - 2 * b + c;
      if (denom.abs() > 1e-12) {
        refined = bestLag + 0.5 * (a - c) / denom;
      }
    }
    final frequency = sampleRate / refined;
    if (!frequency.isFinite || frequency < 60 || frequency > 1400) return null;
    final midi = nearestMidi(frequency);
    return PitchReading(
      frequency: frequency,
      midi: midi,
      cents: centsBetween(frequency, midiToFreqForTuner(midi)),
      clarity: bestVal.clamp(0.0, 1.0),
    );
  }
}

double midiToFreqForTuner(int midi) => 440.0 * math.pow(2, (midi - 69) / 12.0);

class TunerTarget {
  const TunerTarget({required this.string, required this.midi});
  final int string;
  final int midi;
}

const List<TunerTarget> kGuitarTunerTargets = [
  TunerTarget(string: 6, midi: 40),
  TunerTarget(string: 5, midi: 45),
  TunerTarget(string: 4, midi: 50),
  TunerTarget(string: 3, midi: 55),
  TunerTarget(string: 2, midi: 59),
  TunerTarget(string: 1, midi: 64),
];

TunerTarget nearestTunerTarget(int midi) {
  var best = kGuitarTunerTargets.first;
  for (final t in kGuitarTunerTargets) {
    if ((t.midi - midi).abs() < (best.midi - midi).abs()) best = t;
  }
  return best;
}
