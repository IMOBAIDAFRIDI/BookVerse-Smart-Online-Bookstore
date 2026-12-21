import 'package:decimal/decimal.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/price_widgets.dart';
import '../../catalog/data/catalog_repository.dart';
import '../data/admin_repository.dart';
import 'admin_shell.dart';
import 'export_utils.dart';

final _adminBooksProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, (String, String)>(
  (ref, a) => ref.watch(adminRepositoryProvider).books(search: a.$1, filter: a.$2),
);

class AdminBooksScreen extends ConsumerStatefulWidget {
  const AdminBooksScreen({super.key, this.filter = 'all'});
  final String filter;

  @override
  ConsumerState<AdminBooksScreen> createState() => _AdminBooksScreenState();
}

class _AdminBooksScreenState extends ConsumerState<AdminBooksScreen> {
  String _q = '';
  late String _filter = widget.filter;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(_adminBooksProvider((_q, _filter)));
    return AdminPage(
      actions: [
        OutlinedButton.icon(
          onPressed: () {
            final rows = data.value ?? const [];
            exportCsv(
              'bookverse_inventory',
              ['Title', 'ISBN', 'Hard original', 'Hard selling', 'PDF selling', 'Discount %', 'Price status', 'Stock'],
              [
                for (final b in rows)
                  [
                    b['title'],
                    b['isbn13'],
                    (b['book_prices'] as Map?)?['hard_original_price'],
                    (b['book_prices'] as Map?)?['hard_selling_price'],
                    (b['book_prices'] as Map?)?['pdf_selling_price'],
                    (b['book_prices'] as Map?)?['discount_percent'],
                    (b['book_prices'] as Map?)?['price_status'],
                    (b['inventory'] as Map?)?['quantity'],
                  ],
              ],
            );
          },
          icon: const Icon(Icons.table_view_rounded),
          label: const Text('Export Excel (CSV)'),
        ),
        FilledButton.icon(onPressed: () => context.go('/admin/books/new'), icon: const Icon(Icons.add_rounded), label: const Text('Add book')),
      ],
      children: [
        data.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(_adminBooksProvider)),
          data: (books) => AdminTable(
            header: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 320,
                    child: TextField(
                      decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Search title or ISBN'),
                      onSubmitted: (v) => setState(() => _q = v.trim()),
                    ),
                  ),
                  for (final (k, l) in const [
                    ('all', 'All'),
                    ('active', 'Active'),
                    ('unverified', 'Needs price verification'),
                    ('low_stock', 'Low stock'),
                    ('archived', 'Archived'),
                  ])
                    ChoiceChip(label: Text(l), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
                  Text('${books.length} books', style: TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
            columns: const ['Book', 'Hard copy', 'PDF (auto 50%)', 'Discount', 'Price status', 'Stock', 'Formats', ''],
            onRowTap: (i) => context.go('/admin/books/${books[i]['id']}'),
            rows: [
              for (final b in books)
                () {
                  final p = (b['book_prices'] as Map?) ?? const {};
                  final inv = (b['inventory'] as Map?) ?? const {};
                  final authors = ((b['book_authors'] as List?) ?? const []).map((a) => (a['authors'] as Map)['name']).join(', ');
                  final formats = ((b['book_formats'] as List?) ?? const []).where((f) => f['is_available'] == true).map((f) => f['format']).join(' + ');
                  final qty = (inv['quantity'] as int?) ?? 0;
                  return <Widget>[
                    SizedBox(
                      width: 300,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            height: 44,
                            child: BookCover(url: b['cover_url'] as String?, title: b['title'] as String, radius: 4),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  b['title'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  authors,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text('${Money.pkr(p['hard_selling_price'])}${p['hard_original_price'] != null ? '\n${Money.pkr(p['hard_original_price'])}' : ''}'),
                    Text(Money.pkr(p['pdf_selling_price'])),
                    (p['discount_percent'] as num? ?? 0) > 0 && p['price_status'] != 'unverified'
                        ? DiscountBadge(percent: (p['discount_percent'] as num).round(), compact: true)
                        : const Text('—'),
                    StatusChip((p['price_status'] as String?) ?? 'none'),
                    Text(
                      '$qty',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: qty == 0 ? AppColors.discount : (qty <= ((inv['low_stock_threshold'] as int?) ?? 5) ? const Color(0xFFF59E0B) : null),
                      ),
                    ),
                    Text(formats),
                    b['is_archived'] == true ? StatusChip('archived', color: AppColors.muted) : const Icon(Icons.chevron_right_rounded),
                  ];
                }(),
            ],
          ),
        ),
      ],
    );
  }
}

/// Add / edit book. Admins enter ONLY hard-copy prices; the PDF prices,
/// discounts and savings are calculated live (same rules as the DB).
class AdminBookEditor extends ConsumerStatefulWidget {
  const AdminBookEditor({super.key, this.bookId});
  final String? bookId;

  @override
  ConsumerState<AdminBookEditor> createState() => _AdminBookEditorState();
}

class _AdminBookEditorState extends ConsumerState<AdminBookEditor> {
  final _form = GlobalKey<FormState>();
  final c = <String, TextEditingController>{
    for (final k in [
      'title',
      'subtitle',
      'authors',
      'publisher',
      'isbn13',
      'year',
      'pages',
      'language',
      'description',
      'cover_url',
      'hard_original',
      'hard_selling',
      'source',
      'stock',
      'low',
    ])
      k: TextEditingController(),
  };
  PriceStatus _status = PriceStatus.unverified;
  bool _pdfRefConfirmed = false;
  bool _hardAvailable = true;
  bool _pdfAvailable = false;
  String _rights = 'none';
  bool _featured = false;
  bool _aiSummary = false;
  bool _freeRead = false, _freeGuests = false;
  Map<String, dynamic> _rightsMap = const {};
  bool _archived = false;
  final _cats = <String>{};
  bool _loading = true;
  bool _saving = false;
  String? _id;
  String? _pdfPath;
  String? _epubPath;
  String? _samplePath;
  List<Map<String, dynamic>> _history = const [];

  @override
  void initState() {
    super.initState();
    _id = widget.bookId;
    c['language']!.text = 'English';
    c['stock']!.text = '0';
    c['low']!.text = '5';
    for (final k in ['hard_original', 'hard_selling']) {
      c[k]!.addListener(() => setState(() {}));
    }
    _load();
  }

  Future<void> _load() async {
    if (_id == null) {
      setState(() => _loading = false);
      return;
    }
    final repo = ref.read(adminRepositoryProvider);
    try {
      final b = await repo.bookForEdit(_id!);
      final p = (b['book_prices'] as Map?) ?? {};
      final inv = (b['inventory'] as Map?) ?? {};
      final formats = ((b['book_formats'] as List?) ?? const []).cast<Map>();
      final authors = ((b['book_authors'] as List?) ?? const []).cast<Map>()..sort((x, y) => (x['position'] as int).compareTo(y['position'] as int));
      c['title']!.text = b['title'] ?? '';
      c['subtitle']!.text = b['subtitle'] ?? '';
      c['authors']!.text = authors.map((a) => (a['authors'] as Map)['name']).join(', ');
      c['publisher']!.text = (b['publishers'] as Map?)?['name'] ?? '';
      c['isbn13']!.text = b['isbn13'] ?? '';
      c['year']!.text = b['publication_year']?.toString() ?? '';
      c['pages']!.text = b['pages']?.toString() ?? '';
      c['language']!.text = b['language'] ?? 'English';
      c['description']!.text = b['description'] ?? '';
      c['cover_url']!.text = b['cover_url'] ?? '';
      c['hard_original']!.text = p['hard_original_price']?.toString() ?? '';
      c['hard_selling']!.text = p['hard_selling_price']?.toString() ?? '';
      c['source']!.text = p['original_price_source'] ?? '';
      c['stock']!.text = '${inv['quantity'] ?? 0}';
      c['low']!.text = '${inv['low_stock_threshold'] ?? 5}';
      _status = PriceStatus.parse(p['price_status'] as String?);
      _pdfRefConfirmed = p['pdf_reference_confirmed'] == true;
      final hard = formats.where((f) => f['format'] == 'hard').firstOrNull;
      final pdf = formats.where((f) => f['format'] == 'pdf').firstOrNull;
      _hardAvailable = hard?['is_available'] ?? true;
      _pdfAvailable = pdf?['is_available'] ?? false;
      _rights = pdf?['rights'] ?? 'none';
      _featured = b['is_featured'] == true;
      _aiSummary = b['ai_summary_allowed'] == true;
      _rightsMap = Map<String, dynamic>.from((b['rights'] as Map?) ?? const {});
      _freeRead = (b['rights'] as Map?)?['free_full_read'] == true;
      _freeGuests = (b['rights'] as Map?)?['free_guests'] == true;
      _archived = b['is_archived'] == true;
      _cats.addAll(((b['book_categories'] as List?) ?? const []).map((x) => x['category_id'] as String));
      _pdfPath =
          (b['digital_files'] as Map?)?['storage_path'] as String? ??
          ((b['digital_files'] is List && (b['digital_files'] as List).isNotEmpty) ? (b['digital_files'] as List).first['storage_path'] as String? : null);
      _epubPath = (b['epub_path'] as String?)?.replaceFirst('book-epubs/', '');
      _samplePath =
          (b['sample_files'] as Map?)?['storage_path'] as String? ??
          ((b['sample_files'] is List && (b['sample_files'] as List).isNotEmpty) ? (b['sample_files'] as List).first['storage_path'] as String? : null);
      _history = await repo.priceHistory(_id!);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  Decimal? _d(String k) => Decimal.tryParse(c[k]!.text.trim().replaceAll(',', ''));

  List<String> get _priceErrors => PricingBookValidator.errors(_d('hard_selling'), _d('hard_original'), _status, c['source']!.text);

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_priceErrors.isNotEmpty) {
      showAppSnack(context, _priceErrors.first, error: true);
      return;
    }
    if (_pdfAvailable && _rights == 'none') {
      showAppSnack(context, 'Select the digital distribution authorization before selling the PDF', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await ref.read(adminRepositoryProvider).upsertBook({
        'id': _id,
        'title': c['title']!.text.trim(),
        'subtitle': c['subtitle']!.text.trim().isEmpty ? null : c['subtitle']!.text.trim(),
        'authors': c['authors']!.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        'publisher': c['publisher']!.text.trim(),
        'isbn13': c['isbn13']!.text.trim(),
        'publication_year': c['year']!.text.trim(),
        'pages': c['pages']!.text.trim(),
        'language': c['language']!.text.trim(),
        'description': c['description']!.text.trim(),
        'cover_url': c['cover_url']!.text.trim().isEmpty ? null : c['cover_url']!.text.trim(),
        'category_ids': _cats.toList(),
        'hard_original_price': c['hard_original']!.text.trim(),
        'hard_selling_price': c['hard_selling']!.text.trim(),
        'price_status': _status.name,
        'original_price_source': c['source']!.text.trim(),
        'pdf_reference_confirmed': _pdfRefConfirmed,
        'hard_available': _hardAvailable,
        'pdf_available': _pdfAvailable,
        'pdf_rights': _rights,
        'stock': int.tryParse(c['stock']!.text) ?? 0,
        'low_stock_threshold': int.tryParse(c['low']!.text) ?? 5,
        'is_featured': _featured,
        'ai_summary_allowed': _aiSummary,
        'rights': {..._rightsMap, 'free_full_read': _freeRead, 'free_guests': _freeRead && _freeGuests},
        'is_archived': _archived,
      });
      _id = id;
      ref.invalidate(_adminBooksProvider);
      ref.invalidate(bookProvider(id));
      if (mounted) {
        showAppSnack(context, 'Book saved – PDF prices recalculated automatically');
        context.go('/admin/books/$id');
      }
      _history = await ref.read(adminRepositoryProvider).priceHistory(id);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _upload(String kind) async {
    if (_id == null) {
      showAppSnack(context, 'Save the book first, then upload files', error: true);
      return;
    }
    final type = kind == 'cover'
        ? const XTypeGroup(label: 'Images', extensions: ['jpg', 'jpeg', 'png', 'webp'])
        : kind == 'epub'
            ? const XTypeGroup(label: 'EPUB', extensions: ['epub'])
            : const XTypeGroup(label: 'PDF', extensions: ['pdf']);
    final file = await openFile(acceptedTypeGroups: [type]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final repo = ref.read(adminRepositoryProvider);
    try {
      if (kind == 'cover') {
        final ext = file.name.split('.').last.toLowerCase().replaceAll('jpg', 'jpeg');
        final url = await repo.upload('covers', '$_id/cover_${DateTime.now().millisecondsSinceEpoch}.$ext', bytes, 'image/$ext');
        setState(() => c['cover_url']!.text = url);
      } else if (kind == 'pdf') {
        if (_rights == 'none') throw const AppException('Choose the distribution authorization first');
        final path = '$_id.pdf';
        await repo.upload('book-pdfs', path, bytes, 'application/pdf');
        await repo.setDigitalFile(_id!, path, bytes.length, _rights);
        setState(() => _pdfPath = path);
      } else if (kind == 'epub') {
        if (_rights == 'none') throw const AppException('Choose the distribution authorization first');
        final path = '$_id.epub';
        await repo.upload('book-epubs', path, bytes, 'application/epub+zip');
        await repo.setEpubFile(_id!, path);
        setState(() => _epubPath = path);
      } else {
        final path = '$_id-sample.pdf';
        await repo.upload('samples', path, bytes, 'application/pdf');
        await repo.setSampleFile(_id!, path);
        setState(() => _samplePath = path);
      }
      if (mounted) showAppSnack(context, 'Uploaded ${file.name}');
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    }
  }

  Widget _field(String k, String label, {int lines = 1, TextInputType? type, String? Function(String?)? v, String? hint, double width = 300}) => SizedBox(
    width: width,
    child: TextFormField(
      controller: c[k],
      maxLines: lines,
      keyboardType: type,
      validator: v,
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final cats = ref.watch(categoriesProvider).value ?? const [];
    final sell = _d('hard_selling');
    final orig = _d('hard_original');
    final preview = sell == null || sell <= Decimal.zero
        ? null
        : BookPricing(hardSelling: sell, hardOriginal: orig, status: _status, pdfReferenceConfirmed: _pdfRefConfirmed);
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final details = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            _field('title', 'Title *', width: 620, v: (x) => (x ?? '').trim().isEmpty ? 'Required' : null),
            _field('subtitle', 'Subtitle', width: 620),
            _field('authors', 'Authors (comma separated) *', width: 620, v: (x) => (x ?? '').trim().isEmpty ? 'Required' : null),
            _field('publisher', 'Publisher'),
            _field(
              'isbn13',
              'ISBN-13',
              hint: '978…',
              v: (x) => (x ?? '').isEmpty || RegExp(r'^97[89]\d{10}$').hasMatch(x!.replaceAll('-', '')) ? null : 'Invalid ISBN-13',
            ),
            _field('year', 'Publication year', type: TextInputType.number, width: 140),
            _field('pages', 'Pages', type: TextInputType.number, width: 140),
            _field('language', 'Language', width: 300),
            _field('description', 'Description', lines: 5, width: 620),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field('cover_url', 'Cover image URL', width: 480),
                const SizedBox(width: 8),
                OutlinedButton.icon(onPressed: () => _upload('cover'), icon: const Icon(Icons.upload_rounded), label: const Text('Upload')),
              ],
            ),
            SizedBox(
              width: 620,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final cat in cats)
                    FilterChip(
                      label: Text(cat.name),
                      selected: _cats.contains(cat.id),
                      onSelected: (s) => setState(() => s ? _cats.add(cat.id) : _cats.remove(cat.id)),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 620,
              child: Wrap(
                spacing: 20,
                children: [
                  FilterChip(label: const Text('Featured on homepage'), selected: _featured, onSelected: (v) => setState(() => _featured = v)),
                  FilterChip(label: const Text('Allow AI summary'), selected: _aiSummary, onSelected: (v) => setState(() => _aiSummary = v)),
                  Tooltip(
                    message: 'Only switch on when you hold the rights to let everyone read the complete book online for free. Pages are streamed one at a time; nothing is downloadable.',
                    child: FilterChip(label: const Text('Read for Free (complete, online)'), selected: _freeRead, onSelected: (v) => setState(() => _freeRead = v)),
                  ),
                  if (_freeRead) FilterChip(label: const Text('…also for guests (no account)'), selected: _freeGuests, onSelected: (v) => setState(() => _freeGuests = v)),
                  FilterChip(label: const Text('Archived (hidden from store)'), selected: _archived, onSelected: (v) => setState(() => _archived = v)),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final pricing = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pricing (PKR)', style: Theme.of(context).textTheme.titleLarge),
            Text('Enter hard-copy prices only. The PDF is always exactly 50% and is calculated automatically.', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _field('hard_original', 'Genuine hard copy original price', type: const TextInputType.numberWithOptions(decimal: true), width: 260),
                _field(
                  'hard_selling',
                  'Hard copy selling price *',
                  type: const TextInputType.numberWithOptions(decimal: true),
                  width: 260,
                  v: (x) => Decimal.tryParse((x ?? '').replaceAll(',', '')) == null ? 'Required' : null,
                ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<PriceStatus>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Original price verification'),
              items: const [
                DropdownMenuItem(value: PriceStatus.unverified, child: Text('Unverified – do not show a discount')),
                DropdownMenuItem(value: PriceStatus.verified, child: Text('Verified genuine retail price')),
                DropdownMenuItem(value: PriceStatus.demo, child: Text('Demo data (clearly labelled)')),
              ],
              onChanged: (v) => setState(() => _status = v!),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: c['source'],
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Original price verification source',
                hintText: 'e.g. Publisher list price, 2026 catalogue p.14 / URL',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Genuine original price also applies to the digital edition'),
              subtitle: const Text('Only then is the PDF shown with a struck-through reference price.'),
              value: _pdfRefConfirmed,
              onChanged: (v) => setState(() => _pdfRefConfirmed = v),
            ),
            for (final e in _priceErrors)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• $e', style: TextStyle(color: AppColors.discount)),
              ),
            const Divider(height: 28),
            Text('Live pricing preview', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            if (preview == null)
              Text('Enter a selling price to see the preview.', style: TextStyle(color: AppColors.muted))
            else
              Wrap(
                spacing: 18,
                runSpacing: 18,
                children: [
                  _PreviewCard(label: 'HARD COPY', price: preview.hard),
                  _PreviewCard(label: 'SOFT COPY (PDF)', price: preview.pdf),
                  SizedBox(
                    width: 260,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _kv('Hard discount', '${preview.hard.discountPercent}%'),
                        _kv('Hard savings', Money.pkr(preview.hard.savings)),
                        _kv('PDF reference price', preview.pdfOriginal == null ? '—' : Money.pkr(preview.pdfOriginal)),
                        _kv('PDF selling price', Money.pkr(preview.pdfSelling)),
                        _kv('PDF discount', '${preview.pdf.discountPercent}%'),
                        _kv('PDF savings', Money.pkr(preview.pdf.savings)),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );

    final stock = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Formats, inventory & files', style: Theme.of(context).textTheme.titleLarge),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sell hard copy'),
              value: _hardAvailable,
              onChanged: (v) => setState(() => _hardAvailable = v),
            ),
            Wrap(
              spacing: 14,
              children: [
                _field('stock', 'Stock quantity', type: TextInputType.number, width: 180),
                _field('low', 'Low-stock alert at', type: TextInputType.number, width: 180),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sell PDF'),
              value: _pdfAvailable,
              onChanged: (v) => setState(() => _pdfAvailable = v),
            ),
            DropdownButtonFormField<String>(
              initialValue: _rights,
              decoration: const InputDecoration(labelText: 'Digital distribution authorization'),
              items: const [
                DropdownMenuItem(value: 'none', child: Text('None – PDF cannot be sold')),
                DropdownMenuItem(value: 'licensed', child: Text('Licensed by publisher / rights holder')),
                DropdownMenuItem(value: 'public_domain', child: Text('Public domain')),
                DropdownMenuItem(value: 'demo_placeholder', child: Text('Demo placeholder file')),
              ],
              onChanged: (v) => setState(() => _rights = v!),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _upload('pdf'),
                  icon: const Icon(Icons.lock_rounded),
                  label: Text(_pdfPath == null ? 'Upload full PDF (private)' : 'Replace full PDF'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _upload('epub'),
                  icon: const Icon(Icons.lock_rounded),
                  label: Text(_epubPath == null ? 'Upload EPUB (private, optional)' : 'Replace EPUB'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _upload('sample'),
                  icon: const Icon(Icons.chrome_reader_mode_rounded),
                  label: Text(_samplePath == null ? 'Upload sample PDF' : 'Replace sample'),
                ),
              ],
            ),
            if (_pdfPath != null) Text('Private file: book-pdfs/$_pdfPath', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            if (_epubPath != null) Text('Private EPUB: book-epubs/$_epubPath', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            if (_samplePath != null) Text('Sample: samples/$_samplePath', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ),
    );

    final history = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Price-change history', style: Theme.of(context).textTheme.titleLarge),
            if (_history.isEmpty) Text('No changes recorded yet.', style: TextStyle(color: AppColors.muted)),
            for (final h in _history)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Hard ${Money.pkr(h['hard_selling_price'])}${h['hard_original_price'] != null ? ' (orig ${Money.pkr(h['hard_original_price'])})' : ''} · PDF ${Money.pkr(h['pdf_selling_price'])}',
                ),
                subtitle: Text(
                  '${DateFormat.yMMMd().add_jm().format(DateTime.parse(h['changed_at'] as String).toLocal())} · ${h['price_status']}${h['original_price_source'] != null ? ' · ${h['original_price_source']}' : ''}',
                ),
              ),
          ],
        ),
      ),
    );

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              IconButton(onPressed: () => context.go('/admin/books'), icon: const Icon(Icons.arrow_back_rounded)),
              Text(_id == null ? 'Add book' : 'Edit book', style: Theme.of(context).textTheme.headlineSmall),
              const Spacer(),
              FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_rounded), label: Text(_saving ? 'Saving…' : 'Save book')),
            ],
          ),
          const SizedBox(height: 14),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(children: [details, const SizedBox(height: 16), stock])),
                const SizedBox(width: 16),
                Expanded(child: Column(children: [pricing, const SizedBox(height: 16), history])),
              ],
            )
          else ...[
            details,
            const SizedBox(height: 16),
            pricing,
            const SizedBox(height: 16),
            stock,
            const SizedBox(height: 16),
            history,
          ],
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: TextStyle(color: AppColors.muted)),
        ),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.label, required this.price});
  final String label;
  final FormatPrice price;

  @override
  Widget build(BuildContext context) => Container(
    width: 220,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(16),
    ),
    child: PriceBlock(price: price, size: PriceSize.medium, label: label),
  );
}

/// Thin wrapper so the admin form shows the same validation as the DB.
abstract final class PricingBookValidator {
  static List<String> errors(Decimal? sell, Decimal? orig, PriceStatus status, String source) =>
      BookPricing.validate(hardSelling: sell, hardOriginal: orig, status: status, source: source);
}
