import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_exception.dart';
import 'library_repository.dart';

/// Downloads a purchased PDF. The server checks ownership, then issues a
/// 5-minute link that the browser / phone saves as "Book title.pdf".
Future<void> downloadPdf(LibraryRepository repo, String bookId) async {
  final s = await repo.signedUrl(bookId, download: true);
  final ok = await launchUrl(Uri.parse(s.url), mode: LaunchMode.externalApplication, webOnlyWindowName: '_self');
  if (!ok) throw const AppException('Could not start the download. Please try again.');
}
