import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../core/compiler.dart';
import '../models/models.dart';
import '../theme.dart';

/// A horizontally scrollable, sheet-paper tablature stage. The moving light is
/// painted directly on canvas at 60 fps from [tick]; no network or heavy
/// assets are involved.
class GuitarTabView extends StatefulWidget {
  const GuitarTabView({
    super.key,
    required this.timeline,
    required this.tick,
    required this.onSeek,
    this.path = LightPath.sweep,
    this.playing = false,
    this.showGuidance = true,
    this.lightOffsetTicks = 0,
  });

  final CompiledTimeline timeline;
  final ValueListenable<double> tick;
  final ValueChanged<double> onSeek;
  final LightPath path;
  final bool playing;
  final bool showGuidance;
  final double lightOffsetTicks;

  @override
  State<GuitarTabView> createState() => _GuitarTabViewState();
}

class _GuitarTabViewState extends State<GuitarTabView> {
  static const double _stageHeight = 252;
  final ScrollController _scroll = ScrollController();
  double _lastFollow = -1;

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_follow);
  }

  @override
  void didUpdateWidget(covariant GuitarTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tick != widget.tick) {
      oldWidget.tick.removeListener(_follow);
      widget.tick.addListener(_follow);
    }
  }

  @override
  void dispose() {
    widget.tick.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  void _follow() {
    if (!mounted || !_scroll.hasClients) return;
    final total = widget.timeline.totalTicks;
    if (total <= 0) return;
    final t = ((widget.tick.value + widget.lightOffsetTicks) / total).clamp(
      0.0,
      1.0,
    );
    if ((t - _lastFollow).abs() < 0.0001) return;
    _lastFollow = t;
    final point = widget.path.sample(t);
    final max = _scroll.position.maxScrollExtent;
    if (max <= 1) return;
    final viewport = _scroll.position.viewportDimension;
    final contentWidth = max + viewport;
    final orbX = point.x * contentWidth;
    final target = (orbX - viewport * 0.44).clamp(0.0, max);
    // Follow directly; a jump on a 16 ms clock looks like a smooth glide,
    // whereas starting a new animation every frame would stutter.
    _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final measureCount = widget.timeline.measureOrder.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final measureWidth = viewportWidth < 520 ? 310.0 : 356.0;
        final contentWidth = measureWidth * measureCount;
        return ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.paper,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.paperHigh,
                  AppColors.paper,
                  AppColors.paperShade,
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFD8C6A2), width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x50000000),
                  blurRadius: 26,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: SizedBox(
              height: _stageHeight,
              width: double.infinity,
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) {
                    final fraction = (d.localPosition.dx / contentWidth).clamp(
                      0.0,
                      1.0,
                    );
                    widget.onSeek(
                      (fraction * widget.timeline.totalTicks -
                              widget.lightOffsetTicks)
                          .clamp(0.0, widget.timeline.totalTicks.toDouble()),
                    );
                  },
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size(contentWidth, _stageHeight),
                      painter: _TabPainter(
                        timeline: widget.timeline,
                        tick: widget.tick,
                        measureWidth: measureWidth,
                        path: widget.path,
                        playing: widget.playing,
                        showGuidance: widget.showGuidance,
                        lightOffsetTicks: widget.lightOffsetTicks,
                        repaint: widget.tick,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabPainter extends CustomPainter {
  _TabPainter({
    required this.timeline,
    required this.tick,
    required this.measureWidth,
    required this.path,
    required this.playing,
    required this.showGuidance,
    required this.lightOffsetTicks,
    super.repaint,
  });

  final CompiledTimeline timeline;
  final ValueListenable<double> tick;
  final double measureWidth;
  final LightPath path;
  final bool playing;
  final bool showGuidance;
  final double lightOffsetTicks;

  static const double _top = 14;
  static const double _stringTop = 66;
  static const double _stringGap = 16;
  static const double _padX = 18;

  @override
  void paint(Canvas canvas, Size size) {
    final score = timeline.score;
    const ink = AppColors.ink;
    const muted = AppColors.inkMuted;
    const amber = Color(0xFFB86C12);
    final total = timeline.totalTicks;
    final currentTick = total <= 0
        ? 0.0
        : (tick.value + lightOffsetTicks).clamp(0.0, total.toDouble());
    final progress = total <= 0 ? 0.0 : currentTick / total;
    final tpm = timeline.ticksPerMeasure;

    // Subtle paper grain: a few faint ruled lines under the notation.
    final grain = Paint()..color = AppColors.ink.withValues(alpha: 0.025);
    for (var y = 22.0; y < size.height; y += 9) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grain);
    }

    final linePaint = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.6)
      ..strokeWidth = 1.0;
    final faint = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.12)
      ..strokeWidth = 0.8;
    final strong = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.82)
      ..strokeWidth = 1.7;

    final activeMeasure = tpm <= 0
        ? 0
        : (currentTick / tpm).floor().clamp(
            0,
            math.max(0, timeline.measureOrder.length - 1),
          );
    for (var em = 0; em < timeline.measureOrder.length; em++) {
      final sourceIndex = timeline.measureOrder[em];
      if (sourceIndex < 0 || sourceIndex >= score.measures.length) continue;
      final measure = score.measures[sourceIndex];
      final start = em * measureWidth;
      final left = start + _padX;
      final contentW = measureWidth - _padX * 2;
      final right = left + contentW;

      // Current measure receives a soft warm wash.
      if (em == activeMeasure && (playing || showGuidance)) {
        final wash = Paint()..color = AppColors.amber.withValues(alpha: 0.075);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              start + 5,
              _top + 2,
              measureWidth - 10,
              size.height - 20,
            ),
            const Radius.circular(12),
          ),
          wash,
        );
      }

      // Six TAB strings.
      for (var s = 0; s < 6; s++) {
        final y = _stringTop + _stringGap * s;
        canvas.drawLine(Offset(left, y), Offset(right, y), linePaint);
      }
      // Beat ruler and faint beat guides.
      final beats = score.beats;
      for (var b = 0; b <= beats; b++) {
        final x = left + contentW * b / beats;
        canvas.drawLine(
          Offset(x, _stringTop - 8),
          Offset(x, _stringTop + _stringGap * 5 + 8),
          faint,
        );
      }
      canvas.drawLine(
        Offset(start + 5, _top + 7),
        Offset(start + 5, _stringTop + _stringGap * 5 + 10),
        faint,
      );
      canvas.drawLine(
        Offset(left, _stringTop - 10),
        Offset(left, _stringTop + _stringGap * 5 + 10),
        strong,
      );
      canvas.drawLine(
        Offset(right, _stringTop - 10),
        Offset(right, _stringTop + _stringGap * 5 + 10),
        strong,
      );

      // Measure number and repeat marks.
      _drawText(
        canvas,
        '${em + 1}',
        Offset(left, _top + 1),
        TextStyle(
          color: muted,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      );
      if (measure.repeatStart) {
        _drawText(
          canvas,
          '𝄆',
          Offset(left + 4, _stringTop - 25),
          TextStyle(color: ink, fontSize: 19, fontWeight: FontWeight.w700),
        );
      }
      if (measure.repeatEnd != null) {
        _drawText(
          canvas,
          '×${measure.repeatEnd}',
          Offset(right - 26, _stringTop - 30),
          TextStyle(color: amber, fontSize: 11, fontWeight: FontWeight.w800),
        );
        canvas.drawLine(
          Offset(right - 4, _stringTop - 10),
          Offset(right - 4, _stringTop + _stringGap * 5 + 10),
          strong,
        );
      }

      final events = [...measure.events]
        ..sort((a, b) => a.tick.compareTo(b.tick));
      TabEvent? activeEvent;
      if (em == activeMeasure) {
        for (final e in events) {
          if (e.tick <= (currentTick - em * tpm) + 2) activeEvent = e;
        }
      }

      for (final e in events) {
        final frac = (e.tick / tpm).clamp(0.0, 1.0);
        final x = left + frac * contentW;
        final isActive =
            em == activeMeasure &&
            identical(e, activeEvent) &&
            (playing || showGuidance);

        // Chord symbol sits above the TAB.
        if (e.chord != null && e.chord!.isNotEmpty) {
          _drawText(
            canvas,
            e.chord!,
            Offset(x, 30),
            TextStyle(
              color: amber,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              fontFamily: 'serif',
            ),
          );
        }

        if (e.kind == EventKind.rest) {
          _drawText(
            canvas,
            '休',
            Offset(x, _stringTop + _stringGap * 2 + 2),
            TextStyle(
              color: muted.withValues(alpha: 0.75),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          );
          continue;
        }
        if (e.kind == EventKind.percussion || e.kind == EventKind.mute) {
          final p = Paint()
            ..color = isActive ? amber : ink.withValues(alpha: 0.84)
            ..strokeWidth = isActive ? 2.2 : 1.6;
          final cy = _stringTop + _stringGap * 2 + 4;
          canvas.drawLine(Offset(x - 7, cy - 10), Offset(x + 7, cy + 10), p);
          canvas.drawLine(Offset(x + 7, cy - 10), Offset(x - 7, cy + 10), p);
          _drawText(
            canvas,
            e.kind == EventKind.mute ? '切音' : '拍弦',
            Offset(x - 9, _stringTop + _stringGap * 5 + 22),
            TextStyle(
              color: isActive ? amber : muted,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          );
          _drawTechnique(canvas, e, x, amber, muted);
          continue;
        }

        if (isActive) {
          final glow = Paint()
            ..color = AppColors.amber.withValues(alpha: 0.24)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
          canvas.drawCircle(Offset(x, _stringTop + _stringGap * 2.5), 17, glow);
        }

        for (final note in e.notes) {
          final stringIndex = (note.string - 1).clamp(0, 5);
          final y = _stringTop + _stringGap * stringIndex;
          final text = note.fret < 0 ? '×' : '${note.fret}';
          final tp = TextPainter(
            text: TextSpan(
              text: text,
              style: TextStyle(
                color: isActive ? amber : ink,
                fontSize: note.fret.toString().length > 1 ? 10.5 : 12.2,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final box = Rect.fromCenter(
            center: Offset(x, y),
            width: tp.width + 6.5,
            height: 12.5,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(box, const Radius.circular(3.5)),
            Paint()..color = AppColors.paperHigh.withValues(alpha: 0.98),
          );
          tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
        }

        // Strum / pick direction.
        if (e.direction == 'up' || e.direction == 'down') {
          final arrow = e.direction == 'up' ? '↑' : '↓';
          _drawText(
            canvas,
            arrow,
            Offset(x - 5, _stringTop + _stringGap * 5 + 9),
            TextStyle(
              color: isActive ? amber : amber.withValues(alpha: 0.8),
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          );
        } else if (e.kind == EventKind.pick) {
          _drawText(
            canvas,
            '▽',
            Offset(x - 5, _stringTop + _stringGap * 5 + 9),
            TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700),
          );
        }
        _drawTechnique(canvas, e, x, amber, muted);
        if (e.lyric != null && e.lyric!.isNotEmpty) {
          _drawText(
            canvas,
            e.lyric!,
            Offset(x, size.height - 25),
            TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w500),
          );
        }
      }

      // Subtle column tick marks for 16th-note grid.
      for (var i = 1; i < 16; i++) {
        final x = left + contentW * i / 16;
        canvas.drawLine(
          Offset(x, _stringTop + _stringGap * 5 + 10),
          Offset(x, _stringTop + _stringGap * 5 + 14),
          Paint()..color = AppColors.ink.withValues(alpha: 0.2),
        );
      }
    }

    // Soft amber path line (visual guide for custom trajectories).
    if (showGuidance && path.points.length >= 2) {
      final pathPaint = Paint()
        ..color = AppColors.amber.withValues(alpha: 0.23)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final p = Path();
      for (var i = 0; i < path.points.length; i++) {
        final pt = _pathPoint(path.points[i], size);
        if (i == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(p, pathPaint);
    }

    // Precise vertical reading beam at the current tick.
    if (timeline.measureOrder.isNotEmpty && (playing || showGuidance)) {
      final em = (currentTick / tpm).floor().clamp(
        0,
        timeline.measureOrder.length - 1,
      );
      final local = currentTick - em * tpm;
      final x =
          em * measureWidth +
          _padX +
          (local / tpm).clamp(0.0, 1.0) * (measureWidth - _padX * 2);
      final top = _stringTop - 20;
      final bottom = _stringTop + _stringGap * 5 + 20;
      final halo = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.amber.withValues(alpha: 0),
            AppColors.amber.withValues(alpha: 0.72),
            AppColors.amber.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(x - 12, top, 24, bottom - top))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawRect(Rect.fromLTWH(x - 12, top, 24, bottom - top), halo);
      final beam = Paint()
        ..color = const Color(0xFFD87A16)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), beam);
      canvas.drawCircle(
        Offset(x, _stringTop - 16),
        3.4,
        Paint()
          ..color = const Color(0xFFFFD27A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
      );
    }

    // A glowing orb travels the selected trajectory at constant arc length.
    if (path.points.length >= 2) {
      final pt = _pathPoint(path.sample(progress), size);
      final glow = Paint()
        ..color = AppColors.amber.withValues(alpha: 0.60)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
      canvas.drawCircle(pt, 13, glow);
      canvas.drawCircle(pt, 5.0, Paint()..color = const Color(0xFFFFB84D));
      canvas.drawCircle(pt, 2.3, Paint()..color = const Color(0xFFFFF3D6));
      // A short luminous tail builds a sense of speed.
      for (var i = 1; i <= 4; i++) {
        final back = _pathPoint(
          path.sample((progress - i * 0.009).clamp(0.0, 1.0)),
          size,
        );
        canvas.drawCircle(
          back,
          4.0 - i * 0.7,
          Paint()..color = AppColors.amber.withValues(alpha: 0.30 - i * 0.055),
        );
      }
    }
  }

  Offset _pathPoint(LightPoint pt, Size size) {
    return Offset(
      _padX + pt.x.clamp(0.0, 1.0) * (size.width - _padX * 2),
      46 + pt.y.clamp(0.0, 1.0) * 122,
    );
  }

  void _drawTechnique(
    Canvas canvas,
    TabEvent e,
    double x,
    Color amber,
    Color muted,
  ) {
    if (e.technique == Technique.none) return;
    final badge = e.technique.badge;
    if (badge.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
        text: badge,
        style: TextStyle(
          color: amber,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        x - tp.width / 2 - 4,
        _stringTop + _stringGap * 5 + 25,
        tp.width + 8,
        14,
      ),
      const Radius.circular(5),
    );
    canvas.drawRRect(rect, Paint()..color = amber.withValues(alpha: 0.13));
    tp.paint(
      canvas,
      Offset(x - tp.width / 2, _stringTop + _stringGap * 5 + 27),
    );
  }

  void _drawText(Canvas canvas, String text, Offset at, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _TabPainter oldDelegate) =>
      oldDelegate.timeline != timeline ||
      oldDelegate.measureWidth != measureWidth ||
      oldDelegate.path != path ||
      oldDelegate.playing != playing ||
      oldDelegate.showGuidance != showGuidance ||
      oldDelegate.lightOffsetTicks != lightOffsetTicks;
}
