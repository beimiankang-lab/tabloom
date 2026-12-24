import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/chords.dart';
import '../core/ocr_service.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.score});
  final Score score;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late Score _draft;
  late final TextEditingController _title;
  late final TextEditingController _artist;
  late final TextEditingController _bpm;
  late final TextEditingController _beats;
  late final TextEditingController _beatUnit;
  late final TextEditingController _key;
  late final TextEditingController _capo;
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.score;
    _title = TextEditingController(text: _draft.title);
    _artist = TextEditingController(text: _draft.artist);
    _bpm = TextEditingController(text: '${_draft.bpm}');
    _beats = TextEditingController(text: '${_draft.beats}');
    _beatUnit = TextEditingController(text: '${_draft.beatUnit}');
    _key = TextEditingController(text: _draft.keyName);
    _capo = TextEditingController(text: '${_draft.capo}');
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _bpm.dispose();
    _beats.dispose();
    _beatUnit.dispose();
    _key.dispose();
    _capo.dispose();
    super.dispose();
  }

  void _markDirty(VoidCallback fn) {
    setState(() {
      fn();
      _dirty = true;
    });
  }

  int get _measureTicks => _draft.ticksPerMeasure;

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      showAppToast(context, '曲名不能为空');
      return;
    }
    final bpm = int.tryParse(_bpm.text.trim());
    final beats = int.tryParse(_beats.text.trim());
    final unit = int.tryParse(_beatUnit.text.trim());
    final capo = int.tryParse(_capo.text.trim()) ?? 0;
    if (bpm == null || bpm < 30 || bpm > 240) {
      showAppToast(context, 'BPM 请输入 30–240 之间的整数');
      return;
    }
    if (beats == null ||
        beats < 1 ||
        beats > 16 ||
        unit == null ||
        !const [1, 2, 4, 8, 16].contains(unit)) {
      showAppToast(context, '拍号请填写 1–16 拍，分母选择 1 / 2 / 4 / 8 / 16');
      return;
    }
    final key = _key.text.trim();
    setState(() => _saving = true);
    final c = AppScope.of(context);
    final newMeasureTicks = kTicksPerQuarter * 4 * beats ~/ unit;
    final updatedMeasures = _draft.measures
        .map((m) {
          final events = m.events
              .map(
                (e) => e.tick >= newMeasureTicks
                    ? e.copyWith(
                        tick: math.max(0, newMeasureTicks - 240),
                        duration: math.min(e.duration, 240),
                      )
                    : (e.tick + e.duration > newMeasureTicks
                          ? e.copyWith(
                              duration: math.max(30, newMeasureTicks - e.tick),
                            )
                          : e),
              )
              .toList(growable: false);
          return m.copyWith(events: events);
        })
        .toList(growable: false);
    final updated = _draft.copyWith(
      title: title,
      artist: _artist.text.trim().isEmpty ? '未知作者' : _artist.text.trim(),
      bpm: bpm,
      beats: beats,
      beatUnit: unit,
      keyName: key.isEmpty ? 'C' : key,
      capo: capo.clamp(0, 12),
      measures: updatedMeasures,
      confirmed: false,
    );
    try {
      await c.saveEditedScore(updated);
      if (!mounted) return;
      showAppToast(context, '已保存到本机曲库');
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(context, '保存失败，请稍后再试');
    }
  }

  Future<void> _editEvent(int measureIndex, int? eventIndex) async {
    final measure = _draft.measures[measureIndex];
    final existing = eventIndex == null ? null : measure.events[eventIndex];
    final result = await showModalBottomSheet<_EventEditResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EventEditorSheet(
        event: existing,
        measureTicks: _measureTicks,
        nextTick: existing == null
            ? (measure.events.isEmpty
                  ? 0
                  : math.min(
                      _measureTicks - 240,
                      measure.events.map((e) => e.tick).reduce(math.max) + 240,
                    ))
            : existing.tick,
        customChords: _draft.customChords,
      ),
    );
    if (result == null || !mounted) return;
    _markDirty(() {
      final events = measure.events.toList();
      if (result.deleted) {
        if (eventIndex != null) events.removeAt(eventIndex);
      } else if (result.event != null) {
        if (eventIndex == null) {
          events.add(result.event!);
        } else {
          events[eventIndex] = result.event!;
        }
      }
      events.sort((a, b) => a.tick.compareTo(b.tick));
      _draft = _draft.copyWith(
        measures: [..._draft.measures]
          ..[measureIndex] = measure.copyWith(events: events),
        confirmed: false,
      );
    });
  }

  void _addMeasure() {
    _markDirty(() {
      _draft = _draft.copyWith(
        measures: [..._draft.measures, const Measure()],
        confirmed: false,
      );
    });
  }

  void _removeLastMeasure() async {
    if (_draft.measures.length <= 1) {
      showAppToast(context, '至少保留一个小节');
      return;
    }
    final ok = await showConfirmDialog(
      context,
      title: '删除最后一个小节？',
      message: '第 ${_draft.measures.length} 小节里的音符会一起移除。',
      confirmLabel: '删除小节',
      destructive: true,
    );
    if (!ok || !mounted) return;
    _markDirty(() {
      _draft = _draft.copyWith(
        measures: _draft.measures.sublist(0, _draft.measures.length - 1),
        confirmed: false,
      );
    });
  }

  void _toggleRepeat(int index, {required bool start}) {
    _markDirty(() {
      final m = _draft.measures[index];
      final updated = start
          ? m.copyWith(repeatStart: !m.repeatStart)
          : m.copyWith(repeatEnd: m.repeatEnd == null ? 2 : null);
      _draft = _draft.copyWith(
        measures: [..._draft.measures]..[index] = updated,
        confirmed: false,
      );
    });
  }

  void _toggleIssue(int index) {
    _markDirty(() {
      final list = _draft.issues.toList();
      list[index] = list[index].copyWith(resolved: !list[index].resolved);
      _draft = _draft.copyWith(issues: list);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pendingIssues = _draft.issues.where((e) => !e.resolved).toList();
    return PageScaffold(
      title: '校对曲谱',
      subtitle: _dirty ? '有未保存的修改' : '改到顺眼，再按下保存',
      actions: [
        if (_dirty)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: AppPill(label: '已修改', color: AppColors.amber, filled: true),
          ),
      ],
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                if (_draft.sourcePath != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TabloomCard(
                      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                      radius: 18,
                      color: AppColors.teal.withValues(alpha: 0.08),
                      borderColor: AppColors.teal.withValues(alpha: 0.25),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.picture_as_pdf_rounded,
                            color: AppColors.teal,
                            size: 21,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              '对照导入的原谱一起校对，补全节奏、和弦与技法。',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    SourcePreviewScreen(score: _draft),
                              ),
                            ),
                            child: const Text('看原谱'),
                          ),
                        ],
                      ),
                    ),
                  ),
                TabloomCard(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle(
                        '基本信息',
                        subtitle: '曲名、速度与拍号会直接影响光线速度与合成音频。',
                      ),
                      const SizedBox(height: 14),
                      _Field(
                        label: '曲名',
                        controller: _title,
                        onChanged: (_) => _markDirty(() {}),
                      ),
                      const SizedBox(height: 10),
                      _Field(
                        label: '作者 / 演奏者',
                        controller: _artist,
                        onChanged: (_) => _markDirty(() {}),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _Field(
                              label: 'BPM',
                              controller: _bpm,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => _markDirty(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _Field(
                              label: '调性',
                              controller: _key,
                              onChanged: (_) => _markDirty(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _Field(
                              label: '变调夹',
                              controller: _capo,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => _markDirty(() {}),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _Field(
                              label: '每小节拍数',
                              controller: _beats,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => _markDirty(() {}),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Field(
                              label: '拍的时值',
                              controller: _beatUnit,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => _markDirty(() {}),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Text(
                        '拍号示例：4/4 填 4 与 4；3/4 填 3 与 4；6/8 填 6 与 8。拍号改变后，小节边界会按新拍号重算。',
                        style: TextStyle(
                          color: AppColors.muted.withValues(alpha: 0.9),
                          fontSize: 11.5,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_draft.issues.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionTitle(
                    '待确认的提示',
                    trailing: Text(
                      '${pendingIssues.length} 条未处理',
                      style: const TextStyle(
                        color: AppColors.amberSoft,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  ..._draft.issues.asMap().entries.map((entry) {
                    final issue = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _toggleIssue(entry.key),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                          decoration: BoxDecoration(
                            color: issue.resolved
                                ? AppColors.surface
                                : AppColors.amber.withValues(alpha: 0.075),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: issue.resolved
                                  ? AppColors.line
                                  : AppColors.amber.withValues(alpha: 0.32),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                issue.resolved
                                    ? Icons.check_circle_rounded
                                    : Icons.warning_amber_rounded,
                                size: 18,
                                color: issue.resolved
                                    ? AppColors.muted
                                    : AppColors.amber,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  issue.message,
                                  style: TextStyle(
                                    color: issue.resolved
                                        ? AppColors.muted
                                        : AppColors.text,
                                    fontSize: 12.5,
                                    height: 1.55,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SectionTitle(
                        '谱面事件',
                        subtitle: '${_draft.measureCount} 小节 · 点击任意事件修改',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _addMeasure,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('加一小节'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _draft.measures.length,
                  itemBuilder: (_, index) => _MeasureCard(
                    index: index,
                    measure: _draft.measures[index],
                    ticksPerMeasure: _measureTicks,
                    onEditEvent: (ei) => _editEvent(index, ei),
                    onAddEvent: () => _editEvent(index, null),
                    onToggleRepeatStart: () =>
                        _toggleRepeat(index, start: true),
                    onToggleRepeatEnd: () => _toggleRepeat(index, start: false),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _removeLastMeasure,
                  icon: const Icon(
                    Icons.remove_circle_outline_rounded,
                    size: 18,
                    color: AppColors.rose,
                  ),
                  label: const Text(
                    '删除最后一个小节',
                    style: TextStyle(color: AppColors.rose),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SourcePreviewScreen(score: _draft),
                      ),
                    ),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('预览曲谱'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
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
                        : const Icon(Icons.check_rounded, size: 19),
                    label: Text(_saving ? '保存中…' : '保存修改'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MeasureCard extends StatelessWidget {
  const _MeasureCard({
    required this.index,
    required this.measure,
    required this.ticksPerMeasure,
    required this.onEditEvent,
    required this.onAddEvent,
    required this.onToggleRepeatStart,
    required this.onToggleRepeatEnd,
  });

  final int index;
  final Measure measure;
  final int ticksPerMeasure;
  final ValueChanged<int> onEditEvent;
  final VoidCallback onAddEvent;
  final VoidCallback onToggleRepeatStart;
  final VoidCallback onToggleRepeatEnd;

  @override
  Widget build(BuildContext context) {
    final events = sortedEvents(measure.events);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TabloomCard(
        padding: const EdgeInsets.fromLTRB(13, 11, 10, 10),
        radius: 19,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${index + 1}'.padLeft(2, '0'),
                    style: const TextStyle(
                      color: AppColors.amberSoft,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    events.isEmpty ? '空白小节' : '${events.length} 个事件',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ),
                _MiniToggle(
                  label: '反复起点',
                  on: measure.repeatStart,
                  onTap: onToggleRepeatStart,
                ),
                const SizedBox(width: 5),
                _MiniToggle(
                  label: measure.repeatEnd == null
                      ? '反复 ×2'
                      : '反复 ${measure.repeatEnd} 次',
                  on: measure.repeatEnd != null,
                  onTap: onToggleRepeatEnd,
                ),
              ],
            ),
            if (events.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10, bottom: 4),
                child: Text(
                  '还没有音符。点下面的“添加事件”开始落笔。',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              )
            else
              ...measure.events.asMap().entries.map((entry) {
                final e = entry.value;
                final notesText = e.notes.isEmpty
                    ? (e.chord ?? e.label ?? '—')
                    : e.notes.map((n) => '${n.string}弦${n.fret}品').join('  ');
                final tech = e.technique != Technique.none
                    ? e.technique.label
                    : null;
                return Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => onEditEvent(entry.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 35,
                            child: Text(
                              '${(e.tick / kTicksPerQuarter + 1).toStringAsFixed(1)}拍',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.teal.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              e.kind.label,
                              style: const TextStyle(
                                color: AppColors.teal,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  notesText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.text,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (tech != null ||
                                    e.chord != null ||
                                    e.direction != null)
                                  Text(
                                    [
                                      ?tech,
                                      if (e.chord != null) '和弦 ${e.chord}',
                                      if (e.direction != null)
                                        (e.direction == 'up' ? '↑ 上扫' : '↓ 下扫'),
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 10.5,
                                      height: 1.4,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.muted,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: onAddEvent,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('添加事件', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniToggle extends StatelessWidget {
  const _MiniToggle({
    required this.label,
    required this.on,
    required this.onTap,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(7),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: on
            ? AppColors.amber.withValues(alpha: 0.15)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: on ? AppColors.amber.withValues(alpha: 0.45) : AppColors.line,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: on ? AppColors.amberSoft : AppColors.muted,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.keyboardType,
    this.onChanged,
  });
  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: keyboardType,
    onChanged: onChanged,
    style: const TextStyle(color: AppColors.text, fontSize: 13.5),
    decoration: InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      isDense: true,
    ),
  );
}

class _EventEditResult {
  const _EventEditResult({this.event, this.deleted = false});
  final TabEvent? event;
  final bool deleted;
}

class _EventEditorSheet extends StatefulWidget {
  const _EventEditorSheet({
    required this.event,
    required this.measureTicks,
    required this.nextTick,
    required this.customChords,
  });
  final TabEvent? event;
  final int measureTicks;
  final int nextTick;
  final List<ChordDef> customChords;

  @override
  State<_EventEditorSheet> createState() => _EventEditorSheetState();
}

class _EventEditorSheetState extends State<_EventEditorSheet> {
  late EventKind _kind;
  late Technique _technique;
  late int _tick;
  late int _duration;
  String? _direction;
  late final TextEditingController _chord;
  late final TextEditingController _label;
  late final TextEditingController _lyric;
  final Map<int, TextEditingController> _frets = {
    for (var s = 1; s <= 6; s++) s: TextEditingController(),
  };
  final Map<int, TextEditingController> _targets = {
    for (var s = 1; s <= 6; s++) s: TextEditingController(),
  };

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _kind = e?.kind ?? EventKind.note;
    _technique = e?.technique ?? Technique.none;
    _tick = (e?.tick ?? widget.nextTick).clamp(
      0,
      math.max(0, widget.measureTicks - 240),
    );
    _duration = (e?.duration ?? 480).clamp(
      30,
      math.max(30, widget.measureTicks - _tick),
    );
    _direction = e?.direction;
    _chord = TextEditingController(text: e?.chord ?? '');
    _label = TextEditingController(text: e?.label ?? '');
    _lyric = TextEditingController(text: e?.lyric ?? '');
    for (final n in e?.notes ?? const <GuitarNote>[]) {
      _frets[n.string]?.text = '${n.fret}';
      if (n.toFret != null) _targets[n.string]?.text = '${n.toFret}';
    }
  }

  @override
  void dispose() {
    _chord.dispose();
    _label.dispose();
    _lyric.dispose();
    for (final c in _frets.values) {
      c.dispose();
    }
    for (final c in _targets.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<int> get _tickOptions {
    final maxTick = math.max(0, widget.measureTicks - 240);
    final set = <int>{for (var t = 0; t <= maxTick; t += 240) t, _tick};
    if (set.where((t) => t >= 0 && t < widget.measureTicks).isEmpty) set.add(0);
    return set.toList()..sort();
  }

  List<int> get _durationOptions {
    final maxDur = math.max(30, widget.measureTicks - _tick);
    final set = <int>{
      for (var d = 240; d <= maxDur; d += 240) d,
      _duration.clamp(30, maxDur),
    };
    return set.toList()..sort();
  }

  void _fillChord() {
    final name = _chord.text.trim();
    final chord = ChordLibrary.byName(name, custom: widget.customChords);
    if (chord == null) {
      showAppToast(context, '和弦库里没有「$name」。可在设置里的和弦库添加自定义指法，或直接填写各弦品位。');
      return;
    }
    setState(() {
      for (var i = 0; i < chord.frets.length && i < 6; i++) {
        _frets[6 - i]?.text = chord.frets[i].toString();
      }
    });
  }

  void _submit() {
    final notes = <GuitarNote>[];
    for (var s = 1; s <= 6; s++) {
      final raw = _frets[s]!.text.trim();
      if (raw.isEmpty) continue;
      final fret = int.tryParse(raw);
      if (fret == null || fret < -1 || fret > 24) {
        showAppToast(context, '第 $s 弦品位请填 0–24；闷音/不弹可留空');
        return;
      }
      if (fret < 0) continue;
      final target = int.tryParse(_targets[s]!.text.trim());
      notes.add(
        GuitarNote(
          string: s,
          fret: fret,
          technique: _technique,
          toFret: target?.clamp(0, 24),
        ),
      );
    }
    final isSound =
        _kind == EventKind.note ||
        _kind == EventKind.strum ||
        _kind == EventKind.pick;
    if (isSound && notes.isEmpty) {
      showAppToast(context, '这一类事件至少需要一个发声弦（0–24 品）');
      return;
    }
    final duration = _duration
        .clamp(30, math.max(30, widget.measureTicks - _tick))
        .toInt();
    final event = TabEvent(
      kind: _kind,
      tick: _tick,
      duration: duration,
      notes: notes,
      chord: _chord.text.trim().isEmpty ? null : _chord.text.trim(),
      direction: _direction,
      label: _label.text.trim().isEmpty ? null : _label.text.trim(),
      lyric: _lyric.text.trim().isEmpty ? null : _lyric.text.trim(),
      technique: _technique,
    );
    Navigator.of(context).pop(_EventEditResult(event: event));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.event == null ? '添加谱面事件' : '编辑谱面事件',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (widget.event != null)
                  TextButton.icon(
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(const _EventEditResult(deleted: true)),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.rose,
                    ),
                    label: const Text(
                      '删除',
                      style: TextStyle(color: AppColors.rose),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _dropdown<EventKind>(
                    label: '事件类型',
                    value: _kind,
                    items: EventKind.values,
                    text: (v) => v.label,
                    onChanged: (v) => setState(() => _kind = v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dropdown<int>(
                    label: '起点',
                    value: _tick,
                    items: _tickOptions,
                    text: (v) =>
                        '${(v / kTicksPerQuarter + 1).toStringAsFixed(v % 960 == 0 ? 0 : 2)} 拍',
                    onChanged: (v) => setState(() {
                      _tick = v;
                      _duration = _duration.clamp(
                        30,
                        math.max(30, widget.measureTicks - _tick),
                      );
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _dropdown<int>(
                    label: '时值',
                    value: _duration.clamp(
                      30,
                      math.max(30, widget.measureTicks - _tick),
                    ),
                    items: _durationOptions,
                    text: (v) =>
                        '${(v / kTicksPerQuarter).toStringAsFixed(v % 960 == 0 ? 0 : 2)} 拍',
                    onChanged: (v) => setState(() => _duration = v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dropdown<Technique>(
                    label: '技法',
                    value: _technique,
                    items: Technique.values,
                    text: (v) => v.label,
                    onChanged: (v) => setState(() => _technique = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chord,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: const InputDecoration(
                      labelText: '和弦名（可空）',
                      hintText: '如 C、Am7',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: '从和弦库填入六弦品位',
                  onPressed: _fillChord,
                  icon: const Icon(
                    Icons.auto_fix_high_rounded,
                    size: 19,
                    color: AppColors.teal,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _dropdown<String>(
                    label: '扫弦方向',
                    value: _direction ?? 'none',
                    items: const ['none', 'down', 'up'],
                    text: (v) =>
                        v == 'none' ? '不指定' : (v == 'up' ? '↑ 向上扫' : '↓ 向下扫'),
                    onChanged: (v) =>
                        setState(() => _direction = v == 'none' ? null : v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              '六弦品位',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            const Text(
              '① 为最细的高音弦，⑥ 为最粗的低音弦；0 = 空弦，留空 = 该弦不参与。滑音/击弦/勾弦时可在「→」后填目标品。',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 8),
            ...List.generate(6, (i) {
              final s = i + 1;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: AppColors.surfaceHigh,
                      child: Text(
                        '$s',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.amberSoft,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _frets[s],
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'-?\d{0,2}'),
                          ),
                        ],
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          hintText: '空',
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 9,
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: AppColors.muted,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _targets[s],
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          hintText: '目标品',
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 9,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 35,
                      child: Text(
                        '品',
                        style: TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _label,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: '演奏备注（可空）',
                      hintText: '如 拍弦、打板、泛音',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _lyric,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(labelText: '歌词提示（可空）'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check_rounded),
                label: Text(widget.event == null ? '加入这个小节' : '更新事件'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _dropdown<T>({
  required String label,
  required T value,
  required List<T> items,
  required String Function(T) text,
  required ValueChanged<T> onChanged,
}) {
  final unique = <T>{...items};
  if (!unique.contains(value)) unique.add(value);
  return DropdownButtonFormField<T>(
    key: ValueKey<String>('$label:$value'),
    initialValue: value,
    isExpanded: true,
    dropdownColor: AppColors.surfaceHigh,
    style: const TextStyle(color: AppColors.text, fontSize: 12.5),
    decoration: InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
    ),
    items: unique
        .map(
          (v) => DropdownMenuItem<T>(
            value: v,
            child: Text(
              text(v),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        )
        .toList(),
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

/// View the original imported PDF or image beside the editable draft.
class SourcePreviewScreen extends StatefulWidget {
  const SourcePreviewScreen({super.key, required this.score});
  final Score score;

  @override
  State<SourcePreviewScreen> createState() => _SourcePreviewScreenState();
}

class _SourcePreviewScreenState extends State<SourcePreviewScreen> {
  int _page = 0;
  Future<String>? _future;
  int _pageCount = 0;
  bool _counting = true;

  bool get _isPdf =>
      (widget.score.sourcePath ?? '').toLowerCase().endsWith('.pdf');

  @override
  void initState() {
    super.initState();
    _page = widget.score.sourcePage ?? 0;
    _prepare();
  }

  Future<void> _prepare() async {
    final path = widget.score.sourcePath;
    if (path == null) return;
    if (!_isPdf) {
      setState(() {
        _pageCount = 1;
        _counting = false;
        _future = Future.value(path);
      });
      return;
    }
    try {
      final n = await OcrService.pdfPageCount(path);
      if (!mounted) return;
      setState(() {
        _pageCount = n;
        _page = _page.clamp(0, math.max(0, n - 1));
        _counting = false;
      });
      _loadPage();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _counting = false;
        _future = Future.error(e);
      });
    }
  }

  void _loadPage() {
    final path = widget.score.sourcePath;
    if (path == null || !_isPdf) return;
    setState(
      () => _future = OcrService.renderPdfPage(path, _page, width: 1700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final score = widget.score;
    return PageScaffold(
      title: '原谱对照',
      subtitle: '${score.title} · 只读预览',
      body: Column(
        children: [
          if (_isPdf && _pageCount > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _page > 0
                        ? () {
                            setState(() => _page--);
                            _loadPage();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: const Text('上一页'),
                  ),
                  Expanded(
                    child: Text(
                      '${_page + 1} / $_pageCount',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _page < _pageCount - 1
                        ? () {
                            setState(() => _page++);
                            _loadPage();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    iconAlignment: IconAlignment.end,
                    label: const Text('下一页'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _counting
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.amber),
                  )
                : FutureBuilder<String>(
                    future: _future,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(color: AppColors.amber),
                              SizedBox(height: 12),
                              Text(
                                '正在渲染原谱页面…',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      if (snap.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              '${snap.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.rose,
                                height: 1.5,
                              ),
                            ),
                          ),
                        );
                      }
                      final path = snap.data!;
                      return InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 4,
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(14),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                File(path),
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: Text(
                                    '原谱文件已不在本机，或无法读取。',
                                    style: TextStyle(color: AppColors.muted),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
