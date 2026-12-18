import 'package:material_ui/material_ui.dart';
import 'package:bookverse/core/config/texts.dart';

import '../theme/app_colors.dart';

/// Renders the small markdown subset the CMS page editor uses:
/// `# H1`, `## H2`, `### H3`, `- bullet`, `1. numbered`, `**bold**`, blank-line paragraphs.
class SimpleMarkdown extends StatelessWidget {
  const SimpleMarkdown(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final out = <Widget>[];
    for (final raw in text.replaceAll('\r', '').split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        out.add(const SizedBox(height: 10));
      } else if (line.startsWith('### ')) {
        out.add(Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text(line.substring(4), style: t.titleMedium)));
      } else if (line.startsWith('## ')) {
        out.add(Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(line.substring(3), style: t.titleLarge)));
      } else if (line.startsWith('# ')) {
        out.add(Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: Text(line.substring(2), style: t.headlineSmall)));
      } else if (RegExp(r'^\s*[-*] ').hasMatch(line)) {
        out.add(_bullet(context, Icon(Icons.circle, size: 6, color: AppColors.secondary), line.replaceFirst(RegExp(r'^\s*[-*] '), '')));
      } else if (RegExp(r'^\s*\d+\. ').hasMatch(line)) {
        final n = RegExp(r'^\s*(\d+)\. ').firstMatch(line)!.group(1)!;
        out.add(_bullet(context, Text(bvT('$n.'), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)), line.replaceFirst(RegExp(r'^\s*\d+\. '), '')));
      } else {
        out.add(Padding(padding: const EdgeInsets.only(bottom: 4), child: Text.rich(_inline(line, t.bodyLarge))));
      }
    }
    return SelectionArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: out));
  }

  Widget _bullet(BuildContext context, Widget marker, String body) => Padding(
    padding: const EdgeInsets.only(left: 6, bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 22, child: Padding(padding: const EdgeInsets.only(top: 7), child: Align(alignment: Alignment.topLeft, child: marker))),
        Expanded(child: Text.rich(_inline(body, Theme.of(context).textTheme.bodyLarge))),
      ],
    ),
  );

  static TextSpan _inline(String s, TextStyle? base) {
    final parts = s.split('**');
    return TextSpan(
      style: base,
      children: [for (var i = 0; i < parts.length; i++) TextSpan(text: parts[i], style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null)],
    );
  }
}
