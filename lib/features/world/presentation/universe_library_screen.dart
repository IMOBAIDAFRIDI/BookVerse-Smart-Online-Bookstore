import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/router/route_cover.dart';
import '../../../core/web/splash.dart';
import '../../../core/widgets/key_nav.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/animations/immersive.dart';
import '../../../core/config/site_config.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/widgets/book_cover.dart';
import '../../auth/data/auth_repository.dart' show isAdminProvider;
import '../../social/avatar.dart';
import '../../social/social_screens.dart' show myProfileProvider;
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../home/presentation/librarian_flow.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/reading_companion.dart' show LibrarianFace, ambienceProvider, librariansAreRobots;
import '../../library/presentation/reading_scenes.dart';
import '../../shell/presentation/app_shell.dart' show LibraryMenu;
import '../domain/bookstores.dart';
import 'embed/universe_view.dart';
import 'library_counter.dart';

/// The real-time (three.js) and 360° Universe libraries. The 3D page reports taps on shelves,
/// chairs and the librarian; this screen does the reading / picking-up / counter flows.
class UniverseLibraryScreen extends ConsumerStatefulWidget {
  const UniverseLibraryScreen({super.key, required this.scene, required this.panorama, this.asHome = false});
  /// Shown as the home page (no back button).
  final bool asHome;
  /// 'station', 'dome' or a bookstore id (see bookstores.dart)
  final String scene;
  final bool panorama;
  @override
  ConsumerState<UniverseLibraryScreen> createState() => _UniverseLibraryState();
}

class _UniverseLibraryState extends ConsumerState<UniverseLibraryScreen> {
  String get _name => libraryName(widget.scene);
  void Function(Map<String, dynamic>)? _send;
  Completer<void>? _waitFetch, _waitDesk;
  StreamSubscription? _presence;
  static final String _device = (math.Random().nextInt(1 << 30) + (1 << 30)).toRadixString(36);
  String get _presenceScene => 'library-${widget.scene}';

  // saved here so dispose() never touches ref (unsafe after unmount)
  late final _fs = ref.read(firestoreProvider);
  late final String? _uid = ref.read(currentUserProvider)?.uid;

  @override
  void initState() {
    super.initState();
    _fs;
    _uid;
    _amb;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _counted = true;
      rootRouteTicks.addListener(_routesChanged);
      immersive3d.value++;
    });
    // other readers in this library (same presence system as the 3D world; signed-in readers only)
    final u = ref.read(currentUserProvider);
    if (u != null && !widget.panorama) {
      _presence = ref.read(firestoreProvider).collection('worldPresence').where('scene', isEqualTo: _presenceScene).limit(25).snapshots().listen((snap) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final peers = [
          for (final d in snap.docs)
            if (!d.id.startsWith('${u.uid}_') && ((now - ((d.data()['t'] as num?)?.toInt() ?? 0)).abs() < 10 * 60 * 1000))
              {'id': d.id, 'x': d.data()['x'], 'z': d.data()['z'], 'color': d.data()['color'], 'name': d.data()['name']},
        ];
        _send?.call({'bvPeers': peers});
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    if (_counted && _onScreen) Future.microtask(() => immersive3d.value--);
    if (libraryPcOpen.value) Future.microtask(() => libraryPcOpen.value = false);
    rootRouteTicks.removeListener(_routesChanged);
    _presence?.cancel();
    if (_env != null) _amb.stop();
    if (_uid != null && !widget.panorama) _fs.doc('worldPresence/${_uid}_$_device').delete().catchError((_) {});
    super.dispose();
  }

  void _publish(num x, num z) {
    final u = ref.read(currentUserProvider);
    if (u == null) return;
    final name = (u.displayName ?? 'Reader').split(' ').first.replaceAll(RegExp(r'[^A-Za-z0-9 ]'), '');
    ref.read(firestoreProvider).doc('worldPresence/${u.uid}_$_device').set({
      'x': x.toDouble().clamp(-59.0, 59.0), 'z': z.toDouble().clamp(-59.0, 59.0), 'scene': _presenceScene,
      'color': _colorIndex, 'emoji': 0, 't': DateTime.now().millisecondsSinceEpoch,
      'name': (name.isEmpty ? 'Reader' : name).substring(0, math.min(14, name.isEmpty ? 6 : name.length)),
    }).catchError((_) {});
  }

  /// The person who represents this reader, following their avatar (hijab, kurta, hair…).
  String get _person {
    final a = AvatarSpec.fromMap(ref.read(myProfileProvider).value?['avatar'] as Map?);
    if (a.hair == 'hijab') return 'hijab';
    if (a.hair == 'long' || a.hair == 'bun') return 'woman';
    if (a.outfit == 'kurta') return 'kurta';
    if (a.outfit == 'suit') return 'man_b';
    return 'man_a';
  }

  /// Shown in the Start menu of a library computer; it never leaves this device.
  String? get _firstName {
    final n = (ref.read(currentUserProvider)?.displayName ?? '').trim().split(' ').first;
    return n.isEmpty ? null : n;
  }

  int get _colorIndex {
    final c = AvatarSpec.fromMap(ref.read(myProfileProvider).value?['avatar'] as Map?).color;
    final i = AvatarSpec.options['color']!.indexOf(c);
    return i < 0 ? 0 : i % 8;
  }

  /// The librarian robot walks to the right shelf, takes the book and brings it to the reader.
  Future<void> _fetchThen(Book b, Future<void> Function() then) async {
    final shelves = _shelves(ref.read(allBooksProvider).value ?? const []);
    final idx = shelves.indexWhere((sh) => sh.$2.any((x) => x.id == b.id));
    if (_send == null || widget.panorama) return then();
    _waitFetch = Completer<void>();
    _send!({'bvFetch': idx < 0 ? 0 : idx, 'of': shelves.length, 'color': '#7b1f2b'});
    await _waitFetch!.future.timeout(const Duration(seconds: 70), onTimeout: () {});
    _waitFetch = null;
    if (mounted) await then();
  }

  List<(String, List<Book>)> _shelves(List<Book> all) {
    final byCat = <String, List<Book>>{};
    for (final b in all) {
      byCat.putIfAbsent(b.categories.isEmpty ? 'More books' : b.categories.first, () => []).add(b);
    }
    return (byCat.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length))).map((e) => (e.key, e.value)).toList();
  }

  /// Straight from a shelf: no questions, just open what the reader may read.
  Future<void> _readOrBuy(Book b) async {
    final v = (book: b, scene: _env, buy: false);
    if (await openLibraryBook(context, ref, v, storeName: _name)) _afterReading(b);
  }

  Book? _lastRead;
  /// The book was closed: if the reader is still seated, the librarian comes back to the table.
  void _afterReading(Book b) {
    if (!mounted || widget.panorama) return;
    _lastRead = b;
    _send?.call({'bvAttend': true});
  }

  ReadingScene? _env; // environment chosen in this visit (changes the 3D library itself)
  late final _amb = ref.read(ambienceProvider);
  bool _serving = false, _counted = false;

  /// The five steps at the reader's table (or at the desk).
  Future<void> _serve({Alignment side = Alignment.centerRight, bool askWelcome = true, bool askScene = true}) async {
    if (_serving) return;
    _serving = true;
    var read = false;
    Book? chosen;
    try {
      final v = await runLibraryService(
        context,
        ref,
        storeName: _name,
        dialogSide: side,
        askWelcome: askWelcome,
        askScene: askScene,
        onSay: (l) => _send?.call({'bvSay': l}),
        onScene: (sc) {
          _env = sc;
          _send?.call({'bvEnv': sc.id});
          _amb.play(sc);
        },
      );
      if (!mounted) return;
      if (v == null) {
        _send?.call({'bvHome': true});
        return;
      }
      chosen = v.book;
      final visit = (book: v.book, scene: v.scene ?? _env, buy: v.buy);
      await _fetchThen(v.book, () async {
        _serving = false; // the book is on the table; the reader may stay in it as long as they like
        read = await openLibraryBook(context, ref, visit, storeName: _name, dialogSide: side);
      });
    } finally {
      _serving = false;
    }
    if (read) _afterReading(chosen);
  }

  /// Step 10: back at the table after reading.
  Future<void> _again(Alignment side) async {
    final b = _lastRead;
    if (b == null) return _serve(side: side);
    final c = await askAfterReading(context, ref, b, dialogSide: side);
    if (!mounted) return;
    switch (c) {
      case 'again':
        await _serve(side: side, askWelcome: false, askScene: false);
      case 'scene':
        await _serve(side: side, askWelcome: false);
      case 'buy':
        ref.read(libraryBasketProvider.notifier).pick(b);
        await _desk();
      default:
        _send?.call({'bvHome': true, 'bvBack': true});
    }
  }

  bool get _covered => isRouteCovered(context);
  void _routesChanged() {
    if (mounted && _alive) setState(() {});
  }


  /// Tells the 3D page how much of its bottom edge is under our "Classic view" button, so its buttons
  /// ("Stand up", "Call the librarian") stay visible above it.
  double? _sentInset;
  void _sendInset() {
    if (!mounted) return;
    final m = MediaQuery.of(context);
    final v = (m.padding.bottom + (widget.asHome && m.size.width < 900 ? 56 : 0)).roundToDouble();
    if (v == _sentInset || _send == null) return;
    _sentInset = v;
    _send!({'bvInset': v});
  }

  bool _onScreen = true;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendInset());
    MediaQuery.of(context); // called again when the window or the menu changes size
    final on = TickerMode.valuesOf(context).enabled;
    if (on == _onScreen) return;
    _onScreen = on;
    if (_counted) Future.microtask(() => immersive3d.value += on ? 1 : -1); // backgrounds run again on the page above
  }

  bool _alive = true;
  @override
  void deactivate() {
    _alive = false;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _alive = true;
  }

  void _onMessage(Map<String, dynamic> m) {
    if (!mounted || !_alive) return;
    if (m['key'] == true) KeyNav.active.value = true; // the dialog that follows starts on its first choice
    final t = m['type'];
    if ((t == 'shelf' || t == 'sit' || t == 'librarian') && _covered) return;
    switch (t) {
      case 'ready':
        releaseSplash();
        _sentInset = null;
        _sendInset();
      case 'menu':
        if (!_covered && widget.asHome) LibraryMenu.menuKey.currentState?.showButtonMenu();
      case 'pc':
        // a library computer fills the screen: our own buttons step aside, the catalogue is handed over
        final on = m['on'] == true;
        libraryPcOpen.value = on;
        if (!on) return;
        final pad = MediaQuery.of(context).padding;
        _send?.call({'bvPc': {'full': true, 'open': true, 'sample': '$functionsBaseUrl/pdfFile?sample=', 'top': pad.top, 'bottom': pad.bottom, 'user': ?_firstName}});
        ref.read(allBooksProvider.future).then((all) {
          if (!mounted) return;
          _send?.call({'bvPc': {'books': [for (final b in all) {'i': b.id, 't': b.title, 'a': b.authorLine, 'c': b.categories.join(', '), if (b.freeRead) 'f': 1, if (b.hasSample) 's': 1, if (b.coverUrl != null) 'u': b.coverUrl}]}});
        }).catchError((_) {});
      case 'pcGo':
        // only these pages can be opened from a library computer
        final path = '${m['path']}';
        if (_covered) return;
        if (path == '/library' || path == '/search') {
          context.go(path);
        } else if (path == '/assistant' || RegExp(r'^/(book|sample)/[A-Za-z0-9_-]+$').hasMatch(path)) {
          context.push(path);
        }
      case 'pcOpen':
        // the browser of a library computer, inside the Android app: websites open in the reader's own browser
        final u = Uri.tryParse('${m['url']}');
        if (libraryPcOpen.value && u != null && u.scheme == 'https' && u.host.isNotEmpty) unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
      case 'pos':
        _publish(m['x'] as num, m['z'] as num);
      case 'fetched':
        if (_waitFetch?.isCompleted == false) _waitFetch!.complete();
      case 'atDesk':
        if (_waitDesk?.isCompleted == false) _waitDesk!.complete();
      case 'shelf':
        ref.read(allBooksProvider.future).then((all) {
          final shelves = _shelves(all);
          if (shelves.isEmpty || !mounted || _covered) return;
          _openShelf(shelves[((m['index'] as num?)?.toInt() ?? 0) % shelves.length], seated: m['seated'] == true);
        });
      case 'librarian':
        _desk();
      case 'sit':
        // the librarian is standing at the reader's table: talk on the free side of the screen
        final side = m['side'] == 'right' ? Alignment.centerLeft : Alignment.centerRight;
        _serving = false;
        m['again'] == true ? _again(side) : _serve(side: side);
    }
  }

  Future<void> _desk() async {
    if (ref.read(libraryBasketProvider).isNotEmpty) {
      // the librarian goes back behind the counter to pack the reader's books
      if (_send != null && !widget.panorama) {
        _waitDesk = Completer<void>();
        _send!({'bvPack': true});
        await _waitDesk!.future.timeout(const Duration(seconds: 30), onTimeout: () {});
      }
      if (mounted) await showLibrarianCounter(context, ref, storeName: _name);
      return;
    }
    await _serve();
  }

  /// [seated]: the reader is at a table, so the librarian fetches whatever they pick.
  void _openShelf((String, List<Book>) st, {bool seated = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        builder: (ctx, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
          Text('${st.$1} shelf', style: Theme.of(ctx).textTheme.titleLarge),
          Text(seated ? 'Stay seated – choose a book and the librarian brings it to your table.' : '$_name · ${st.$2.length} books', style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final b in st.$2.take(60))
            Builder(builder: (_) {
              final owns = ref.read(ownsPdfProvider(b.id));
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(width: 40, height: 58, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
                title: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(b.freeRead ? '${b.authorLine} · free to read here' : b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: seated ? () => _bring(ctx, b) : null,
                trailing: seated
                    ? FilledButton.tonalIcon(onPressed: () => _bring(ctx, b), icon: const Icon(Icons.room_service_rounded, size: 18), label: const Text('Bring it to me'))
                    : Wrap(spacing: 4, children: [
                  if (owns || b.freeRead)
                    FilledButton.tonal(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _readOrBuy(b);
                      },
                      child: Text(owns ? 'Read' : 'Read free'),
                    ),
                  if (!owns)
                    TextButton.icon(
                      onPressed: () {
                        ref.read(libraryBasketProvider.notifier).pick(b);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('You picked up "${b.title}". Take it to the librarian to buy.')));
                      },
                      icon: const Icon(Icons.back_hand_rounded),
                      label: const Text('Pick up'),
                    ),
                ]),
              );
            }),
        ]),
      ),
    );
  }

  void _bring(BuildContext sheet, Book b) {
    Navigator.pop(sheet);
    _fetchThen(b, () => _readOrBuy(b));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(allBooksProvider); // shelves are stocked from the catalogue – keep it loaded
    final basket = ref.watch(libraryBasketProvider);
    final path = '/universe/index.html?scene=${widget.scene}${widget.panorama ? '&mode=pano' : ''}&color=$_colorIndex&me=$_person&people=${ref.watch(configProvider).design['library_people'] == 'robot' ? 'robot' : 'human'}${ref.watch(isAdminProvider) ? '&admin=1' : ''}';
    return Scaffold(
      backgroundColor: const Color(0xFF02030A),
      body: ValueListenableBuilder(valueListenable: libraryPcOpen, builder: (context, pcOpen, _) => Stack(fit: StackFit.expand, children: [
        UniverseView(path: path, onMessage: _onMessage, onReady: (send) => _send = send, interactive: !_covered),
        if (!pcOpen) Positioned(
          top: 0,
          left: 0,
          child: SafeArea(
            child: PointerInterceptor(child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!widget.asHome) ...[IconButton.filledTonal(tooltip: 'Leave', onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back_rounded)), const SizedBox(width: 8)],
                IconButton.filledTonal(tooltip: 'Ask the librarian', onPressed: _desk, icon: librariansAreRobots(ref) ? const Icon(Icons.smart_toy_rounded) : const LibrarianFace(size: 28)),
              ]),
            )),
          ),
        ),
        if (basket.isNotEmpty && !pcOpen)
          Positioned(
            top: 112,
            left: 10,
            child: SafeArea(
              child: PointerInterceptor(child: FilledButton.icon(
                onPressed: () => showLibrarianCounter(context, ref, storeName: _name),
                icon: const Icon(Icons.menu_book_rounded),
                label: Text('${basket.length} in hand · take to librarian'),
              )),
            ),
          ),
      ])),
    );
  }
}
