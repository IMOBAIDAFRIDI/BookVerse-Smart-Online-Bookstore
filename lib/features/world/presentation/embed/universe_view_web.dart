import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Web: the three.js library runs in a same-origin iframe; messages come back via postMessage.
class UniverseView extends StatefulWidget {
  const UniverseView({super.key, required this.path, required this.onMessage});
  final String path;
  final void Function(Map<String, dynamic> msg) onMessage;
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
    _frame = web.HTMLIFrameElement()
      ..src = widget.path
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%'
      ..allow = 'fullscreen; xr-spatial-tracking';
    ui_web.platformViewRegistry.registerViewFactory(_type, (int _) => _frame);
    _listener = ((web.MessageEvent e) {
      try {
        if (e.origin != web.window.location.origin) return;
        final d = e.data.dartify();
        if (d is Map && d['bv'] == 1) widget.onMessage(Map<String, dynamic>.from(jsonDecode(jsonEncode(d)) as Map));
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', _listener);
  }

  @override
  void dispose() {
    if (_listener != null) web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _type);
}
