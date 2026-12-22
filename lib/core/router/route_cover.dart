import 'package:material_ui/material_ui.dart';

/// Ticks whenever a page, dialog, sheet or menu opens or closes on the root navigator.
final rootRouteTicks = ValueNotifier<int>(0);

/// Registered on the root navigator (app_router.dart).
class RootRouteObserver extends NavigatorObserver {
  void _tick() => WidgetsBinding.instance.addPostFrameCallback((_) => rootRouteTicks.value++);
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _tick();
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _tick();
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _tick();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _tick();
}

/// True when anything lies on top of the route containing [context] – in its own navigator or in
/// any navigator around it. `ModalRoute.isCurrent` alone misses the second case: dialogs open on
/// the root navigator, above a tab page (like Home) that is still "current" in its own one.
/// Listen to [rootRouteTicks] to know when to ask again.
bool isRouteCovered(BuildContext context) {
  BuildContext? at = context;
  while (at != null) {
    final route = ModalRoute.of(at);
    if (route == null) return false;
    if (!route.isCurrent) return true;
    at = route.navigator?.context;
  }
  return false;
}
