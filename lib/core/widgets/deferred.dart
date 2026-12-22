import 'package:material_ui/material_ui.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:bookverse/core/web/splash.dart';

/// Shows [builder]'s widget once a deferred library has been downloaded.
///
/// Heavy, rarely used screens (admin console, PDF reader) live in separate
/// JavaScript parts on the web, so the first page load only downloads what
/// the storefront needs. On Android/iOS `loadLibrary()` completes instantly.
class DeferredScreen extends StatefulWidget {
  const DeferredScreen({super.key, required this.load, required this.builder});

  final Future<void> Function() load;
  final Widget Function() builder;

  @override
  State<DeferredScreen> createState() => _DeferredScreenState();
}

class _DeferredScreenState extends State<DeferredScreen> {
  static final Map<Object, Future<void>> _cache = {};
  static final Set<Object> _loaded = {};
  // decided once: switching later would change the widget tree and throw away the screen's state
  // (scroll position, a seat in the library…) as soon as another page is opened above it
  late final bool _direct = _loaded.contains(widget.load);
  late Future<void> _future = _start();

  Future<void> _start() => _cache.putIfAbsent(widget.load, () => widget.load().then((_) => _loaded.add(widget.load)));

  @override
  Widget build(BuildContext context) {
    if (_direct) return widget.builder();
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.done && !snap.hasError) return widget.builder();
        if (snap.hasError) {
          // most often a new version was deployed while this tab was open: load it once
          if (reloadOnce('deferred')) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off_rounded, size: 40),
                  const SizedBox(height: 12),
                  Text(bvT('Could not load this page. Check your connection.')),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() {
                      _cache.remove(widget.load);
                      _future = _start();
                    }),
                    child: Text(bvT('Retry')),
                  ),
                ],
              ),
            ),
          );
        }
        return const Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}
