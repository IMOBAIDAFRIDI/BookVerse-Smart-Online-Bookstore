import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Web: the three.js library runs in a same-origin iframe; messages come back via postMessage.
class UniverseView extends StatefulWidget {
  const UniverseView({super.key, required this.path, required this.onMessage, this.onReady, this.interactive = true});
  /// false while a dialog or sheet is open on top, so clicks don't fall through to the 3D page.
  final bool interactive;
  final String path;
  final void Function(Map<String, dynamic> msg) onMessage;
  /// Gives the screen a way to send commands to the 3D page.
  final void Function(void Function(Map<String, dynamic> cmd) send)? onReady;
  @override
  State<UniverseView> createState() => _UniverseViewState();
}

class _UniverseViewState extends State<UniverseView> {
  static var _n = 0;
  late final String _type = 'bv-universe-${_n++}';
  late final web.HTMLIFrameElement _frame;
  JSFunction? _listener;

  @override
  void initState() {
    super.initState();
    final mine = Uri.parse(widget.path).queryParameters;
    // remembered for the next visit, when the page starts the library before the app
    try {
      web.window.localStorage.setItem('bv_lib_me', mine['me'] ?? 'man_a');
      web.window.localStorage.setItem('bv_lib_color', mine['color'] ?? '0');
    } catch (_) {}
    final adopted = _adopt(mine);
    _frame = adopted ??
        (web.HTMLIFrameElement()
          ..src = widget.path
          ..style.border = '0'
          ..style.width = '100%'
          ..style.height = '100%'
          ..allow = 'fullscreen; xr-spatial-tracking');
    ui_web.platformViewRegistry.registerViewFactory(_type, (int _) => _slot);
    if (adopted == null) _slot.append(_frame);
    _listener = ((web.MessageEvent e) {
      try {
        if (e.origin != web.window.location.origin) return;
        final d = e.data.dartify();
        if (d is Map && d['bv'] == 1) widget.onMessage(Map<String, dynamic>.from(jsonDecode(jsonEncode(d)) as Map));
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', _listener);
    widget.onReady?.call((cmd) => _frame.contentWindow?.postMessage(cmd.jsify(), web.window.location.origin.toJS));
    if (adopted != null) _moveIn(mine);
  }

  late final web.HTMLDivElement _slot = web.HTMLDivElement()
    ..style.width = '100%'
    ..style.height = '100%';
  JSObject? _boot;

  bool _move(web.Element to) => (globalContext.callMethod<JSBoolean?>('bvMove'.toJS, to, _frame))?.toDart ?? false;

  // ---- While another page (a book, the checkout) covers the library, Flutter takes this view out
  // of the document, which would restart the 3D page: the reader would lose their seat. So the
  // running iframe waits in a hidden place of the page meanwhile, paused.
  bool _shown = true;
  web.HTMLDivElement? _park;
  Timer? _back;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.valuesOf(context).enabled;
    if (on == _shown) return;
    _shown = on;
    _back?.cancel();
    if (!on) {
      if (_boot != null && !_slot.contains(_frame)) return; // still being taken over
      _park ??= web.HTMLDivElement()..style.cssText = 'position:fixed;inset:0;visibility:hidden;pointer-events:none;z-index:-1';
      web.document.body!.append(_park!);
      if (_move(_park!)) _post({'bvPause': true});
    } else if (_park?.contains(_frame) ?? false) {
      _back = Timer.periodic(const Duration(milliseconds: 16), (t) {
        if (!_slot.isConnected) return;
        t.cancel();
        _move(_slot);
        _post({'bvPause': false});
      });
    }
  }

  void _post(Map<String, dynamic> c) => _frame.contentWindow?.postMessage(c.jsify(), web.window.location.origin.toJS);

  /// The library web/index.html started before the app, if it is the one wanted here.
  web.HTMLIFrameElement? _adopt(Map<String, String> mine) {
    final boot = globalContext['bvPreboot'] as JSObject?;
    if (boot == null) return null;
    final frame = boot['frame'] as web.HTMLIFrameElement;
    final q = Uri.parse(frame.src).queryParameters;
    if (mine['mode'] != null || q['scene'] != mine['scene'] || q['people'] != mine['people']) {
      boot.callMethod('drop'.toJS);
      return null;
    }
    boot['adopted'] = true.toJS;
    _boot = boot;
    return frame;
  }

  /// Moves the running iframe into this view without reloading it, then hands over everything
  /// that happened in it so far (ready, a tapped chair or shelf…).
  void _moveIn(Map<String, String> mine) {
    Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (!mounted) {
        t.cancel();
        if (!_slot.isConnected) _frame.remove();
        return;
      }
      if (!_slot.isConnected) return;
      t.cancel();
      _move(_slot);
      _frame.style
        ..position = 'static'
        ..zIndex = 'auto';
      _post({'bvMe': mine['me'] ?? 'man_a', if (mine['admin'] == '1') 'bvAdmin': true});
      final msgs = (_boot!['msgs'].dartify() as List?) ?? const [];
      // only the latest wish counts (sit / shelf / librarian), plus ready and the last position
      final last = <String, Map<String, dynamic>>{};
      for (final m in msgs) {
        final d = Map<String, dynamic>.from(jsonDecode(jsonEncode(m)) as Map);
        final k = const {'sit', 'shelf', 'librarian', 'stand'}.contains(d['type']) ? 'wish' : '${d['type']}';
        last.remove(k);
        last[k] = d;
      }
      last.values.forEach(widget.onMessage);
      globalContext['bvPreboot'] = null;
    });
  }

  @override
  void dispose() {
    _back?.cancel();
    _park?.remove();
    if (_listener != null) web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.interactive && _frame.style.pointerEvents != 'none') {
      // a dialog opened above the library: the keyboard belongs to the app now
      (web.document.querySelector('flutter-view') as web.HTMLElement?)?.focus(web.FocusOptions(preventScroll: true));
    }
    _frame.style.pointerEvents = widget.interactive ? 'auto' : 'none';
    return HtmlElementView(viewType: _type);
  }
}
