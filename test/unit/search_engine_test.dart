import 'package:bookverse/features/catalog/data/catalog_repository.dart';
import 'package:bookverse/features/catalog/data/search_engine.dart';
import 'package:bookverse/features/catalog/domain/book.dart';
import 'package:flutter_test/flutter_test.dart';

Book book(String id, num hard, {int stock = 5, bool pdf = true}) => Book.fromJson({
      'id': id, 'title': 'Book $id', 'authors': ['A'], 'hard_selling_price': hard, 'hard_original_price': hard,
      'pdf_selling_price': hard / 2, 'pdf_original_price': hard / 2, 'stock': stock, 'pdf_available': pdf,
      'categories': ['Programming'], 'category_slugs': ['programming'], 'rating': 4, 'review_count': 1,
    });

void main() {
  final books = [book('a', 2260), book('b', 1800), book('c', 5000)];

  test('Hard copy only compares the budget with the hard-copy price (regression)', () {
    final r = SearchEngine.run(books, const SearchFilters(maxPrice: 2000, hardOnly: true));
    expect(r.map((b) => b.id), ['b']);
  });

  test('PDF only compares the budget with the PDF price', () {
    final r = SearchEngine.run(books, const SearchFilters(maxPrice: 2000, pdfOnly: true));
    expect(r.map((b) => b.id).toSet(), {'a', 'b'});
  });

  test('no format chosen: tells which format fits', () {
    const f = SearchFilters(maxPrice: 2000);
    expect(SearchEngine.budgetFormats(books[0], f), {'pdf'});
    expect(SearchEngine.budgetFormats(books[1], f), {'hard', 'pdf'});
    expect(SearchEngine.run(books, f).length, 2);
  });

  test('returns every match – no cut-off at 60', () {
    final many = [for (var i = 0; i < 150; i++) book('x$i', 1000)];
    expect(SearchEngine.run(many, const SearchFilters()).length, 150);
  });
}
