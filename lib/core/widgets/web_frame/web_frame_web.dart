import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Embeds a page of this site in an <iframe> (admin device previews).
class WebFrame extends StatefulWidget {
  const WebFrame({super.key, required this.url});
  final String url;
  @override
  State<WebFrame> createState() => _WebFrameState();
}

class _WebFrameState extends State<WebFrame> {
  static int _n = 0;
  late final String _type = 'bv-frame-${_n++}';

  @override
  void initState() {
    super.initState();
    ui_web.platformViewRegistry.registerViewFactory(_type, (int _) {
      final f = web.HTMLIFrameElement()
        ..src = widget.url
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%';
      return f;
    });
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _type);
}
