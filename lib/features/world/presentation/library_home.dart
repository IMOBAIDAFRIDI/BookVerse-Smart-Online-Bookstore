import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/animations/immersive.dart';
import '../../../core/config/site_config.dart';
import '../../../core/config/texts.dart';
import '../../home/presentation/home_screen.dart' show classicHomeProvider;
import 'bookstore_world.dart';
import 'universe_library_screen.dart';

/// Home page when the admin chose "Library" (Admin → Libraries → Home page shows).
/// Shows the one library the admin picked, with a Classic view button.
class LibraryHome extends ConsumerStatefulWidget {
  const LibraryHome({super.key});
  @override
  ConsumerState<LibraryHome> createState() => _LibraryHomeState();
}

class _LibraryHomeState extends ConsumerState<LibraryHome> {
  // first visit (no saved settings yet): wait briefly for the admin's library choice instead of
  // flashing a default library; the site splash keeps covering the page meanwhile
  bool _gaveUp = false;
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 5), () { if (mounted) setState(() => _gaveUp = true); });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(configProvider).design;
    if (!_gaveUp && d['library_mode'] == null && d['home_experience'] == null) return const ColoredBox(color: Color(0xFF05060F));
    var mode = ref.watch(configProvider).design['library_mode'] as String? ?? 'realtime_station';
    if (mode == 'classic') mode = 'store:oak_ember';
    final Widget library = mode.startsWith('realtime_') || mode.startsWith('panorama_')
        ? UniverseLibraryScreen(key: ValueKey(mode), scene: mode.split('_').last == 'dome' ? 'dome' : 'station', panorama: mode.startsWith('panorama_'), asHome: true)
        : BookstoreScreen(key: ValueKey(mode), id: mode.startsWith('store:') ? mode.substring(6) : 'oak_ember', guided: false, asHome: true);
    return Stack(fit: StackFit.expand, children: [
      library,
      Positioned(
        left: 12,
        bottom: 12,
        child: SafeArea(
          // keeps the click on this button instead of the 3D page underneath (web)
          child: ValueListenableBuilder(valueListenable: libraryPcOpen, builder: (_, pc, child) => pc ? const SizedBox.shrink() : child!, child: PointerInterceptor(child: FilledButton.tonalIcon(
            onPressed: () => ref.read(classicHomeProvider.notifier).set(true),
            icon: const Icon(Icons.grid_view_rounded),
            label: Text(bvT('Classic view')),
          ))),
        ),
      ),
    ]);
  }
}
