import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

class MicService {
  MicService();

  static const int sampleRate = 16000;
  static const int frameSamples = 1024;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _sub;
  bool _active = false;
  String? lastError;

  bool get active => _active;

  Future<bool> ensurePermission() async {
    try {
      _recorder ??= AudioRecorder();
      final ok = await _recorder!.hasPermission();
      if (!ok) lastError = '没有麦克风权限。请允许使用麦克风后再试。';
      return ok;
    } catch (e) {
      lastError = '无法访问麦克风：$e';
      return false;
    }
  }

  Future<bool> start({
    required void Function(Uint8List chunk) onData,
    void Function(String error)? onError,
  }) async {
    if (_active) return true;
    if (!await ensurePermission()) {
      onError?.call(lastError ?? '没有麦克风权限');
      return false;
    }
    try {
      final rec = _recorder!;
      final stream = await rec.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: sampleRate,
          numChannels: 1,
          autoGain: false,
          echoCancel: false,
          noiseSuppress: false,
          streamBufferSize: 3200,
        ),
      );
      _active = true;
      _sub = stream.listen(
        onData,
        onError: (Object e) {
          lastError = '麦克风中断：$e';
          _active = false;
          onError?.call(lastError!);
        },
        onDone: () {
          _active = false;
        },
        cancelOnError: false,
      );
      return true;
    } catch (e) {
      lastError = '无法开始收音：$e';
      _active = false;
      onError?.call(lastError!);
      return false;
    }
  }

  Future<void> stop() async {
    _active = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await _recorder?.stop();
    } catch (_) {
      // Already stopped or permission revoked.
    }
  }

  Future<void> dispose() async {
    await stop();
    await _recorder?.dispose();
    _recorder = null;
  }
}
