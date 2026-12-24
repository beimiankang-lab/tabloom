import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// One OCR symbol with its bounding box in source-image pixels. We keep
/// symbols rather than whole OCR lines because each fret number must be put
/// back on the correct guitar string.
class OcrToken {
  const OcrToken({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

class GridOmrResult {
  const GridOmrResult({
    required this.ascii,
    required this.systems,
    required this.measures,
    required this.placedDigits,
    required this.unplacedDigits,
    required this.barlines,
  });

  final String ascii;
  final int systems;
  final int measures;
  final int placedDigits;
  final int unplacedDigits;
  final int barlines;
}

class _RowBand {
  _RowBand(this.y, this.x0, this.x1, this.power);
  final double y;
  final int x0;
  final int x1;
  final int power;
}

class _System {
  _System(this.lines, this.x0, this.x1, this.gap);
  final List<_RowBand> lines;
  final double x0;
  final double x1;
  final double gap;
  List<double> bars = <double>[];
}

/// A transparent, on-device tab detector for clean printed sheet images.
///
/// It does not pretend to understand every engraved mark. It finds groups of
/// six horizontal string lines, reads barlines from the pixels, then uses the
/// OCR symbol boxes to put fret digits and a few common technique letters back
/// onto their original string and horizontal position. The returned ASCII tab
/// goes through the same reviewed-draft pipeline as typed tabs.
///
/// Known limits (deliberately surfaced in the UI): exact rhythm, multiple
/// voices, ties, small technique glyphs, chord diagrams, numbered notation and
/// lyrics are not fully transcribed. The result is always an unconfirmed draft.
class GridOmr {
  GridOmr._();

  static const int _workWidth = 1100;

  static Future<GridOmrResult?> analyzeFile(
    String path,
    List<OcrToken> tokens,
  ) async {
    try {
      final bytes = await File(path).readAsBytes();
      return analyzeBytes(bytes, tokens);
    } catch (_) {
      return null;
    }
  }

  static GridOmrResult? analyzeBytes(Uint8List bytes, List<OcrToken> tokens) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      final oriented = img.bakeOrientation(decoded);
      final srcW = oriented.width;
      final srcH = oriented.height;
      if (srcW < 120 || srcH < 160) return null;
      final targetW = math.min(srcW, _workWidth);
      final work = targetW == srcW
          ? oriented
          : img.copyResize(
              oriented,
              width: targetW,
              interpolation: img.Interpolation.linear,
            );
      final w = work.width;
      final h = work.height;
      final lum = Uint8List(w * h);
      final histogram = List<int>.filled(256, 0);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = work.getPixel(x, y);
          final value =
              (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
          lum[y * w + x] = value;
          histogram[value]++;
        }
      }
      var cut = _otsu(histogram, w * h).clamp(80, 200);
      var accPaper = 0;
      var paper = 255;
      final paperTarget = (w * h * 0.85).round();
      for (var t = 0; t < 256; t++) {
        accPaper += histogram[t];
        if (accPaper >= paperTarget) {
          paper = t;
          break;
        }
      }
      var bands = _findRowBands(lum, w, h, cut, paper);
      var systems = _findSystems(bands, w);
      // Thin anti-aliased staff lines on a white page can sit above Otsu's
      // threshold, especially after the PDF was photographed or rescaled.
      // A second, lighter-ink pass rescues those pages without making dark
      // backgrounds the first choice.
      if (systems.isEmpty && cut < 235) {
        cut = 235;
        bands = _findRowBands(lum, w, h, cut, paper);
        systems = _findSystems(bands, w);
      }
      if (systems.isEmpty) return null;

      var grid = <String>[];
      var systemsWithDigestibleGrid = 0;
      var measures = 0;
      var placedDigits = 0;
      var unplacedDigits = 0;
      var barlines = 0;
      for (final s in systems) {
        final detectedBars = _findBarlines(lum, w, h, s, cut);
        barlines += detectedBars.length;
        s.bars = detectedBars;
        final span = s.x1 - s.x0;
        if (span < 100) continue;
        final gridW = (span / 3.2).round().clamp(120, 360);
        final rows = List<List<String>>.generate(
          6,
          (_) => List<String>.filled(gridW, '-'),
        );

        // Vertical barlines divide the measure count. Keep them away from the
        // outer edges so the surrounding |...| wrapper stays unambiguous.
        final cols = <int>[];
        for (final bx in s.bars) {
          final col = (((bx - s.x0) / span) * (gridW - 1))
              .round()
              .clamp(2, gridW - 3);
          if (cols.isNotEmpty && col - cols.last < 4) continue;
          cols.add(col);
        }
        for (final col in cols) {
          for (var r = 0; r < 6; r++) {
            rows[r][col] = '|';
          }
        }
        if (cols.isNotEmpty) measures += cols.length + 1;

        final sx = w / srcW;
        final sy = h / srcH;
        // First pass: frets.
        for (final token in tokens) {
          final raw = _normalize(token.text).replaceAll(' ', '');
          if (raw.isEmpty || raw.length > 2) continue;
          if (!RegExp(r'^\d{1,2}$').hasMatch(raw)) continue;
          final fret = int.tryParse(raw);
          if (fret == null || fret > 24) continue;
          final cx = token.centerX * sx;
          final cy = token.centerY * sy;
          if (cx < s.x0 - 4 || cx > s.x1 + 4) continue;
          final row = _nearestLine(s, cy);
          if (row == null) continue;
          var col = (((cx - s.x0) / span) * (gridW - 1))
              .round()
              .clamp(0, gridW - 1);
          if (rows[row][col] == '|') {
            if (col + 1 < gridW && rows[row][col + 1] == '-') {
              col++;
            } else if (col - 1 >= 0 && rows[row][col - 1] == '-') {
              col--;
            } else {
              continue;
            }
          }
          final chars = raw.split('');
          var ok = true;
          for (var i = 0; i < chars.length; i++) {
            final at = col + i;
            if (at >= gridW || rows[row][at] != '-') {
              ok = false;
              break;
            }
          }
          if (!ok) {
            unplacedDigits++;
            continue;
          }
          for (var i = 0; i < chars.length; i++) {
            rows[row][col + i] = chars[i];
          }
          placedDigits++;
        }

        // Second pass: common inline technique letters. They are placed only
        // after digits, and only if they fit between existing tokens.
        for (final token in tokens) {
          final raw = _normalize(token.text).replaceAll(' ', '');
          if (raw.isEmpty || raw.length > 3) continue;
          if (!RegExp(r'^[A-Za-z/\\~<>xX]+$').hasMatch(raw)) continue;
          final normalized = raw.toLowerCase();
          if (!RegExp(r'^[hpbrs~/\\<>x]+$').hasMatch(normalized)) continue;
          final cx = token.centerX * sx;
          final cy = token.centerY * sy;
          if (cx < s.x0 || cx > s.x1) continue;
          final row = _nearestLine(s, cy, toleranceScale: 0.62);
          if (row == null) continue;
          var col = (((cx - s.x0) / span) * (gridW - 1))
              .round()
              .clamp(1, gridW - 2);
          if (rows[row][col] == '|') continue;
          if (rows[row][col] != '-') {
            if (col + 1 < gridW - 1 && rows[row][col + 1] == '-') {
              col++;
            } else if (col - 1 > 0 && rows[row][col - 1] == '-') {
              col--;
            } else {
              continue;
            }
          }
          rows[row][col] = normalized.contains('<')
              ? '<'
              : normalized[0];
        }

        final labels = ['e', 'B', 'G', 'D', 'A', 'E'];
        final buffer = StringBuffer();
        for (var r = 0; r < 6; r++) {
          buffer
            ..write(labels[r])
            ..write('|')
            ..write(rows[r].join())
            ..writeln('|');
        }
        grid.add(buffer.toString());
        systemsWithDigestibleGrid++;
      }
      if (grid.isEmpty) return null;
      return GridOmrResult(
        ascii: grid.join('\n'),
        systems: systemsWithDigestibleGrid,
        measures: measures == 0 ? systemsWithDigestibleGrid : measures,
        placedDigits: placedDigits,
        unplacedDigits: unplacedDigits,
        barlines: barlines,
      );
    } catch (_) {
      return null;
    }
  }

  static String _normalize(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0xFF10 && rune <= 0xFF19) {
        buffer.writeCharCode(rune - 0xFF10 + 0x30); // full-width digits
      } else if (rune >= 0xFF21 && rune <= 0xFF3A) {
        buffer.writeCharCode(rune - 0xFF21 + 0x41);
      } else if (rune >= 0xFF41 && rune <= 0xFF5A) {
        buffer.writeCharCode(rune - 0xFF41 + 0x61);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  static int _otsu(List<int> histogram, int total) {
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * histogram[i];
    }
    var sumB = 0.0;
    var wB = 0;
    var best = 0.0;
    var threshold = 128;
    for (var t = 0; t < 256; t++) {
      wB += histogram[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += t * histogram[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final between = wB * wF * (mB - mF) * (mB - mF);
      if (between > best) {
        best = between;
        threshold = t;
      }
    }
    return threshold;
  }

  static List<_RowBand> _findRowBands(
    Uint8List lum,
    int w,
    int h,
    int cut,
    int paper,
  ) {
    final candidates = <List<int>>[]; // [y, longestRun, darkCount]
    // Staff lines occupy most of their own row, so a per-row percentile would
    // mistake the line for paper. Use the global paper colour plus local
    // vertical contrast instead.
    final rowCut = math.min(250, math.max(cut, paper - 3));
    for (var y = 3; y < h - 3; y++) {
      final base = y * w;
      var run = 0;
      var longest = 0;
      var dark = 0;
      for (var x = 0; x < w; x++) {
        final value = lum[base + x];
        // A staff line is a thin dark row between two lighter neighbours.
        // Requiring local vertical contrast rejects solid/gradient background
        // blocks and most vertical stems while keeping faint raster lines.
        final around = math.min(
          lum[base - 3 * w + x],
          lum[base + 3 * w + x],
        );
        if (value < rowCut && value + 5 < around) {
          run++;
          dark++;
          if (run > longest) longest = run;
        } else {
          run = 0;
        }
      }
      if (longest >= (w * 0.1).round() || dark >= (w * 0.48).round()) {
        candidates.add([y, longest, dark]);
      }
    }
    final groups = <List<List<int>>>[];
    for (final c in candidates) {
      if (groups.isEmpty || c[0] - groups.last.last[0] > 1) {
        groups.add(<List<int>>[c]);
      } else {
        groups.last.add(c);
      }
    }
    final bands = <_RowBand>[];
    for (final g in groups) {
      if (g.length > 9) continue; // shadows and dark blocks are not staff lines
      var best = g.first;
      for (final r in g) {
        if (r[1] > best[1]) best = r;
      }
      // Recover the full extent of this string line. Fret digits and stems
      // interrupt the one-pixel line, so simply taking its longest contiguous
      // run truncates the left/right edges and breaks system alignment. Bridge
      // short interruptions instead, while keeping unrelated text separate.
      final row = best[0];
      final base = row * w;
      final runs = <List<int>>[];
      var run = 0;
      var runStart = 0;
      for (var x = 0; x < w; x++) {
        final value = lum[base + x];
        if (value < rowCut &&
            value + 5 <
                math.min(
                  lum[base - 3 * w + x],
                  lum[base + 3 * w + x],
                )) {
          if (run == 0) runStart = x;
          run++;
        } else if (run > 0) {
          runs.add([runStart, x - 1]);
          run = 0;
        }
      }
      if (run > 0) runs.add([runStart, w - 1]);
      final bridge = (w * 0.05).round().clamp(20, 55);
      var spanStart = -1;
      var spanEnd = -1;
      var bestStart = 0;
      var bestEnd = -1;
      for (final r in runs) {
        if (spanStart < 0 || r[0] - spanEnd > bridge) {
          spanStart = r[0];
          spanEnd = r[1];
        } else if (r[1] > spanEnd) {
          spanEnd = r[1];
        }
        if (spanEnd - spanStart > bestEnd - bestStart) {
          bestStart = spanStart;
          bestEnd = spanEnd;
        }
      }
      final bestLen = bestEnd - bestStart + 1;
      if (bestLen < (w * 0.1).round()) continue;
      var weightedY = 0.0;
      var weight = 0;
      for (final r in g) {
        final wt = r[2].clamp(1, 1 << 30);
        weightedY += r[0] * wt;
        weight += wt;
      }
      bands.add(
        _RowBand(weightedY / weight, bestStart, bestEnd, best[1]),
      );
    }
    bands.sort((a, b) => a.y.compareTo(b.y));
    return bands;
  }

  static List<_System> _findSystems(List<_RowBand> bands, int w) {
    final systems = <_System>[];
    var start = 0;
    while (start <= bands.length - 6) {
      var next = -1;
      for (var s = start; s <= bands.length - 6; s++) {
        final chosen = bands.sublist(s, s + 6);
        final gaps = <double>[
          for (var i = 1; i < 6; i++) chosen[i].y - chosen[i - 1].y,
        ];
        final gapSum = gaps.fold<double>(0, (sum, g) => sum + g);
        final gap = gapSum / 5;
        if (gap < 4 || gap > 65) continue;
        // All five spaces must be close to one shared pitch. Without this a
        // five-line fragment plus one line from the next system can look like
        // six strings, and accepting it hides the real system underneath.
        final regular = gaps.every(
          (g) => (g - gap).abs() <= gap * 0.34 && g <= gap * 1.5,
        );
        if (!regular) continue;
        // Six parallel staff lines share roughly the same left/right edges.
        final lefts = chosen.map((l) => l.x0).toList()..sort();
        final rights = chosen.map((l) => l.x1).toList()..sort();
        final left = lefts[2].toDouble();
        final right = rights[2].toDouble();
        if (right - left < w * 0.15) continue;
        final aligned = chosen.every(
          (l) => (l.x0 - left).abs() <= (right - left) * 0.35 &&
              (l.x1 - right).abs() <= (right - left) * 0.35,
        );
        if (!aligned) continue;
        systems.add(
          _System(
            List.unmodifiable(chosen),
            left,
            right,
            gap,
          ),
        );
        next = s + 6;
        break;
      }
      if (next < 0) break;
      start = next;
    }
    return systems;
  }

  static List<double> _findBarlines(
    Uint8List lum,
    int w,
    int h,
    _System s,
    int cut,
  ) {
    final ys = s.lines.map((l) => l.y).toList();
    final top = math.max(0, (ys.first - s.gap * 0.35).floor());
    final bottom = math.min(h - 1, (ys.last + s.gap * 0.35).ceil());
    final span = (bottom - top + 1).toDouble();
    final x0 = math.max(0, (s.x0 - 2).floor());
    final x1 = math.min(w - 1, (s.x1 + 2).ceil());
    final columns = <List<int>>[];
    for (var x = x0; x <= x1; x++) {
      var dark = 0;
      for (var y = top; y <= bottom; y++) {
        if (lum[y * w + x] < cut) dark++;
      }
      // A barline bridges nearly all six strings, unlike stems or note glyphs.
      if (dark >= span * 0.78) columns.add([x, dark]);
    }
    final groups = <List<List<int>>>[];
    for (final c in columns) {
      if (groups.isEmpty || c[0] - groups.last.last[0] > 1) {
        groups.add(<List<int>>[c]);
      } else {
        groups.last.add(c);
      }
    }
    final centers = <double>[];
    for (final g in groups) {
      if (g.length > s.gap * 0.9) continue;
      var weighted = 0.0;
      var weight = 0;
      for (final c in g) {
        weighted += c[0] * c[1];
        weight += c[1];
      }
      final center = weighted / weight;
      if (center < s.x0 + 3 || center > s.x1 - 3) continue;
      centers.add(center);
    }
    centers.sort();
    // Double barlines (repeat signs) are one measure boundary, not two
    // microscopic measures.
    final merged = <double>[];
    for (final c in centers) {
      if (merged.isEmpty || c - merged.last > s.gap * 1.1) {
        merged.add(c);
      } else {
        merged[merged.length - 1] = (merged.last + c) / 2;
      }
    }
    return merged;
  }

  static int? _nearestLine(
    _System s,
    double cy, {
    double toleranceScale = 0.5,
  }) {
    var bestRow = -1;
    var bestDist = double.infinity;
    for (var i = 0; i < s.lines.length; i++) {
      final d = (cy - s.lines[i].y).abs();
      if (d < bestDist) {
        bestDist = d;
        bestRow = i;
      }
    }
    final tolerance = math.max(3.0, s.gap * toleranceScale);
    return bestDist <= tolerance ? bestRow : null;
  }
}
