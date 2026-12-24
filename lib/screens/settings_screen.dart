import 'package:flutter/material.dart';

import '../core/repository.dart';
import '../widgets/common.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int? _lightDraft;
  int? _guideDraft;
  int? _toleranceDraft;

  Future<void> _apply(AppSettings Function(AppSettings) change) async {
    final c = AppScope.of(context);
    try {
      await c.updateSettings(change(c.settings));
    } catch (_) {
      if (mounted) showAppToast(context, '设置保存失败，请再试一次');
    }
  }

  Future<void> _resetDefaults() async {
    final c = AppScope.of(context);
    final s = c.settings;
    final value = s.copyWith(
      showGuidance: true,
      haptics: true,
      autoRecord: true,
      guideOffsetMs: 0,
      toleranceMs: 180,
      lightOffsetMs: 0,
    );
    setState(() {
      _lightDraft = null;
      _guideDraft = null;
      _toleranceDraft = null;
    });
    await _apply((_) => value);
    if (mounted) showAppToast(context, '已恢复学习偏好的默认值，音色和音量保持不变');
  }

  Future<void> _clearHistory() async {
    final c = AppScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('清空练习记录？'),
        content: const Text('会删除所有历史练习成绩，曲库和曲谱不会受影响。此操作不能撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('先留着'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await c.clearSessions();
      if (mounted) showAppToast(context, '练习记录已清空');
    } catch (_) {
      if (mounted) showAppToast(context, '清空失败，请稍后再试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final light = _lightDraft ?? s.lightOffsetMs;
    final guide = _guideDraft ?? s.guideOffsetMs;
    final tolerance = _toleranceDraft ?? s.toleranceMs;
    return PageScaffold(
      title: '设置',
      subtitle: '把光、声音和判断都调到顺手的节奏',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 36),
        children: [
          const SectionTitle('学习与跟弹', subtitle: '随时可以改，下一次播放或跟弹立即生效。'),
          const SizedBox(height: 11),
          TabloomCard(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
            child: Column(
              children: [
                _SwitchRow(
                  icon: Icons.visibility_outlined,
                  title: '显示目标音与和弦提示',
                  subtitle: '跟弹时显示接下来该弹的音；关掉可练背谱。',
                  value: s.showGuidance,
                  onChanged: (v) => _apply((s) => s.copyWith(showGuidance: v)),
                ),
                const Divider(height: 1, color: AppColors.line),
                _SwitchRow(
                  icon: Icons.vibration_rounded,
                  title: '触感反馈',
                  subtitle: '命中时轻点一下，漏拍或偏差时稍重提醒。',
                  value: s.haptics,
                  onChanged: (v) => _apply((s) => s.copyWith(haptics: v)),
                ),
                const Divider(height: 1, color: AppColors.line),
                _SwitchRow(
                  icon: Icons.bookmark_added_outlined,
                  title: '跟弹结束后自动记录',
                  subtitle: '把成绩写进“记录”；关掉则在当次结果页手动保存。',
                  value: s.autoRecord,
                  onChanged: (v) => _apply((s) => s.copyWith(autoRecord: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('校准与节奏容差', subtitle: '三个参数各自独立，先调光线，再调声音与判定。'),
          const SizedBox(height: 11),
          TabloomCard(
            padding: const EdgeInsets.fromLTRB(15, 15, 15, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SliderHeader(
                  icon: Icons.wb_sunny_outlined,
                  title: '光线相位偏移',
                  value: '${light >= 0 ? '+' : ''}$light ms',
                  hint: '负数让光提前出现，正数让光延后出现；只移动光，不改变音频和播放速度。',
                ),
                Slider(
                  value: light.toDouble().clamp(-250.0, 250.0),
                  min: -250,
                  max: 250,
                  divisions: 50,
                  onChanged: (v) => setState(() => _lightDraft = v.round()),
                  onChangeEnd: (v) {
                    final value = v.round();
                    setState(() => _lightDraft = null);
                    _apply((s) => s.copyWith(lightOffsetMs: value));
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('提前 250 ms', style: _axisStyle),
                    Text('0', style: _axisStyle),
                    Text('延后 250 ms', style: _axisStyle),
                  ],
                ),
                const SizedBox(height: 15),
                _SliderHeader(
                  icon: Icons.timer_outlined,
                  title: '跟弹判定偏移',
                  value: '${guide >= 0 ? '+' : ''}$guide ms',
                  hint: '总被判“慢半拍”就调大正数，总被判“抢拍”就往负数调；只影响跟弹评分的时间窗。',
                ),
                Slider(
                  value: guide.toDouble().clamp(-300.0, 300.0),
                  min: -300,
                  max: 300,
                  divisions: 30,
                  onChanged: (v) => setState(() => _guideDraft = v.round()),
                  onChangeEnd: (v) {
                    final value = v.round();
                    setState(() => _guideDraft = null);
                    _apply((s) => s.copyWith(guideOffsetMs: value));
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('提前 300 ms', style: _axisStyle),
                    Text('0', style: _axisStyle),
                    Text('延后 300 ms', style: _axisStyle),
                  ],
                ),
                const SizedBox(height: 15),
                _SliderHeader(
                  icon: Icons.straighten_rounded,
                  title: '时间容差',
                  value: '$tolerance ms',
                  hint: '每个音允许提前或延后的范围。越小越严格，建议先把节奏弹稳，再用 180 ms 左右。',
                ),
                Slider(
                  value: tolerance.toDouble().clamp(80.0, 500.0),
                  min: 80,
                  max: 500,
                  divisions: 21,
                  onChanged: (v) => setState(() => _toleranceDraft = v.round()),
                  onChangeEnd: (v) {
                    final value = v.round();
                    setState(() => _toleranceDraft = null);
                    _apply((s) => s.copyWith(toleranceMs: value));
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('严格 80 ms', style: _axisStyle),
                    Text('默认 180 ms', style: _axisStyle),
                    Text('宽松 500 ms', style: _axisStyle),
                  ],
                ),
                const SizedBox(height: 13),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _resetDefaults,
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('恢复默认学习偏好'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TabloomCard(
            padding: const EdgeInsets.all(14),
            color: AppColors.teal.withValues(alpha: 0.08),
            borderColor: AppColors.teal.withValues(alpha: 0.24),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.tips_and_updates_outlined,
                  color: AppColors.teal,
                  size: 19,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '校准小办法：戴耳机播放曲谱，先保持默认偏移，连续跟弹 2–3 次。如果提示总是整齐地偏慢，把“判定偏移”一点一点加；如果提示总偏快，就往负数调。每次只改一个参数，别一次拉太多。',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('本机数据', subtitle: '所有曲谱、原谱和练习成绩都保存在这台设备上。'),
          const SizedBox(height: 11),
          TabloomCard(
            padding: const EdgeInsets.all(15),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _DataStat(
                        label: '曲谱',
                        value: '${c.scores.length}',
                        icon: Icons.library_music_outlined,
                        color: AppColors.amber,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DataStat(
                        label: '练习记录',
                        value: '${c.sessions.length}',
                        icon: Icons.history_rounded,
                        color: AppColors.teal,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DataStat(
                        label: '自动保存',
                        value: c.repo.initialized ? '已开启' : '未就绪',
                        icon: Icons.lock_outline_rounded,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '数据目录：${c.repo.initialized ? c.repo.root.path : '正在初始化…'}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 10.5,
                      height: 1.5,
                    ),
                  ),
                ),
                if (c.repo.recoveredFromCorruption) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.amber.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      '检测到曾备份过损坏的数据文件，已从可读部分恢复。坏文件仍保留在数据目录中，未被覆盖。',
                      style: TextStyle(
                        color: AppColors.amberSoft,
                        fontSize: 11.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 11),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: c.sessions.isEmpty ? null : _clearHistory,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: Text(c.sessions.isEmpty ? '还没有练习记录' : '清空练习记录'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('关于 Tabloom'),
          const SizedBox(height: 11),
          const TabloomCard(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.waves_rounded, color: AppColors.amber, size: 22),
                    SizedBox(width: 9),
                    Text(
                      'Tabloom 1.0.0',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 9),
                Text(
                  '让光，替你数拍。一个离线优先的吉他谱阅读、跟弹与练习工具。',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                    height: 1.55,
                  ),
                ),
                SizedBox(height: 11),
                Text(
                  '边界说明',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                SizedBox(height: 5),
                Text(
                  '• 不是官方考级或出版级制谱软件：自动识谱与听音评分都是辅助，不能替代老师。\n'
                  '• 本地 OCR 只读取屏幕上的文字，不把图片上传任何服务器；受拍摄质量、字体与版式影响，纯图片谱与手写谱的还原率有限。\n'
                  '• 内置音色由本机合成器生成，不与商业采样音源比音质；参考音用于提供音高与节奏线索。\n'
                  '• 不提供曲谱下载、账号、云同步和广告。请只导入你有权使用的内容。',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11.8,
                    height: 1.65,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Tabloom · 本地优先 · 无账号 · 无跟踪',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10.5,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

const TextStyle _axisStyle = TextStyle(color: AppColors.muted, fontSize: 10.5);

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: AppColors.teal, size: 19),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.3,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          value: value,
          activeTrackColor: AppColors.amber,
          activeThumbColor: AppColors.ink,
          onChanged: onChanged,
        ),
      ],
    ),
  );
}

class _SliderHeader extends StatelessWidget {
  const _SliderHeader({
    required this.icon,
    required this.title,
    required this.value,
    required this.hint,
  });
  final IconData icon;
  final String title;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(icon, color: AppColors.amber, size: 17),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.amberSoft,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 5),
      Text(
        hint,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 11.3,
          height: 1.45,
        ),
      ),
    ],
  );
}

class _DataStat extends StatelessWidget {
  const _DataStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: color == AppColors.muted ? AppColors.text : color,
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
        ),
      ],
    ),
  );
}
