import 'package:flutter/material.dart';

import '../core/chords.dart';
import '../models/models.dart';
import '../theme.dart';

/// A compact six-string chord box. Fret 0 is an open string, -1 a muted string.
class ChordDiagram extends StatelessWidget {
  const ChordDiagram({
    super.key,
    required this.chord,
    this.width = 112,
    this.onPaper = true,
    this.showName = true,
  });

  final ChordDef chord;
  final double width;
  final bool onPaper;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final diagramHeight = width * 0.86;
    final ink = onPaper ? AppColors.ink : AppColors.text;
    final accent = onPaper ? const Color(0xFFA86616) : AppColors.amber;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: width,
          height: diagramHeight,
          child: CustomPaint(
            painter: _ChordPainter(chord: chord, ink: ink, accent: accent),
          ),
        ),
        if (showName) ...[
          const SizedBox(height: 3),
          Text(
            chord.name,
            style: TextStyle(
              color: ink,
              fontSize: width < 100 ? 13 : 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ],
    );
  }
}

class _ChordPainter extends CustomPainter {
  _ChordPainter({required this.chord, required this.ink, required this.accent});

  final ChordDef chord;
  final Color ink;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final frets = chord.frets;
    final base = chordDiagramBaseFret(frets);
    final topY = 20.0;
    final bottomY = size.height - 6;
    final left = 13.0;
    final right = size.width - 7;
    final gap = (right - left) / 5;
    final rowGap = (bottomY - topY) / 5;
    final linePaint = Paint()
      ..color = ink.withValues(alpha: 0.55)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final thick = Paint()
      ..color = ink.withValues(alpha: 0.9)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    // Nut or base-fret marker.
    if (base == 1) {
      canvas.drawLine(Offset(left, topY), Offset(right, topY), thick);
    } else {
      final label = TextPainter(
        text: TextSpan(
          text: '${base}fr',
          style: TextStyle(
            color: accent,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(0, topY - 2));
    }
    for (var fret = 0; fret <= 5; fret++) {
      final y = topY + rowGap * fret;
      canvas.drawLine(Offset(left, y), Offset(right, y), linePaint);
    }
    for (var s = 0; s < 6; s++) {
      final x = left + gap * s;
      canvas.drawLine(Offset(x, topY), Offset(x, bottomY), linePaint);
    }

    for (var s = 0; s < 6; s++) {
      final fret = s < frets.length ? frets[s] : -1;
      final x = left + gap * s;
      if (fret < 0) {
        // A muted string gets a small × above the nut.
        final p = Paint()
          ..color = ink.withValues(alpha: 0.55)
          ..strokeWidth = 1.2;
        canvas.drawLine(Offset(x - 3, 6), Offset(x + 3, 12), p);
        canvas.drawLine(Offset(x + 3, 6), Offset(x - 3, 12), p);
      } else if (fret == 0) {
        canvas.drawCircle(
          Offset(x, 11),
          3.2,
          Paint()..color = ink.withValues(alpha: 0.75),
        );
      } else {
        final rel = fret - base;
        final row = rel.clamp(0, 4);
        final y = topY + rowGap * (row + 0.5);
        canvas.drawCircle(Offset(x, y), gap * 0.31, Paint()..color = accent);
        if (rel < 0 || rel > 4) {
          final t = TextPainter(
            text: TextSpan(
              text: '$fret',
              style: TextStyle(
                color: ink,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          t.paint(canvas, Offset(x - t.width / 2, y + gap * 0.33));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChordPainter oldDelegate) =>
      oldDelegate.chord != chord ||
      oldDelegate.ink != ink ||
      oldDelegate.accent != accent;
}
