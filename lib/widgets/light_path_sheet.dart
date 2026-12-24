import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import 'common.dart';

/// Lets the player change the light's route on the sheet without leaving the
/// score. Presets keep one-tap control for everyday playing; custom routes are
/// stored as a short, ordered polyline and sampled at constant speed.
Future<void> showLightPathEditor(
  BuildContext context, {
  required LightPath current,
  required Future<void> Function(LightPath) onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LightPathEditor(current: current, onSave: onSave),
  );
}

const _presetChoices = <(String, String)>[
  ('sweep', '匀速横扫'),
  ('diagonal', '斜向光束'),
  ('wave', '波浪起伏'),
  ('custom', '我的轨迹'),
];

class _LightPathEditor extends StatefulWidget {
  const _LightPathEditor({required this.current, required this.onSave});

  final LightPath current;
  final Future<void> Function(LightPath) onSave;

  @override
  State<_LightPathEditor> createState() => _LightPathEditorState();
}

class _LightPathEditorState extends State<_LightPathEditor> {
  static const _maxPoints = 12;

  late String _preset;
  late List<LightPoint> _points;
  late List<LightPoint> _customPoints;
  int? _dragging;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final known = _presetChoices.any((c) => c.$1 == widget.current.preset);
    if (known && widget.current.preset != 'custom') {
      _preset = widget.current.preset;
      _points = List.of(LightPath.fromPreset(_preset).points);
      _customPoints = List.of(LightPath.fromPreset('custom').points);
    } else {
      _preset = 'custom';
      final base = widget.current.points.length >= 2
          ? widget.current.points
          : LightPath.fromPreset('custom').points;
      _points = List.of(base);
      _customPoints = List.of(base);
    }
  }

  void _choosePreset(String preset) {
    setState(() {
      if (_preset == 'custom' && _points.length >= 2) {
        _customPoints = List.of(_points);
      }
      _preset = preset;
      _dragging = null;
      _points = List.of(
        preset == 'custom'
            ? _customPoints
            : LightPath.fromPreset(preset).points,
      );
    });
  }

  LightPoint _pointAt(Offset local, Size size) {
    return LightPoint(
      (local.dx / size.width).clamp(0.015, 0.985),
      (local.dy / size.height).clamp(0.03, 0.97),
    );
  }

  int? _hitPoint(Offset local, Size size) {
    for (var i = 0; i < _points.length; i++) {
      final p = _points[i];
      final dx = (p.x * size.width - local.dx);
      final dy = (p.y * size.height - local.dy);
      if (math.sqrt(dx * dx + dy * dy) <= 22) return i;
    }
    return null;
  }

  void _addPoint(Offset local, Size size) {
    if (_preset != 'custom') {
      showAppToast(context, '先选择「自定义」，再点按或拖动绘制路径');
      return;
    }
    final hit = _hitPoint(local, size);
    if (hit != null) {
      _dragging = hit;
      setState(() {});
      return;
    }
    if (_points.length >= _maxPoints) {
      showAppToast(context, '最多 12 个轨迹点，可直接拖动节点调整');
      return;
    }
    setState(() {
      _points.add(_pointAt(local, size));
      _dragging = _points.length - 1;
    });
  }

  void _startDrag(DragStartDetails details, Size size) {
    _addPoint(details.localPosition, size);
  }

  void _updateDrag(DragUpdateDetails details, Size size) {
    if (_preset != 'custom' || _dragging == null) return;
    final index = _dragging!;
    if (index >= _points.length) return;
    setState(() {
      _points[index] = _pointAt(details.localPosition, size);
    });
  }

  void _undoPoint() {
    if (_preset != 'custom') return;
    if (_points.length <= 2) {
      showAppToast(context, '自定义轨迹至少需要两个点');
      return;
    }
    setState(() => _points.removeLast());
  }

  void _resetCustom() {
    setState(() {
      _preset = 'custom';
      _dragging = null;
      _points = List.of(LightPath.fromPreset('custom').points);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_preset == 'custom' && _points.length < 2) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        LightPath(preset: _preset, points: List.unmodifiable(_points)),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showAppToast(context, '轨迹暂未保存成功，请再试一次');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCustom = _preset == 'custom';
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '光线轨迹',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Text(
                '选一条路线，或亲手画一条。播放时光线仍按谱面时间匀速前进，只改变它在纸上的走法。',
                style: TextStyle(color: AppColors.muted, height: 1.55),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final choice in _presetChoices)
                    ChoiceChip(
                      label: Text(choice.$2),
                      selected: _preset == choice.$1,
                      onSelected: (_) => _choosePreset(choice.$1),
                      selectedColor: AppColors.amber,
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(
                        color: _preset == choice.$1
                            ? AppColors.amber
                            : AppColors.line,
                      ),
                      labelStyle: TextStyle(
                        color: _preset == choice.$1
                            ? AppColors.ink
                            : AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                      showCheckmark: false,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final previewSize = Size(constraints.maxWidth, 168);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      if (isCustom) _addPoint(d.localPosition, previewSize);
                    },
                    onPanStart: (d) => _startDrag(d, previewSize),
                    onPanUpdate: (d) => _updateDrag(d, previewSize),
                    onPanEnd: (_) => _dragging = null,
                    onPanCancel: () => _dragging = null,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(
                        width: previewSize.width,
                        height: previewSize.height,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(
                              painter: _PathPreviewPainter(
                                path: LightPath(
                                  preset: _preset,
                                  points: _points,
                                ),
                                activeNode: _dragging,
                                editable: isCustom,
                              ),
                            ),
                            Positioned(
                              top: 10,
                              left: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.ink.withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isCustom
                                      ? '点按添加节点 · 拖动节点改变路线'
                                      : '选择「自定义」即可亲手绘制',
                                  style: const TextStyle(
                                    color: AppColors.paperHigh,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isCustom
                          ? '按颜色的点序走：起点 → 节点 → 终点。拖动节点时可直接点按空白处加新点。'
                          : '当前为预设路线，切到「自定义」后可重画；已画好的自定义路线会保留。',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isCustom ? _undoPoint : null,
                      icon: const Icon(Icons.undo_rounded, size: 17),
                      label: Text('撤销节点 (${_points.length})'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isCustom ? _resetCustom : null,
                      icon: const Icon(Icons.restart_alt_rounded, size: 17),
                      label: const Text('恢复默认'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.ink,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_saving ? '正在保存…' : '保存这条轨迹'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PathPreviewPainter extends CustomPainter {
  const _PathPreviewPainter({
    required this.path,
    required this.activeNode,
    required this.editable,
  });

  final LightPath path;
  final int? activeNode;
  final bool editable;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = AppColors.paper);

    // A quiet six-string reminder: the preview sits on a sheet, not a map.
    final sheetLeft = size.width * 0.04;
    final sheetRight = size.width * 0.96;
    final stringPaint = Paint()
      ..color = AppColors.inkLine.withValues(alpha: 0.38)
      ..strokeWidth = 1;
    for (var i = 0; i < 6; i++) {
      final y = size.height * (0.20 + i * 0.12);
      canvas.drawLine(Offset(sheetLeft, y), Offset(sheetRight, y), stringPaint);
    }
    final barPaint = Paint()
      ..color = AppColors.inkLine.withValues(alpha: 0.34)
      ..strokeWidth = 1.5;
    for (final x in [0.30, 0.64]) {
      canvas.drawLine(
        Offset(size.width * x, size.height * 0.17),
        Offset(size.width * x, size.height * 0.85),
        barPaint,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds.deflate(1), const Radius.circular(18)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.inkLine.withValues(alpha: 0.5),
    );

    final points = path.points;
    if (points.length >= 2) {
      final route = Path()
        ..moveTo(points.first.x * size.width, points.first.y * size.height);
      for (final p in points.skip(1)) {
        route.lineTo(p.x * size.width, p.y * size.height);
      }
      final glow = Paint()
        ..color = AppColors.amber.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final line = Paint()
        ..color = AppColors.amber
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(route, glow);
      canvas.drawPath(route, line);
    }

    final ring = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.fill;
    final dot = Paint()..color = AppColors.paperHigh;
    final active = Paint()..color = const Color(0xFF116D62);
    for (var i = 0; i < points.length; i++) {
      final center = Offset(
        points[i].x * size.width,
        points[i].y * size.height,
      );
      final isActive = activeNode == i;
      canvas.drawCircle(center, isActive ? 10 : 8, isActive ? active : ring);
      canvas.drawCircle(center, isActive ? 5 : 4, dot);
      _text(
        canvas,
        '${i + 1}',
        center + const Offset(0, -16),
        color: editable ? AppColors.ink : AppColors.inkMuted,
        fontSize: 10,
      );
    }

    if (points.isNotEmpty) {
      final end = Offset(
        points.last.x * size.width,
        points.last.y * size.height,
      );
      _text(
        canvas,
        '终点',
        end + const Offset(0, 17),
        color: AppColors.inkMuted,
        fontSize: 10,
      );
    }
  }

  void _text(
    Canvas canvas,
    String value,
    Offset center, {
    required Color color,
    required double fontSize,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _PathPreviewPainter oldDelegate) {
    return oldDelegate.path != path ||
        oldDelegate.activeNode != activeNode ||
        oldDelegate.editable != editable;
  }
}
