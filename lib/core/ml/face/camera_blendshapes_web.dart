import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Web: blendshapes come from web/face_mood.js (self-hosted MediaPipe, runs in this tab).
class CameraBlendshapes {
  static JSObject? get _api => web.window.getProperty<JSObject?>('bvFace'.toJS);

  static Future<bool> supported() async => _api?.callMethod<JSBoolean>('supported'.toJS).toDart ?? false;

  Future<bool> start(void Function(Map<String, double>? scores) onScores, void Function(String error) onError) async {
    final api = _api;
    if (api == null) {
      onError('NotSupported');
      return false;
    }
    final p = api.callMethod<JSPromise<JSBoolean>>(
      'start'.toJS,
      ((JSString s) {
        final d = jsonDecode(s.toDart);
        onScores(d == null ? null : {for (final e in (d as Map).entries) e.key as String: (e.value as num).toDouble()});
      }).toJS,
      ((JSString e) => onError(e.toDart)).toJS,
      700.toJS,
    );
    return (await p.toDart).toDart;
  }

  Future<void> stop() async {
    final p = _api?.callMethod<JSPromise<JSAny?>>('stop'.toJS);
    if (p != null) await p.toDart;
  }
}
