import '../domain/book.dart';
import 'catalog_repository.dart';

/// On-device search with typo tolerance (trigram similarity), filters and
/// sorting – trigram similarity, runs on-device over the cached catalogue.
abstract final class SearchEngine {
  static Set<String> _grams(String s) {
    final t = '  ${s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9؀-ۿ ]'), '')} ';
    return {for (var i = 0; i < t.length - 2; i++) t.substring(i, i + 3)};
  }

  /// Jaccard similarity of trigram sets (0..1).
  static double similarity(String a, String b) {
    final x = _grams(a), y = _grams(b);
    if (x.isEmpty || y.isEmpty) return 0;
    return x.intersection(y).length / x.union(y).length;
  }

  static double score(Book b, String q) {
    final lq = q.toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 13 && b.isbn13 == digits) return 10;
    var s = 0.0;
    if (b.title.toLowerCase().contains(lq)) s = 3;
    s = [s, similarity(b.title, q) * 2, for (final a in b.authors) a.toLowerCase().contains(lq) ? 2.5 : similarity(a, q) * 1.6].reduce((a, c) => a > c ? a : c);
    if (b.categories.any((c) => c.toLowerCase().contains(lq))) s = s < 1.5 ? 1.5 : s;
    if ((b.description ?? '').toLowerCase().contains(lq)) s = s < 0.6 ? 0.6 : s;
    return s;
  }

  /// Formats of [b] whose own selling price is inside the budget: Hard Copy only → hard price,
  /// PDF only → PDF price, neither chosen → each format checked on its own price.
  static Set<String> budgetFormats(Book b, SearchFilters f) {
    bool fits(double p) => (f.minPrice == null || p >= f.minPrice!) && (f.maxPrice == null || p <= f.maxPrice!);
    final wantHard = f.hardOnly || !f.pdfOnly, wantPdf = f.pdfOnly || !f.hardOnly;
    return {
      if (wantHard && b.inStock && fits(b.hard.selling.toDouble())) 'hard',
      if (wantPdf && b.pdfAvailable && fits(b.pdf.selling.toDouble())) 'pdf',
    };
  }

  static double _price(Book b, SearchFilters f) => (f.pdfOnly && !f.hardOnly ? b.pdf.selling : b.hard.selling).toDouble();

  static List<Book> run(List<Book> books, SearchFilters f) {
    final q = (f.query ?? '').trim();
    final scored = <(Book, double)>[];
    for (final b in books) {
      final sc = q.isEmpty ? 1.0 : score(b, q);
      if (q.isNotEmpty && sc < 0.4) continue;
      if (f.category != null && !b.categorySlugs.contains(f.category) && !b.categories.contains(f.category)) continue;
      if (f.author != null && !b.authors.any((a) => a.toLowerCase().contains(f.author!.toLowerCase()))) continue;
      if (f.language != null && b.language != f.language) continue;
      if ((f.minPrice != null || f.maxPrice != null) && budgetFormats(b, f).isEmpty) continue;
      if (f.minDiscount != null && b.hard.discountPercent.toDouble() < f.minDiscount!) continue;
      if (f.minRating != null && b.rating < f.minRating!) continue;
      if (f.hardOnly && !b.inStock) continue;
      if (f.pdfOnly && !b.pdfAvailable) continue;
      scored.add((b, sc));
    }
    // Typo tolerance is a fallback: when real (substring) matches exist, drop the weak fuzzy ones
    // – e.g. "sherlock" should not also list the short title "She".
    if (q.isNotEmpty && scored.any((e) => e.$2 >= 2.5)) scored.removeWhere((e) => e.$2 < 1.2);
    int cmp(num a, num b) => b.compareTo(a);
    scored.sort((x, y) => switch (f.sort) {
          'relevance' when q.isNotEmpty => cmp(x.$2, y.$2),
          'newest' => y.$1.createdAt.compareTo(x.$1.createdAt),
          'price_asc' => _price(x.$1, f).compareTo(_price(y.$1, f)),
          'price_desc' => _price(y.$1, f).compareTo(_price(x.$1, f)),
          'discount' => cmp(x.$1.hard.discountPercent.toDouble(), y.$1.hard.discountPercent.toDouble()),
          'rating' => cmp(x.$1.rating, y.$1.rating),
          _ => cmp(x.$1.popularity, y.$1.popularity),
        });
    return scored.map((e) => e.$1).toList();
  }

  static List<Suggestion> suggest(List<Book> books, String q) {
    final lq = q.toLowerCase();
    final scored = [for (final b in books) (b, score(b, q))]..sort((a, b) => b.$2.compareTo(a.$2));
    final strong = scored.isNotEmpty && scored.first.$2 >= 2.5;
    final out = <Suggestion>[
      for (final (b, sc) in scored.take(6))
        if (sc >= (strong ? 1.2 : 0.6)) Suggestion(b.title, 'book', b.id),
    ];
    final authors = <String>{for (final b in books) ...b.authors.where((a) => a.toLowerCase().contains(lq) || similarity(a, q) > 0.35)};
    out.addAll(authors.take(3).map((a) => Suggestion(a, 'author', null)));
    final cats = <String>{for (final b in books) ...b.categories.where((c) => c.toLowerCase().contains(lq))};
    out.addAll(cats.take(2).map((c) => Suggestion(c, 'category', null)));
    return out;
  }
}
