import 'dart:math' as math;

import '../models/models.dart';

class ParsedTab {
  const ParsedTab({required this.score, required this.message});
  final Score score;
  final String message;
}

/// Parses plain-text six-line guitar tablature (and text recognized from a
/// clean image) into an editable draft. This is deliberately transparent: the
/// output is always unconfirmed until a human reviews every measure.
class AsciiTabParser {
  AsciiTabParser._();

  static final RegExp _tabAllowed = RegExp(
    r'^[0-9a-zA-Zhpbrstx~/\\|<>()._\-\s]+$',
  );

  static bool _looksLikeTabLine(String line) {
    final t = line.trimRight();
    if (!t.contains('|')) return false;
    final first = t.indexOf('|');
    final prefix = t.substring(0, first).trim();
    if (prefix.length > 12) return false;
    if (prefix.isNotEmpty &&
        !RegExp(
          r'^[eEBGDA]?\s*(?:string)?$',
          caseSensitive: false,
        ).hasMatch(prefix)) {
      return false;
    }
    final body = t.substring(first);
    return body.length >= 3 && _tabAllowed.hasMatch(body);
  }

  static List<String> _bodies(String line) {
    final t = line.trimRight();
    final first = t.indexOf('|');
    var body = first >= 0 ? t.substring(first + 1) : t;
    if (body.endsWith('|')) body = body.substring(0, body.length - 1);
    return body.split('|');
  }

  static ParsedTab parse(String raw, {String? fallbackTitle}) {
    final lines = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final measures = <Measure>[];
    var systems = 0;
    var i = 0;
    while (i <= lines.length - 6) {
      final rows = lines.sublist(i, i + 6);
      final valid = rows.every(_looksLikeTabLine);
      final hasDigits = rows.any((r) => RegExp(r'\d').hasMatch(r));
      if (!valid || !hasDigits) {
        i++;
        continue;
      }
      systems++;
      final split = rows.map(_bodies).toList(growable: false);
      final count = split.map((e) => e.length).reduce(math.max);
      for (var m = 0; m < count; m++) {
        final measure = _parseMeasure(
          split.map((r) => m < r.length ? r[m] : '').toList(growable: false),
        );
        measures.add(measure);
        if (measures.length >= 400) break;
      }
      i += 6;
    }

    if (systems == 0 || measures.isEmpty) {
      throw const FormatException('没有找到完整的六线谱。需要连续的 6 行弦线，并用 | 标出小节或分隔。');
    }

    final metaText = lines.where((l) => !_looksLikeTabLine(l)).join('\n');
    final titleMatch = RegExp(
      r'^\s*(?:title|歌名|曲名)\s*[:：]\s*(.+)$',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(metaText);
    String? naiveTitle;
    for (final l in lines) {
      final t = l.trim();
      if (t.isEmpty || _looksLikeTabLine(t)) continue;
      if (RegExp(
        r'^(bpm|key|tuning|capo|title|歌名|曲名)\b',
        caseSensitive: false,
      ).hasMatch(t)) {
        continue;
      }
      if (t.length <= 40 &&
          !RegExp(
            r'^[0-9\s\|\-hprsx~/\\.]+$',
            caseSensitive: false,
          ).hasMatch(t)) {
        naiveTitle = t;
        break;
      }
    }
    final bpmMatch = RegExp(
      r'bpm\s*[:=]?\s*(\d{2,3})',
      caseSensitive: false,
    ).firstMatch(raw);
    final bpm = (int.tryParse(bpmMatch?.group(1) ?? '') ?? 80).clamp(30, 240);
    final keyMatch = RegExp(
      r'(?:^|\s)key\s*[:=]\s*([A-Ga-g][#b]?)',
      multiLine: true,
    ).firstMatch(raw);
    final matchedTitle = titleMatch?.group(1)?.trim();
    final preferredTitle = fallbackTitle?.trim();
    final title = matchedTitle != null && matchedTitle.isNotEmpty
        ? matchedTitle
        : (preferredTitle != null && preferredTitle.isNotEmpty
              ? preferredTitle
              : (naiveTitle ?? '识别草稿'));
    final now = DateTime.now().millisecondsSinceEpoch;
    final score = Score(
      id: 'draft-$now',
      title: title,
      artist: '待补充',
      source: '六线谱自动解析',
      bpm: bpm,
      beats: 4,
      beatUnit: 4,
      keyName: keyMatch?.group(1) ?? 'C',
      tuning: kStandardTuning,
      measures: measures,
      lightPath: LightPath.sweep,
      confirmed: false,
      sourceText: raw,
      issues: [
        ReviewIssue(
          id: 'parser-review',
          message:
              '这是自动解析的草稿（共 ${measures.length} 小节、$systems 组六线谱）。请逐小节核对弦号、品位、节奏与 H/P/S 等技法标记，确认后再用于跟弹。',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    return ParsedTab(
      score: score,
      message: '已解析 $systems 组六线谱，生成 ${measures.length} 小节草稿。请在“校对乐谱”里核对。',
    );
  }

  static Measure _parseMeasure(List<String> rows) {
    final maxLen = rows.fold<int>(0, (m, r) => math.max(m, r.length));
    final events = <int, List<GuitarNote>>{};
    final mutes = <int>{};
    if (maxLen == 0) return const Measure();
    const ticks = 16 * kTicksPerSixteenth;
    int tickAt(int pos) =>
        ((pos / maxLen) * ticks / kTicksPerSixteenth).round().clamp(0, 15) *
        kTicksPerSixteenth;

    for (var row = 0; row < rows.length && row < 6; row++) {
      final text = rows[row];
      final regex = RegExp(r'\d+|(?<![A-Za-z])[xX](?![A-Za-z])');
      for (final match in regex.allMatches(text)) {
        final token = match.group(0)!;
        final tick = tickAt(match.start);
        if (token.toLowerCase() == 'x') {
          mutes.add(tick);
          continue;
        }
        final fret = int.tryParse(token);
        if (fret == null || fret < 0 || fret > 24) continue;
        final note = GuitarNote(string: row + 1, fret: fret);
        final nextToken = regex.firstMatch(text.substring(match.end));
        final lookEnd = nextToken == null
            ? math.min(text.length, match.end + 5)
            : math.min(text.length, match.end + nextToken.start);
        final look = text
            .substring(match.end, math.max(match.end, lookEnd))
            .toLowerCase();
        var technique = Technique.none;
        int? toFret;
        if (look.contains('h')) {
          technique = Technique.hammerOn;
        } else if (look.contains('p')) {
          technique = Technique.pullOff;
        } else if (look.contains('b')) {
          technique = look.contains('1/2') || look.contains('½')
              ? Technique.bendHalf
              : Technique.bendFull;
        } else if (look.contains('/') || look.contains('s')) {
          technique = Technique.slideUp;
        } else if (look.contains('\\')) {
          technique = Technique.slideDown;
        } else if (look.contains('~')) {
          technique = Technique.vibrato;
        } else if (look.contains('<')) {
          technique = Technique.harmonic;
        }
        if (nextToken != null && nextToken.group(0)!.toLowerCase() != 'x') {
          final nextFret = int.tryParse(nextToken.group(0)!);
          if (nextFret != null &&
              (technique == Technique.hammerOn ||
                  technique == Technique.pullOff ||
                  technique == Technique.slideUp ||
                  technique == Technique.slideDown)) {
            toFret = nextFret;
          }
        }
        events
            .putIfAbsent(tick, () => [])
            .add(note.copyWith(technique: technique, toFret: toFret));
      }
    }
    final allTicks = {...events.keys, ...mutes}.toList()..sort();
    final out = <TabEvent>[];
    for (var i = 0; i < allTicks.length; i++) {
      final tick = allTicks[i];
      final nextTick = i + 1 < allTicks.length ? allTicks[i + 1] : ticks;
      final duration = (nextTick - tick)
          .clamp(kTicksPerSixteenth, ticks)
          .toInt();
      final notes = events[tick];
      if (notes != null && notes.isNotEmpty) {
        notes.sort((a, b) => a.string.compareTo(b.string));
        out.add(
          TabEvent(
            kind: EventKind.note,
            tick: tick,
            duration: duration,
            notes: List.unmodifiable(notes),
          ),
        );
      } else if (mutes.contains(tick)) {
        out.add(
          TabEvent(
            kind: EventKind.mute,
            tick: tick,
            duration: duration,
            label: '闷音 / 拍弦',
          ),
        );
      }
    }
    return Measure(events: out);
  }
}
