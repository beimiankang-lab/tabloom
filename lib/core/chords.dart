import '../models/models.dart';

/// A compact, hand-checked chord library. Frets run low E → high E.
class ChordLibrary {
  ChordLibrary._();

  static const qualities = <String, String>{
    'maj': '大三和弦',
    'm': '小三和弦',
    '7': '属七和弦',
    'maj7': '大七和弦',
    'm7': '小七和弦',
    'dim': '减三和弦',
    'sus4': '挂四和弦',
  };

  static const Map<String, ChordDef> builtIn = {
    'C': ChordDef(
      name: 'C',
      frets: [-1, 3, 2, 0, 1, 0],
      quality: 'maj',
      root: 'C',
    ),
    'Cmaj7': ChordDef(
      name: 'Cmaj7',
      frets: [-1, 3, 2, 0, 0, 0],
      quality: 'maj7',
      root: 'C',
    ),
    'C7': ChordDef(
      name: 'C7',
      frets: [-1, 3, 2, 3, 1, 0],
      quality: '7',
      root: 'C',
    ),
    'C/E': ChordDef(
      name: 'C/E',
      frets: [0, 3, 2, 0, 1, 0],
      quality: 'maj',
      root: 'C',
    ),
    'Cm': ChordDef(
      name: 'Cm',
      frets: [-1, 3, 5, 5, 4, 3],
      quality: 'm',
      root: 'C',
      baseFret: 3,
    ),
    'D': ChordDef(
      name: 'D',
      frets: [-1, -1, 0, 2, 3, 2],
      quality: 'maj',
      root: 'D',
    ),
    'Dmaj7': ChordDef(
      name: 'Dmaj7',
      frets: [-1, -1, 0, 2, 2, 2],
      quality: 'maj7',
      root: 'D',
    ),
    'D7': ChordDef(
      name: 'D7',
      frets: [-1, -1, 0, 2, 1, 2],
      quality: '7',
      root: 'D',
    ),
    'Dm': ChordDef(
      name: 'Dm',
      frets: [-1, -1, 0, 2, 3, 1],
      quality: 'm',
      root: 'D',
    ),
    'Dm7': ChordDef(
      name: 'Dm7',
      frets: [-1, -1, 0, 2, 1, 1],
      quality: 'm7',
      root: 'D',
    ),
    'D/F#': ChordDef(
      name: 'D/F#',
      frets: [2, 0, 0, 2, 3, 2],
      quality: 'maj',
      root: 'D',
    ),
    'E': ChordDef(
      name: 'E',
      frets: [0, 2, 2, 1, 0, 0],
      quality: 'maj',
      root: 'E',
    ),
    'E7': ChordDef(
      name: 'E7',
      frets: [0, 2, 0, 1, 0, 0],
      quality: '7',
      root: 'E',
    ),
    'Em': ChordDef(
      name: 'Em',
      frets: [0, 2, 2, 0, 0, 0],
      quality: 'm',
      root: 'E',
    ),
    'Em7': ChordDef(
      name: 'Em7',
      frets: [0, 2, 0, 0, 0, 0],
      quality: 'm7',
      root: 'E',
    ),
    'F': ChordDef(
      name: 'F',
      frets: [1, 3, 3, 2, 1, 1],
      quality: 'maj',
      root: 'F',
    ),
    'Fmaj7': ChordDef(
      name: 'Fmaj7',
      frets: [-1, -1, 3, 2, 1, 0],
      quality: 'maj7',
      root: 'F',
    ),
    'Fm': ChordDef(
      name: 'Fm',
      frets: [1, 3, 3, 1, 1, 1],
      quality: 'm',
      root: 'F',
    ),
    'G': ChordDef(
      name: 'G',
      frets: [3, 2, 0, 0, 0, 3],
      quality: 'maj',
      root: 'G',
    ),
    'G7': ChordDef(
      name: 'G7',
      frets: [3, 2, 0, 0, 0, 1],
      quality: '7',
      root: 'G',
    ),
    'G/B': ChordDef(
      name: 'G/B',
      frets: [-1, 2, 0, 0, 0, 3],
      quality: 'maj',
      root: 'G',
    ),
    'Gmaj7': ChordDef(
      name: 'Gmaj7',
      frets: [3, 2, 0, 0, 0, 2],
      quality: 'maj7',
      root: 'G',
    ),
    'Am': ChordDef(
      name: 'Am',
      frets: [-1, 0, 2, 2, 1, 0],
      quality: 'm',
      root: 'A',
    ),
    'A': ChordDef(
      name: 'A',
      frets: [-1, 0, 2, 2, 2, 0],
      quality: 'maj',
      root: 'A',
    ),
    'Am7': ChordDef(
      name: 'Am7',
      frets: [-1, 0, 2, 0, 1, 0],
      quality: 'm7',
      root: 'A',
    ),
    'Amaj7': ChordDef(
      name: 'Amaj7',
      frets: [-1, 0, 2, 1, 2, 0],
      quality: 'maj7',
      root: 'A',
    ),
    'A7': ChordDef(
      name: 'A7',
      frets: [-1, 0, 2, 0, 2, 0],
      quality: '7',
      root: 'A',
    ),
    'Bm7': ChordDef(
      name: 'Bm7',
      frets: [-1, 2, 4, 2, 3, 2],
      quality: 'm7',
      root: 'B',
      baseFret: 2,
    ),
    'B7': ChordDef(
      name: 'B7',
      frets: [-1, 2, 1, 2, 0, 2],
      quality: '7',
      root: 'B',
    ),
    'Em/G': ChordDef(
      name: 'Em/G',
      frets: [3, 2, 2, 0, 0, 0],
      quality: 'm',
      root: 'E',
    ),
    'Dm/F': ChordDef(
      name: 'Dm/F',
      frets: [1, 0, 0, 2, 3, 1],
      quality: 'm',
      root: 'D',
    ),
  };

  static ChordDef? byName(String name, {List<ChordDef> custom = const []}) {
    final clean = name.trim();
    for (final c in custom) {
      if (c.name == clean) return c;
    }
    return builtIn[clean];
  }

  static List<ChordDef> get all => builtIn.values.toList(growable: false);

  /// Frets for every string, -1 for muted.
  static List<int?> fretSet(ChordDef chord) =>
      chord.frets.map((f) => f < 0 ? null : f).toList(growable: false);

  static bool isValidFretSet(List<int> frets) =>
      frets.length == 6 &&
      frets.every((f) => f >= -1 && f <= 24) &&
      frets.where((f) => f >= 0).isNotEmpty;
}

/// Guitar voicings stay close to the nut for most open-position chords. This
/// helper is only for the chord builder's preview; absolute fret numbers are
/// always stored in [ChordDef.frets].
int chordDiagramBaseFret(List<int> frets) {
  final played = frets.where((f) => f > 0).toList();
  if (played.isEmpty) return 1;
  final high = played.reduce((a, b) => a > b ? a : b);
  if (high <= 4) return 1;
  final low = played.reduce((a, b) => a < b ? a : b);
  return low <= 1 ? 1 : low;
}
