import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/auth_prompt.dart';
import '../../library/presentation/reading_companion.dart' show LibrarianFace;
import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/book_cover.dart';
import '../../cart/data/cart_repository.dart';
import '../../catalog/domain/book.dart';

/// Books the reader has taken off a library shelf and is carrying to the librarian.
/// Kept in memory only; nothing is reserved or charged until the real checkout.
class LibraryBasket extends Notifier<List<Book>> {
  @override
  List<Book> build() => const [];
  void pick(Book b) {
    if (state.any((x) => x.id == b.id)) return;
    state = [...state, b];
  }

  void drop(String id) => state = state.where((b) => b.id != id).toList();
  void clear() => state = const [];
}

final libraryBasketProvider = NotifierProvider<LibraryBasket, List<Book>>(LibraryBasket.new);

/// The librarian's counter: confirms the books and formats, packs them (animation) and hands
/// over to the normal secure checkout, where the payment runs through the store's payment
/// gateway (sandbox mode on this site). The librarian never takes or approves a payment.
Future<void> showLibrarianCounter(BuildContext context, WidgetRef ref, {required String storeName}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _Counter(storeName: storeName),
  );
}

class _Counter extends ConsumerStatefulWidget {
  const _Counter({required this.storeName});
  final String storeName;
  @override
  ConsumerState<_Counter> createState() => _CounterState();
}

class _CounterState extends ConsumerState<_Counter> {
  final _format = <String, BookFormat>{};
  bool _busy = false;

  BookFormat _fmt(Book b) => _format[b.id] ?? (b.inStock ? BookFormat.hard : BookFormat.pdf);
  bool _can(Book b, BookFormat f) => f == BookFormat.hard ? b.inStock : b.pdfAvailable;

  Future<void> _packAndPay(List<Book> books) async {
    if (!await requireSignIn(context, ref, reason: 'buy your books') || !mounted) return;
    setState(() => _busy = true);
    try {
      final cart = ref.read(cartRepositoryProvider);
      for (final b in books) {
        await cart.add(b.id, _fmt(b));
      }
      if (!mounted) return;
      final hard = books.where((b) => _fmt(b) == BookFormat.hard).length;
      await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _PackingAnimation(books: books.length, hard: hard, storeName: widget.storeName));
      ref.read(libraryBasketProvider.notifier).clear();
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        Navigator.pop(context);
        context.push('/checkout');
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(libraryBasketProvider);
    final t = Theme.of(context).textTheme;
    var total = 0.0;
    for (final b in books) {
      total += (_fmt(b) == BookFormat.hard ? b.hard.selling : b.pdf.selling).toDouble();
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const LibrarianFace(size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(books.isEmpty ? 'The librarian\'s counter' : 'Let me check these out for you', style: t.titleLarge)),
          ]),
          const SizedBox(height: 8),
          if (books.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Your hands are empty. Pick books up from any shelf and bring them here – or ask me to find one for you.'))
          else ...[
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .45),
              child: ListView(shrinkWrap: true, children: [
                for (final b in books)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox(width: 40, height: 58, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
                    title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Wrap(spacing: 6, children: [
                      for (final f in BookFormat.values)
                        ChoiceChip(
                          label: Text('${f == BookFormat.hard ? 'Hard copy' : 'PDF'} · ${Money.pkr(f == BookFormat.hard ? b.hard.selling : b.pdf.selling)}'),
                          selected: _fmt(b) == f,
                          onSelected: _can(b, f) ? (_) => setState(() => _format[b.id] = f) : null,
                        ),
                    ]),
                    trailing: IconButton(tooltip: 'Put back', onPressed: () => ref.read(libraryBasketProvider.notifier).drop(b.id), icon: const Icon(Icons.close_rounded)),
                  ),
              ]),
            ),
            const Divider(),
            Row(children: [Text('Estimated total', style: t.titleMedium), const Spacer(), Text(Money.pkr(total), style: t.titleMedium)]),
            Text('Final price, delivery and any coupon are confirmed securely at checkout. Payments on this site run in sandbox (test) mode.', style: t.bodySmall),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || books.any((b) => !_can(b, _fmt(b))) ? null : () => _packAndPay(books),
              icon: const Icon(Icons.inventory_2_rounded),
              label: Text(_busy ? 'Packing…' : 'Pack my books & go to payment'),
            ),
          ],
        ]),
      ),
    );
  }
}

/// The librarian wraps the books: they drop into a parcel, the flaps close and tape seals it.
class _PackingAnimation extends StatefulWidget {
  const _PackingAnimation({required this.books, required this.hard, required this.storeName});
  final int books, hard;
  final String storeName;
  @override
  State<_PackingAnimation> createState() => _PackingAnimationState();
}

class _PackingAnimationState extends State<_PackingAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..forward();

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) Future.delayed(const Duration(milliseconds: 500), () => mounted ? Navigator.pop(context) : null);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce) _c.value = 1;
    return AlertDialog(
      title: Text(widget.hard > 0 ? 'Packing your books' : 'Preparing your digital copies'),
      content: SizedBox(
        width: 300,
        height: 240,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => CustomPaint(painter: _ParcelPainter(_c.value, widget.books, widget.storeName)),
        ),
      ),
    );
  }
}

class _ParcelPainter extends CustomPainter {
  _ParcelPainter(this.t, this.books, this.label);
  final double t;
  final int books;
  final String label;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..isAntiAlias = true;
    final cx = s.width / 2, base = s.height * .86;
    const bw = 170.0, bh = 92.0;
    final box = Rect.fromCenter(center: Offset(cx, base - bh / 2), width: bw, height: bh);
    // books dropping in (0 → .45)
    final n = math.min(books, 5);
    for (var i = 0; i < n; i++) {
      final start = i * .07, k = ((t - start) / .3).clamp(0.0, 1.0);
      final y = Curves.bounceOut.transform(k);
      final top = -60 + (base - bh + 8 - (-60)) * y - i * 10;
      final col = [const Color(0xFF7B1F2B), const Color(0xFF1F3A5F), const Color(0xFF243B2A), const Color(0xFF8A6A3B), const Color(0xFF6D2E46)][i];
      if (t < .5 || top < base - bh) c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx - 60 + i * 6, top, 120, 18), const Radius.circular(3)), p..color = col);
    }
    // box body
    c.drawRect(box, p..color = const Color(0xFFC79A5B));
    c.drawRect(box, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFF8A6235));
    // flaps closing (.45 → .75)
    final f = ((t - .45) / .3).clamp(0.0, 1.0);
    final ang = (1 - Curves.easeInOut.transform(f)) * 2.2;
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.translate(cx + side * bw / 2, box.top);
      c.rotate(side * -ang);
      c.drawRect(Rect.fromLTWH(side < 0 ? 0 : -bw / 2, -2, bw / 2, 26 * (1 - f * .9) + 3), p..color = const Color(0xFFB3874C));
      c.restore();
    }
    // tape (.75 → .92)
    final tp = ((t - .75) / .17).clamp(0.0, 1.0);
    if (tp > 0) c.drawRect(Rect.fromLTWH(box.left, box.top - 4, bw * tp, 10), p..color = const Color(0xFF5EEAD4).withValues(alpha: .9));
    // label + tick (.9 → 1)
    final lb = ((t - .88) / .12).clamp(0.0, 1.0);
    if (lb > 0) {
      final tpaint = TextPainter(text: TextSpan(text: 'BookVerse · $label', style: TextStyle(color: const Color(0xFF3E2A12).withValues(alpha: lb), fontSize: 12, fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout(maxWidth: bw - 16);
      tpaint.paint(c, Offset(cx - tpaint.width / 2, box.center.dy - 6));
      c.drawCircle(Offset(cx + bw / 2 + 18, box.top - 10), 14 * lb, p..color = Colors.green);
      final tick = Path()..moveTo(cx + bw / 2 + 11, box.top - 10)..lineTo(cx + bw / 2 + 16, box.top - 4)..lineTo(cx + bw / 2 + 26, box.top - 16);
      c.drawPath(tick, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white.withValues(alpha: lb));
    }
  }

  @override
  bool shouldRepaint(_ParcelPainter o) => o.t != t;
}
