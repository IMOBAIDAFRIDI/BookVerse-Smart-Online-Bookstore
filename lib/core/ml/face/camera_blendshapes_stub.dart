import 'dart:async';

import 'package:flutter/services.dart';

/// Android / iOS: blendshapes come from the native MediaPipe Face Landmarker
/// (android/app/.../FaceMoodPlugin.kt) over a platform channel. Frames never leave the phone.
class CameraBlendshapes {
  static const _method = MethodChannel('bookverse/face_mood');
  static const _events = EventChannel('bookverse/face_mood/scores');
  StreamSubscription? _sub;

  static Future<bool> supported() async {
    try {
      return await _method.invokeMethod<bool>('supported') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> start(void Function(Map<String, double>? scores) onScores, void Function(String error) onError) async {
    try {
      _sub = _events.receiveBroadcastStream().listen(
        (e) => onScores(e == null ? null : {for (final x in (e as Map).entries) x.key as String: (x.value as num).toDouble()}),
        onError: (Object e) => onError(e.toString()),
      );
      return await _method.invokeMethod<bool>('start') ?? false;
    } catch (e) {
      onError(e.toString());
      await stop();
      return false;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _method.invokeMethod('stop');
    } catch (_) {}
  }
}
