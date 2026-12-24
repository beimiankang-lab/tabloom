import 'dart:async';

import 'package:flutter/services.dart';

import 'compiler.dart';

class AudioPosition {
  const AudioPosition({
    this.tick = 0,
    this.playing = false,
    this.completed = false,
  });
  final double tick;
  final bool playing;
  final bool completed;
}

/// Thin bridge to the on-device Kotlin synth. Nothing here sends score or
/// microphone data to a server; audio is generated and played locally.
class AudioService {
  AudioService._();

  static final AudioService instance = AudioService._();

  static const _methods = MethodChannel('com.tabloom.app/audio');
  static const _events = EventChannel('com.tabloom.app/audio_events');

  final StreamController<AudioPosition> _positions =
      StreamController<AudioPosition>.broadcast();
  StreamSubscription<dynamic>? _subscription;
  bool _listening = false;
  bool _available = true;

  Stream<AudioPosition> get positions => _positions.stream;
  bool get available => _available;

  Future<void> attach() async {
    if (_listening) return;
    _listening = true;
    try {
      _subscription = _events.receiveBroadcastStream().listen((event) {
        if (event is! Map) return;
        final m = Map<String, dynamic>.from(event);
        _positions.add(
          AudioPosition(
            tick: (m['tick'] as num?)?.toDouble() ?? 0,
            playing: m['playing'] == true,
            completed: m['completed'] == true,
          ),
        );
      }, onError: (_) {});
      await _methods.invokeMethod('ping');
    } on MissingPluginException {
      _available = false;
    } on PlatformException {
      _available = false;
    }
  }

  Future<void> configure({
    required CompiledTimeline timeline,
    required String timbre,
    required bool metronome,
    required double bpm,
    required double volume,
  }) async {
    if (!_available) return;
    final payload = <String, dynamic>{
      'bpm': bpm,
      'totalTicks': timeline.totalTicks,
      'ticksPerMeasure': timeline.ticksPerMeasure,
      'ticksPerBeat': timeline.ticksPerBeat,
      'beats': timeline.score.beats,
      'beatUnit': timeline.score.beatUnit,
      'timbre': timbre,
      'metronome': metronome,
      'volume': volume.clamp(0.0, 1.0),
      'events': timeline.events
          .map(
            (e) => {
              'tick': e.tick,
              'duration': e.duration,
              'kind': e.kind.name,
              'midis': e.midiNotes,
              'direction': e.direction,
            },
          )
          .toList(growable: false),
    };
    try {
      await _methods.invokeMethod('configure', payload);
    } on PlatformException {
      // The UI can still function as a visual metronome/player.
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> play({required double fromTick}) async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('play', {'tick': fromTick});
    } on PlatformException {
      // Ignore audio startup failures; the caller keeps the transport alive.
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> pause() async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('pause');
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> stop() async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('stop');
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> startMetronome({
    required double bpm,
    required int beats,
    required int beatUnit,
    required int subdivision,
    required bool accent,
    required double volume,
  }) async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('startMetronome', {
        'bpm': bpm,
        'beats': beats,
        'beatUnit': beatUnit,
        'subdivision': subdivision,
        'accent': accent,
        'volume': volume.clamp(0.0, 1.0),
      });
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> stopMetronome() async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('stopMetronome');
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> setMetronome(bool enabled) async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('setMetronome', {'enabled': enabled});
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> setVolume(double volume) async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('setVolume', {
        'volume': volume.clamp(0.0, 1.0),
      });
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> previewNotes(List<int> midis, {required String timbre}) async {
    if (!_available || midis.isEmpty) return;
    try {
      await _methods.invokeMethod('preview', {
        'midis': midis,
        'timbre': timbre,
      });
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> click({bool accent = false}) async {
    if (!_available) return;
    try {
      await _methods.invokeMethod('click', {'accent': accent});
    } on PlatformException {
      // no-op
    } on MissingPluginException {
      _available = false;
    }
  }

  Future<void> detach() async {
    await _subscription?.cancel();
    _subscription = null;
    _listening = false;
  }
}
