import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/models.dart';
import 'grid_omr.dart';
import 'tab_parser.dart';

class OmrExtraction {
  const OmrExtraction({
    required this.rawText,
    required this.message,
    this.draft,
    this.pageCount,
    this.renderedPage,
  });

  final String rawText;
  final String message;
  final Score? draft;
  final int? pageCount;
  final String? renderedPage;
}

class _OcrReading {
  const _OcrReading(this.text, this.tokens);
  final String text;
  final List<OcrToken> tokens;

  int get digitTokens => tokens
      .where((t) => RegExp(r'^\d{1,2}$').hasMatch(t.text.trim()))
      .length;
}

/// Local OCR, grid detection and PDF rasterisation for the "识谱" workspace.
/// Everything runs on-device; the original PDF/image never leaves the phone.
class OcrService {
  OcrService._();

  static const MethodChannel _docs = MethodChannel('com.tabloom.app/docs');

  static Future<int> pdfPageCount(String path) async {
    try {
      final n = await _docs.invokeMethod<int>('pageCount', {'path': path});
      return n ?? 0;
    } on PlatformException catch (e) {
      throw FormatException('无法打开 PDF：${e.message ?? e.code}');
    } on MissingPluginException {
      throw const FormatException('当前设备不支持 PDF 渲染');
    }
  }

  static Future<String> renderPdfPage(
    String path,
    int pageIndex, {
    int width = 1700,
  }) async {
    try {
      final out = await _docs.invokeMethod<String>('renderPdfPage', {
        'path': path,
        'pageIndex': pageIndex,
        'width': width,
      });
      if (out == null || out.isEmpty) throw const FormatException('PDF 页面渲染为空');
      return out;
    } on PlatformException catch (e) {
      throw FormatException(
        '无法渲染 PDF 第 ${pageIndex + 1} 页：${e.message ?? e.code}',
      );
    } on MissingPluginException {
      throw const FormatException('当前设备不支持 PDF 渲染');
    }
  }

  static _OcrReading _readingFrom(RecognizedText result) {
    final tokens = <OcrToken>[];
    for (final block in result.blocks) {
      for (final line in block.lines) {
        for (final element in line.elements) {
          if (element.symbols.isNotEmpty) {
            for (final symbol in element.symbols) {
              final box = symbol.boundingBox;
              if (symbol.text.trim().isEmpty) continue;
              tokens.add(
                OcrToken(
                  text: symbol.text,
                  left: box.left,
                  top: box.top,
                  right: box.right,
                  bottom: box.bottom,
                ),
              );
            }
          } else {
            final box = element.boundingBox;
            if (element.text.trim().isEmpty) continue;
            tokens.add(
              OcrToken(
                text: element.text,
                left: box.left,
                top: box.top,
                right: box.right,
                bottom: box.bottom,
              ),
            );
          }
        }
      }
    }
    return _OcrReading(result.text, tokens);
  }

  static Future<_OcrReading?> _recognizeScript(
    TextRecognitionScript script,
    String imagePath,
  ) async {
    final recognizer = TextRecognizer(script: script);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return _readingFrom(result);
    } catch (_) {
      return null;
    } finally {
      try {
        await recognizer.close();
      } catch (_) {}
    }
  }

  /// Uses both scripts because the Latin model reads fret digits better while
  /// the Chinese model is needed for headings and printed technique notes.
  static Future<_OcrReading> _recognizeImageDetailed(String imagePath) async {
    final chinese = await _recognizeScript(
      TextRecognitionScript.chinese,
      imagePath,
    );
    final latin = await _recognizeScript(
      TextRecognitionScript.latin,
      imagePath,
    );
    final readings = [chinese, latin].whereType<_OcrReading>().toList();
    if (readings.isEmpty) {
      throw const FormatException('无法初始化本机文字识别引擎');
    }
    readings.sort((a, b) {
      final byDigits = b.digitTokens.compareTo(a.digitTokens);
      if (byDigits != 0) return byDigits;
      return b.text.length.compareTo(a.text.length);
    });
    return readings.first;
  }

  static Future<String> recognizeImage(String imagePath) async {
    return (await _recognizeImageDetailed(imagePath)).text;
  }

  static String _rawOcrDraftMessage(String raw) {
    return '已在本机识别到 ${raw.length} 个字符，但文字排版没有保留六条清晰的弦线。'
        '可把识别文本稍作整理后粘贴为文本六线谱，也可以直接在“新建曲谱”的网格里填写。';
  }

  static int? _readBpm(String raw) {
    final match = RegExp(
      r'(?:bpm\s*[:=：]?\s*|♩\s*[=：]\s*)(\d{2,3})',
      caseSensitive: false,
    ).firstMatch(raw);
    final bpm = int.tryParse(match?.group(1) ?? '');
    return bpm?.clamp(30, 240);
  }

  static String _gridDraftMessage(GridOmrResult grid) {
    return '在页面上定位到 ${grid.systems} 组六线谱，放回 ${grid.placedDigits} 个品位数字'
        '${grid.unplacedDigits > 0 ? '（${grid.unplacedDigits} 个重叠数字未放入）' : ''}。'
        '这是自动草稿：节奏按等分估算，拍弦、击勾弦、滑音、泛音、和弦图与简谱需在“校对乐谱”中逐小节补全；'
        '确认前请以原谱为准。';
  }

  static OmrExtraction _fromGrid({
    required _OcrReading reading,
    required GridOmrResult grid,
    String? fallbackTitle,
    int? pageCount,
    String? renderedPage,
  }) {
    final bpm = _readBpm(reading.text);
    final header = bpm == null ? '' : 'BPM: $bpm\n';
    try {
      final parsed = AsciiTabParser.parse(
        '$header${grid.ascii}',
        fallbackTitle: fallbackTitle,
      );
      final draft = parsed.score.copyWith(
        issues: [
          ReviewIssue(
            id: 'grid-omr-review',
            message:
                '页面识谱草稿：已定位 ${grid.systems} 组六线谱与 ${grid.placedDigits} 个品位数字。'
                '节奏为等分估算，弧线、拍弦、打击符号、和弦图和简谱尚未完整识别，请逐项校对。',
          ),
          ...parsed.score.issues,
        ],
      );
      return OmrExtraction(
        rawText: reading.text,
        pageCount: pageCount,
        renderedPage: renderedPage,
        draft: draft,
        message: _gridDraftMessage(grid),
      );
    } catch (_) {
      return OmrExtraction(
        rawText: reading.text,
        pageCount: pageCount,
        renderedPage: renderedPage,
        message: _rawOcrDraftMessage(reading.text),
      );
    }
  }

  static Future<OmrExtraction> extract(
    String path, {
    int? pageIndex,
    String? fallbackTitle,
  }) async {
    final lower = path.toLowerCase();
    String imagePath = path;
    int? pageCount;
    if (lower.endsWith('.pdf')) {
      pageCount = await pdfPageCount(path);
      if (pageCount <= 0) throw const FormatException('PDF 里没有可渲染的页面');
      final idx = (pageIndex ?? 0).clamp(0, pageCount - 1);
      imagePath = await renderPdfPage(path, idx);
    }
    _OcrReading reading;
    try {
      reading = await _recognizeImageDetailed(imagePath);
    } catch (e) {
      throw FormatException('本地 OCR 不可用：$e');
    }
    final raw = reading.text;
    final renderedPage = lower.endsWith('.pdf') ? imagePath : null;
    if (raw.trim().isEmpty) {
      return OmrExtraction(
        rawText: '',
        pageCount: pageCount,
        renderedPage: renderedPage,
        message: '这一页没有识别到文字。曲谱可能是纯图像或线条较淡；可以放大/裁切后重试，或直接把文字六线谱粘贴到“文本导入”。',
      );
    }

    // First try the visual six-line grid. OCR gives us the characters and
    // their coordinates; the pixel analysis tells us which string each one
    // belongs to and where the barlines are.
    final grid = await GridOmr.analyzeFile(imagePath, reading.tokens);
    if (grid != null && grid.systems > 0) {
      if (grid.placedDigits >= 2) {
        return _fromGrid(
          reading: reading,
          grid: grid,
          fallbackTitle: fallbackTitle,
          pageCount: pageCount,
          renderedPage: renderedPage,
        );
      }
      return OmrExtraction(
        rawText: raw,
        pageCount: pageCount,
        renderedPage: renderedPage,
        message:
            '找到了 ${grid.systems} 组六条弦线，但只可靠放回 ${grid.placedDigits} 个品位数字。'
            '可以换一张更清晰、更正、少倾斜的页面重试；也可以复制下面的识别文字，'
            '或直接在“新建曲谱”的网格里填写。',
      );
    }

    // Fallback for a clean screenshot/text export of an ASCII tab.
    try {
      final parsed = AsciiTabParser.parse(raw, fallbackTitle: fallbackTitle);
      return OmrExtraction(
        rawText: raw,
        pageCount: pageCount,
        renderedPage: renderedPage,
        draft: parsed.score,
        message: '${parsed.message} OCR 只是辅助：吉他谱里的弧线、箭头、拍弦记号通常需要人工补全。',
      );
    } on FormatException {
      return OmrExtraction(
        rawText: raw,
        pageCount: pageCount,
        renderedPage: renderedPage,
        message: _rawOcrDraftMessage(raw),
      );
    }
  }
}
