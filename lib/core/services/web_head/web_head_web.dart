import 'package:web/web.dart' as web;

String? _last;

/// Applies the CMS SEO settings and favicon to the live page.
void applyWebHead({required String title, String? description, String? keywords, String? favicon, String? ogImage}) {
  final key = '$title|$description|$keywords|$favicon|$ogImage';
  if (key == _last) return;
  _last = key;
  web.document.title = title;
  void meta(String attr, String name, String? content) {
    if (content == null || content.isEmpty) return;
    var el = web.document.querySelector('meta[$attr="$name"]');
    if (el == null) {
      el = web.document.createElement('meta')..setAttribute(attr, name);
      web.document.head?.append(el);
    }
    el.setAttribute('content', content);
  }

  meta('name', 'description', description);
  meta('name', 'keywords', keywords);
  meta('property', 'og:title', title);
  meta('property', 'og:description', description);
  meta('property', 'og:image', ogImage);
  if (favicon != null && favicon.isNotEmpty) {
    var link = web.document.querySelector('link[rel="icon"]');
    if (link == null) {
      link = web.document.createElement('link')..setAttribute('rel', 'icon');
      web.document.head?.append(link);
    }
    link.setAttribute('href', favicon);
  }
}
