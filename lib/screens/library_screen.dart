import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'editor_screen.dart';
import 'scan_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.onOpenHome});
  final VoidCallback onOpenHome;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  String _filter = '全部';
  static const _filters = ['全部', '原创', '导入 / 手编', '待校对'];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Score s) {
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay =
          '${s.title} ${s.artist} ${s.source} ${s.keyName} ${s.allEvents.map((e) => e.chord ?? '').join(' ')}'
              .toLowerCase();
      if (!hay.contains(q)) return false;
    }
    if (_filter == '原创') return s.source.contains('原创');
    if (_filter == '导入 / 手编') return !s.source.contains('原创');
    if (_filter == '待校对') return !s.confirmed || s.unresolvedIssues > 0;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final pending = c.scores
        .where((s) => !s.confirmed || s.unresolvedIssues > 0)
        .length;
    final filtered = c.scores.where(_matches).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 38),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Eyebrow('YOUR SHELF  /  私人琴架'),
                      const SizedBox(height: 7),
                      Text('曲库', style: serifDisplay(context, size: 36)),
                      const SizedBox(height: 5),
                      Text(
                        '${c.scores.length} 份曲谱  ·  $pending 份待校对',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                SoftIconButton(
                  icon: Icons.add_rounded,
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
                  tooltip: '导入或新建曲谱',
                  color: AppColors.amber,
                  size: 46,
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: AppColors.text, fontSize: 14),
              decoration: InputDecoration(
                hintText: '搜曲名、作者、调性或和弦…',
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.muted,
                  size: 20,
                ),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.muted,
                          size: 18,
                        ),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filters.map((f) {
                  final active = _filter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AppPill(
                      label: f,
                      filled: active,
                      color: active ? AppColors.amber : AppColors.muted,
                      onTap: () => setState(() => _filter = f),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 18),
            if (filtered.isEmpty)
              _EmptyState(
                hasAny: c.scores.isNotEmpty,
                onImport: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
              )
            else
              ...filtered.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: _ScoreCard(
                    score: s,
                    active: s.id == c.activeScore?.id,
                    onTap: () async {
                      await c.selectScore(s.id);
                      widget.onOpenHome();
                    },
                    onEdit: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => EditorScreen(score: s)),
                    ),
                    onReview: () async {
                      await c.selectScore(s.id);
                      await c.markReviewed();
                      if (context.mounted) {
                        showAppToast(context, '已核对并标记：${s.title}');
                      }
                    },
                    onDelete: () => _delete(c, s),
                  ),
                ),
              ),
            if (c.scores.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 12,
                    color: AppColors.muted,
                  ),
                  SizedBox(width: 6),
                  Text(
                    '曲谱与练习记录只保存在这台设备',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _delete(AppController c, Score s) async {
    final ok = await showConfirmDialog(
      context,
      title: '移出「${s.title}」？',
      message: '这份曲谱会从本机曲库删除，练习记录会保留。此操作不能撤销。',
      confirmLabel: '移出曲库',
      destructive: true,
    );
    if (!ok) return;
    await c.deleteScore(s.id);
    if (mounted) showAppToast(context, '已移出曲库');
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.score,
    required this.active,
    required this.onTap,
    required this.onEdit,
    required this.onReview,
    required this.onDelete,
  });

  final Score score;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onReview;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final needsReview = !score.confirmed || score.unresolvedIssues > 0;
    return TabloomCard(
      padding: const EdgeInsets.fromLTRB(15, 14, 8, 14),
      radius: 21,
      color: active ? AppColors.amber.withValues(alpha: 0.075) : null,
      borderColor: active ? AppColors.amber.withValues(alpha: 0.42) : null,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 62,
            decoration: BoxDecoration(
              color: active ? AppColors.amber : AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? AppColors.amber : AppColors.line,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.music_note_rounded,
                  color: active ? AppColors.ink : AppColors.amber,
                  size: 24,
                ),
                const SizedBox(height: 2),
                Text(
                  '${score.bpm}',
                  style: TextStyle(
                    color: active ? AppColors.ink : AppColors.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        score.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (active)
                      const AppPill(
                        label: '正在练',
                        color: AppColors.amber,
                        filled: true,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${score.artist}  ·  ${score.source}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    _MetaChip(
                      icon: Icons.view_agenda_outlined,
                      label: '${score.measureCount} 小节',
                    ),
                    _MetaChip(
                      icon: Icons.timelapse_rounded,
                      label: '${score.beats}/${score.beatUnit}',
                    ),
                    _MetaChip(icon: Icons.tune_rounded, label: score.keyName),
                    if (needsReview)
                      _MetaChip(
                        icon: Icons.fact_check_outlined,
                        label: score.unresolvedIssues > 0
                            ? '${score.unresolvedIssues} 处待校对'
                            : '待人工校对',
                        amber: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            icon: const Icon(
              Icons.more_vert_rounded,
              color: AppColors.muted,
              size: 20,
            ),
            color: AppColors.surfaceHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.line),
            ),
            onSelected: (v) {
              if (v == 'edit') onEdit();
              if (v == 'review') onReview();
              if (v == 'delete') onDelete();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('校对 / 编辑曲谱')),
              if (needsReview)
                const PopupMenuItem(value: 'review', child: Text('标为已校对')),
              const PopupMenuItem(
                value: 'delete',
                child: Text('移出曲库', style: TextStyle(color: AppColors.rose)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    this.amber = false,
  });
  final IconData icon;
  final String label;
  final bool amber;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: amber ? AppColors.amber : AppColors.muted),
      const SizedBox(width: 3),
      Text(
        label,
        style: TextStyle(
          color: amber ? AppColors.amberSoft : AppColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasAny, required this.onImport});
  final bool hasAny;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 60),
    child: Column(
      children: [
        Icon(
          hasAny ? Icons.search_off_rounded : Icons.auto_stories_outlined,
          size: 46,
          color: AppColors.amber.withValues(alpha: 0.75),
        ),
        const SizedBox(height: 14),
        Text(
          hasAny ? '没有找到这份谱' : '第一份谱，等你落笔',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 7),
        Text(
          hasAny ? '换个关键词，或清除筛选看看。' : '粘贴文本六线谱、导入 PDF，或从空白网格写起。',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.6),
        ),
        if (!hasAny) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onImport,
            icon: const Icon(Icons.add_rounded),
            label: const Text('导入或新建'),
          ),
        ],
      ],
    ),
  );
}
