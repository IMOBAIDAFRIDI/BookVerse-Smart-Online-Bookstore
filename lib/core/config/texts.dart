/// Admin-editable wording for the whole website and app.
///
/// Every user-facing literal in the storefront goes through [bvT]. The admin
/// panel (CMS → Words & texts) stores replacements in `siteConfig/live.texts`
/// ({original: replacement}); app.dart loads them here and rebuilds the page
/// tree, so a changed word appears everywhere at once – no redeploy.
library;

final Map<String, String> textOverrides = {};
String currentAppName = 'BookVerse';

/// Word / phrase swaps applied inside every text (CMS → Words & texts → Replace a word everywhere).
final Map<String, String> wordReplacements = {};

/// Returns the admin's wording for [s] (or [s] itself), with the brand name
/// "BookVerse" swapped for the name set in CMS → Branding.
String bvT(String s) {
  final o = textOverrides[s];
  var r = (o != null && o.trim().isNotEmpty) ? o : s;
  for (final e in wordReplacements.entries) {
    if (e.key.isNotEmpty) r = r.replaceAll(e.key, e.value);
  }
  if (currentAppName != 'BookVerse' && currentAppName.isNotEmpty) r = r.replaceAll('BookVerse', currentAppName);
  return r;
}
