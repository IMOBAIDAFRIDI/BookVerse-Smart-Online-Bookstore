import 'package:material_ui/material_ui.dart';
import 'package:bookverse/core/config/texts.dart';

/// Embedded web page (only available in the web build).
class WebFrame extends StatelessWidget {
  const WebFrame({super.key, required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => Center(child: Text(bvT('Device preview is available in the web admin console. Use "Preview on this device" instead.'), textAlign: TextAlign.center));
}
