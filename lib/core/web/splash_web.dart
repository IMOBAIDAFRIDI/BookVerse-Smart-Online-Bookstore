import 'dart:js_interop';
import 'dart:js_interop_unsafe';

void releaseSplash() {
  try {
    final f = globalContext['bvReleaseSplash'];
    if (f != null && f.isA<JSFunction>()) (f as JSFunction).callAsFunction();
  } catch (_) {}
}

bool reloadOnce(String key) {
  try {
    final ss = globalContext['sessionStorage'] as JSObject;
    final k = 'bv_reload_$key'.toJS;
    if (ss.callMethod<JSAny?>('getItem'.toJS, k) != null) return false;
    ss.callMethod<JSAny?>('setItem'.toJS, k, '1'.toJS);
    (globalContext['location'] as JSObject).callMethod<JSAny?>('reload'.toJS);
    return true;
  } catch (_) {
    return false;
  }
}

void rememberAdmin(bool admin) {
  try {
    (globalContext['localStorage'] as JSObject).callMethod<JSAny?>('setItem'.toJS, 'bv_admin'.toJS, (admin ? '1' : '0').toJS);
  } catch (_) {}
}
