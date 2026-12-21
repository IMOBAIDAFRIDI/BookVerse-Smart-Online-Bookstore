import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config/env.dart';

/// Android / iOS: the same three.js library page from this site, in a WebView.
/// Only this site's library page is allowed; other links are blocked.
class UniverseView extends StatefulWidget {
  const UniverseView({super.key, required this.path, required this.onMessage, this.onReady, this.interactive = true});
  final bool interactive;
  final String path;
  final void Function(Map<String, dynamic> msg) onMessage;
  final void Function(void Function(Map<String, dynamic> cmd) send)? onReady;
  @override
  State<UniverseView> createState() => _UniverseViewState();
}

class _UniverseViewState extends State<UniverseView> {
  late final WebViewController _c;

  @override
  void initState() {
    super.initState();
    final url = Uri.parse(Env.liveUrl).resolve(widget.path);
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF02030A))
      ..addJavaScriptChannel('BV', onMessageReceived: (m) {
        try {
          widget.onMessage(Map<String, dynamic>.from(jsonDecode(m.message) as Map));
        } catch (_) {}
      })
      ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) => Uri.parse(r.url).host == url.host && Uri.parse(r.url).path.startsWith('/universe/') ? NavigationDecision.navigate : NavigationDecision.prevent))
      ..loadRequest(url);
    widget.onReady?.call((cmd) => _c.runJavaScript('window.bvApply && window.bvApply(${jsonEncode(cmd)})'));
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(ignoring: !widget.interactive, child: WebViewWidget(controller: _c));
}
