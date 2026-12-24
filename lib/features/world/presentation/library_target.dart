import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/site_config.dart';
import '../domain/bookstores.dart';

/// The one library experience the admin picked for readers (Admin → Community & reading).
/// Values: `store:<id>` (one of the ten walk-in libraries), 'realtime_station', 'realtime_dome',
/// 'panorama_station', 'panorama_dome'. Older 'classic' means the Oak & Ember library.
String libraryRoute(WidgetRef ref) {
  final mode = ref.read(configProvider).design['library_mode'] as String? ?? 'realtime_station';
  if (mode.startsWith('realtime_')) return '/universe/${mode.split('_').last}';
  if (mode.startsWith('panorama_')) return '/universe/${mode.split('_').last}?view=360';
  return '/universe/${libraryScene(mode.startsWith('store:') ? mode.substring(6) : 'oak_ember')}';
}
