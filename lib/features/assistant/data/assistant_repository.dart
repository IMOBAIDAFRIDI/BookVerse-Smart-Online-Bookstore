import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';

class AssistantReply {
  const AssistantReply({required this.text, this.books = const [], this.fallback = false});
  final String text;
  final List<Book> books;
  final bool fallback;
}

/// Gemini (Vertex AI) runs ONLY inside the `assistant` Cloud Function, which
/// grounds every answer in real catalogue books. No API key exists in the app.
class AssistantRepository {
  AssistantRepository(this._fns, this._ref);
  final FirebaseFunctions _fns;
  final Ref _ref;

  CatalogRepository get _catalog => _ref.read(catalogRepositoryProvider);

  Future<AssistantReply> ask(String message, List<Map<String, String>> history) async {
    try {
      final d = Map<String, dynamic>.from(await callFn(_fns, 'assistant', {'message': message, 'history': history}) as Map);
      final ids = ((d['book_ids'] as List?) ?? const []).cast<String>();
      final books = ids.isEmpty ? <Book>[] : await _catalog.booksByIds(ids);
      return AssistantReply(text: d['reply'] as String? ?? '', books: books, fallback: d['fallback'] == true);
    } catch (e) {
      // On-device catalogue fallback keeps the assistant useful when AI is down.
      try {
        var books = await _catalog.search(SearchFilters(query: message.split(' ').where((w) => w.length > 3).take(3).join(' ')), limit: 6);
        if (books.isEmpty) books = await _catalog.recommended(limit: 6);
        return AssistantReply(text: 'The AI assistant is offline right now, so here are matches from our catalogue:', books: books, fallback: true);
      } catch (_) {
        throw AppException.from(e);
      }
    }
  }

  Future<String> summary(String bookId) async {
    try {
      return (await callFn(_fns, 'assistant', {'mode': 'summary', 'book_id': bookId}) as Map)['reply'] as String;
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

final assistantRepositoryProvider = Provider((ref) => AssistantRepository(ref.watch(functionsProvider), ref));
