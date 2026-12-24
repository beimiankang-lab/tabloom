import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/ocr_service.dart';
import '../core/tab_parser.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'editor_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  int _mode = 0; // 0 文档识谱 / 1 文本导入 / 2 空白新建
  String? _pickedPath;
  String? _pickedName;
  int? _pageCount;
  int _pageIndex = 0;
  bool _busy = false;
  String? _rawText;
  String? _message;
  String? _renderedPage;
  Score? _draft;
  String? _error;

  final TextEditingController _text = TextEditingController();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _artist = TextEditingController();
  final TextEditingController _bpm = TextEditingController(text: '84');
  final TextEditingController _beats = TextEditingController(text: '4');
  final TextEditingController _beatUnit = TextEditingController(text: '4');
  final TextEditingController _key = TextEditingController(text: 'C');
  final TextEditingController _measures = TextEditingController(text: '4');

  @override
  void dispose() {
    _text.dispose();
    _title.dispose();
    _artist.dispose();
    _bpm.dispose();
    _beats.dispose();
    _beatUnit.dispose();
    _key.dispose();
    _measures.dispose();
    super.dispose();
  }

  void _setMode(int mode) {
    if (_busy) return;
    setState(() => _mode = mode);
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final path = file.path;
      if (!mounted) return;
      if (path == null) {
        showAppToast(context, '无法读取这个文件的路径，请换一个文件');
        return;
      }
      setState(() {
        _pickedPath = path;
        _pickedName = file.name;
        _pageCount = null;
        _pageIndex = 0;
        _draft = null;
        _rawText = null;
        _message = null;
        _renderedPage = null;
        _error = null;
      });
      if (file.extension?.toLowerCase() == 'pdf') {
        try {
          final n = await OcrService.pdfPageCount(path);
          if (!mounted) return;
          setState(() => _pageCount = n);
        } catch (e) {
          if (!mounted) return;
          setState(() => _error = '$e');
          return;
        }
      } else {
        if (!mounted) return;
        setState(() => _pageCount = 1);
      }
      await _runOcr();
    } catch (e) {
      if (mounted) showAppToast(context, '选择文件时出了点问题：$e');
    }
  }

  Future<void> _runOcr() async {
    final path = _pickedPath;
    if (path == null || _busy) return;
    setState(() {
      _busy = true;
      _draft = null;
      _rawText = null;
      _message = null;
      _renderedPage = null;
      _error = null;
    });
    try {
      final extraction = await OcrService.extract(
        path,
        pageIndex: _pageIndex,
        fallbackTitle: (_pickedName ?? '导入曲谱').replaceAll(
          RegExp(r'\.(pdf|png|jpe?g|webp)$', caseSensitive: false),
          '',
        ),
      );
      String? persistentPath;
      if (extraction.draft != null) {
        persistentPath = await _copyIntoLibrary(path);
      }
      if (!mounted) return;
      setState(() {
        _rawText = extraction.rawText;
        _message = extraction.message;
        _renderedPage = extraction.renderedPage;
        if (extraction.draft != null) {
          _draft = extraction.draft!.copyWith(
            source: '本地识谱草稿',
            sourcePath: persistentPath ?? path,
            sourcePage: _pageIndex,
          );
        }
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  Future<String?> _copyIntoLibrary(String sourcePath) async {
    try {
      final c = AppScope.of(context);
      final dir = c.repo.sourcesDir;
      await dir.create(recursive: true);
      final rawName = sourcePath.split(RegExp(r'[\\/]')).last;
      final safe = rawName.replaceAll(RegExp(r'[^\w.\-\u4e00-\u9fff]'), '_');
      final dest = File(
        '${dir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}_$safe',
      );
      await File(sourcePath).copy(dest.path);
      return dest.path;
    } catch (_) {
      // Keep the picker's accessible copy if the original cannot be persisted.
      return null;
    }
  }

  void _parseText() {
    final raw = _text.text.trim();
    if (raw.isEmpty) {
      showAppToast(context, '先把六线谱文本粘贴进来');
      return;
    }
    try {
      final parsed = AsciiTabParser.parse(
        raw,
        fallbackTitle: _title.text.trim().isEmpty ? '文本导入' : _title.text.trim(),
      );
      final draft = parsed.score.copyWith(source: '文本六线谱导入');
      _openDraft(draft, parsed.message);
    } catch (e) {
      showAppToast(context, '$e');
    }
  }

  void _openDraft(Score draft, String message) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => EditorScreen(score: draft)))
        .then((_) {
          if (mounted) setState(() {});
        });
    showAppToast(context, message);
  }

  void _createBlank() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showAppToast(context, '先给这首练习起个名字');
      return;
    }
    final bpm = int.tryParse(_bpm.text.trim());
    final beats = int.tryParse(_beats.text.trim());
    final unit = int.tryParse(_beatUnit.text.trim());
    final count = int.tryParse(_measures.text.trim());
    if (bpm == null || bpm < 30 || bpm > 240) {
      showAppToast(context, 'BPM 请输入 30–240 的整数');
      return;
    }
    if (beats == null ||
        beats < 1 ||
        beats > 16 ||
        unit == null ||
        !const [1, 2, 4, 8, 16].contains(unit)) {
      showAppToast(context, '拍号请填 1–16 拍，分母为 1 / 2 / 4 / 8 / 16');
      return;
    }
    if (count == null || count < 1 || count > 64) {
      showAppToast(context, '小节数请填 1–64');
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final draft = Score(
      id: 'manual-$now',
      title: title,
      artist: _artist.text.trim().isEmpty ? '我的练习' : _artist.text.trim(),
      source: '手编原稿',
      bpm: bpm,
      beats: beats,
      beatUnit: unit,
      keyName: _key.text.trim().isEmpty ? 'C' : _key.text.trim(),
      tuning: kStandardTuning,
      measures: List<Measure>.generate(count, (_) => const Measure()),
      lightPath: LightPath.sweep,
      confirmed: false,
      issues: const [
        ReviewIssue(
          id: 'manual-review',
          message: '手编曲谱在填写音符后，请从头到尾核对弦号、节奏与技法标记。',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    _openDraft(draft, '已建立 $count 个空白小节，接下来填谱');
  }

  void _fillSample() {
    _text.text = '''Title: 午后练习
BPM: 78
Key: C
e|--0---1---0---1--|--3---1---0-------|
B|--1---1---1---1--|--0---1---1---1---|
G|--0---2---2---2--|--0---2---2---0---|
D|--2---3---3---3--|--0---3---2---0---|
A|--3---3---3---3--|--2---3---2---2---|
E|-----------------|--3-------0-------|''';
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: '导入与新建',
      subtitle: '让纸上的六条线，变成会发光的谱',
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: Row(
              children: [
                _ModeTab(
                  icon: Icons.document_scanner_outlined,
                  label: '文档识谱',
                  active: _mode == 0,
                  onTap: () => _setMode(0),
                ),
                const SizedBox(width: 8),
                _ModeTab(
                  icon: Icons.text_snippet_outlined,
                  label: '文本六线谱',
                  active: _mode == 1,
                  onTap: () => _setMode(1),
                ),
                const SizedBox(width: 8),
                _ModeTab(
                  icon: Icons.edit_note_rounded,
                  label: '从空白写',
                  active: _mode == 2,
                  onTap: () => _setMode(2),
                ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _mode,
              children: [
                _buildDocumentMode(),
                _buildTextMode(),
                _buildBlankMode(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentMode() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      children: [
        TabloomCard(
          padding: const EdgeInsets.fromLTRB(17, 18, 17, 17),
          color: AppColors.teal.withValues(alpha: 0.09),
          borderColor: AppColors.teal.withValues(alpha: 0.27),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.document_scanner_rounded,
                      color: AppColors.teal,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Text(
                      '把 PDF 或图片里的六线谱，先读成一份可编辑的草稿',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                '隐私：文件只在本机处理，OCR 不上传云端。\n'
                '如实说明：照片版、扫描版的弧线、箭头、拍弦与节奏排版仍需要人工校对；纯排版图片可能只能读出文字，无法自动还原六条弦线。',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_pickedPath == null)
          _PickFileCard(onTap: _pickFile)
        else
          TabloomCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.picture_as_pdf_outlined,
                        color: AppColors.amber,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pickedName ?? '已选文件',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _pageCount == null
                                ? '正在读取页面…'
                                : (_pageCount! > 1
                                      ? '共 $_pageCount 页 · 当前第 ${_pageIndex + 1} 页'
                                      : '单页文件'),
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _pickFile,
                      child: const Text('重选'),
                    ),
                  ],
                ),
                if ((_pageCount ?? 0) > 1) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy || _pageIndex <= 0
                            ? null
                            : () {
                                setState(() => _pageIndex--);
                                _runOcr();
                              },
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        label: const Text('上一页'),
                      ),
                      Expanded(
                        child: Text(
                          '${_pageIndex + 1} / $_pageCount',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy || _pageIndex >= _pageCount! - 1
                            ? null
                            : () {
                                setState(() => _pageIndex++);
                                _runOcr();
                              },
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
                        iconAlignment: IconAlignment.end,
                        label: const Text('下一页'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _runOcr,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.ink,
                            ),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(_busy ? '正在本机识谱…' : '重新识别这一页'),
                  ),
                ),
              ],
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          TabloomCard(
            color: AppColors.rose.withValues(alpha: 0.08),
            borderColor: AppColors.rose.withValues(alpha: 0.3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.rose,
                  size: 19,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 12.5,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_busy) ...[
          const SizedBox(height: 14),
          const LinearProgressIndicator(
            color: AppColors.amber,
            backgroundColor: AppColors.line,
            minHeight: 2,
          ),
          const SizedBox(height: 8),
          const Text(
            '正在把页面渲染出来并交给本机文字识别，复杂的谱面可能需要几秒…',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 11.5),
          ),
        ],
        if (_draft != null) ...[
          const SizedBox(height: 14),
          TabloomCard(
            padding: const EdgeInsets.all(14),
            borderColor: AppColors.amber.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.task_alt_rounded,
                      color: AppColors.amber,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '已生成可校对草稿：${_draft!.title}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  '${_draft!.measureCount} 小节 · ${_draft!.allEvents.length} 个事件。识别结果未确认，请逐小节核对后再用于跟弹。',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.55,
                  ),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _message!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _openDraft(_draft!, '草稿已准备好，校对后记得保存'),
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('打开校对草稿'),
                  ),
                ),
              ],
            ),
          ),
          if (_rawText != null && _rawText!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: const Text(
                '查看 OCR 原始文字',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: SelectableText(
                    _rawText!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      height: 1.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    _text.text = _rawText!;
                    _setMode(1);
                  },
                  icon: const Icon(Icons.edit_road_rounded, size: 17),
                  label: const Text('把识别文本带到文本导入里整理'),
                ),
              ],
            ),
          ],
        ] else if (!_busy && _message != null && _rawText != null) ...[
          const SizedBox(height: 14),
          TabloomCard(
            padding: const EdgeInsets.all(14),
            borderColor: AppColors.amber.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.amber,
                      size: 19,
                    ),
                    SizedBox(width: 8),
                    Text(
                      '这次没有还原出六线谱草稿',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  _message!,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 10),
                if (_rawText!.trim().isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _text.text = _rawText!;
                            _setMode(1);
                          },
                          icon: const Icon(
                            Icons.text_snippet_outlined,
                            size: 17,
                          ),
                          label: const Text('把文字带到文本导入'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _setMode(2);
                            _title.text = (_pickedName ?? '导入曲谱').replaceAll(
                              RegExp(
                                r'\.(pdf|png|jpe?g|webp)$',
                                caseSensitive: false,
                              ),
                              '',
                            );
                          },
                          icon: const Icon(Icons.edit_note_rounded, size: 19),
                          label: const Text('改为手编导入'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_renderedPage != null) ...[
          const SizedBox(height: 14),
          const SectionTitle(
            '本页缩略图',
            subtitle: '仅用于确认选对了页面；完整原谱会在校对的“看原谱”里出现。',
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 190,
              color: AppColors.surface,
              child: Image.file(
                File(_renderedPage!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTextMode() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      children: [
        TabloomCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '粘贴文字六线谱',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _fillSample,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                    label: const Text('填入示例'),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              const Text(
                '需要连续六行弦线（e B G D A E），品位用数字表示，用 | 分隔小节。支持在数字后写 H / P / S / / / ~ 等提示。文本导入不依赖识别，最适合想精确控制的谱子。',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                maxLines: 14,
                minLines: 9,
                style: const TextStyle(
                  color: AppColors.amberSoft,
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.45,
                ),
                decoration: const InputDecoration(
                  hintText:
                      'Title: 我的练习\nBPM: 84\nKey: C\ne|--0---1---0---1--|\nB|--1---1---1---1--|\nG|--0---2---2---2--|\nD|--2---3---3---3--|\nA|--3---3---3---3--|\nE|-----------------|',
                  hintStyle: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                '可选：把标题填在下面，否则会读取文本里的 Title:。',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _title,
                style: const TextStyle(fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: '曲名（可空）',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _parseText,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 19),
                  label: const Text('解析成可校对草稿'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.lightbulb_outline_rounded,
              size: 16,
              color: AppColors.amber,
            ),
            SizedBox(width: 7),
            Expanded(
              child: Text(
                '提示：自动解析只把数字与常见 H/P/S 记号放到最接近的十六分位置，不保证原谱的真实节奏。之后可以进入“校对曲谱”精确修改每个音符的起点、时值、和弦名与技法。',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.5,
                  height: 1.55,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBlankMode() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      children: [
        TabloomCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '从空白谱纸开始',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 5),
              const Text(
                '先定下曲名、速度与拍号。创建后会进入校对编辑器，在每个小节里添加音符、和弦、扫弦或拍弦事件，再保存到本机曲库。',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                style: const TextStyle(fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: '曲名 *',
                  hintText: '如：雨后练习',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _artist,
                style: const TextStyle(fontSize: 13.5),
                decoration: const InputDecoration(labelText: '作者 / 演奏者（可空）'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bpm,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        labelText: 'BPM',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _key,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        labelText: '调性',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _measures,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        labelText: '小节数',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _beats,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        labelText: '每小节拍数',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _beatUnit,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        labelText: '拍的时值（分母）',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _createBlank,
                  icon: const Icon(Icons.edit_note_rounded, size: 20),
                  label: const Text('建立空白曲谱并开始编写'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 16, color: AppColors.teal),
            SizedBox(width: 7),
            Expanded(
              child: Text(
                '编辑与保存都只发生在这台设备上。空白曲谱在真正填写并校对前，会一直带有“待校对”提示。',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.5,
                  height: 1.55,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.amber : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? AppColors.amber : AppColors.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: active ? AppColors.ink : AppColors.muted,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? AppColors.ink : AppColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PickFileCard extends StatelessWidget {
  const _PickFileCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.amber.withValues(alpha: 0.45),
          width: 1.3,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.add_photo_alternate_outlined,
              color: AppColors.amber,
              size: 31,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '选择 PDF 或图片',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            '支持 .pdf / .png / .jpg / .jpeg / .webp\n也可以先导入一页，在校对时再翻页修正',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.folder_open_rounded, size: 19),
            label: const Text('从本机选择文件'),
          ),
        ],
      ),
    ),
  );
}
