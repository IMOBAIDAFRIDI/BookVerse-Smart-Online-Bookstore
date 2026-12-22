import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../features/assistant/presentation/assistant_screen.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/auth_screens.dart';
import '../../features/cart/presentation/cart_screen.dart';
import '../../features/catalog/data/catalog_repository.dart';
import '../../features/catalog/presentation/book_details_screen.dart';
import '../../features/catalog/presentation/category_screens.dart';
import '../../features/checkout/presentation/checkout_screen.dart';
import '../../features/checkout/presentation/payment_screens.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/library/presentation/reader_screen.dart' deferred as reader;
import '../../features/library/presentation/free_reader_screen.dart' deferred as free_reader;
import '../../features/library/presentation/epub_reader_screen.dart' deferred as epub_reader;
import '../../features/world/presentation/bookstore_world.dart' deferred as stores;
import '../../features/world/presentation/universe_library_screen.dart' deferred as universe;
import '../widgets/deferred.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/orders/presentation/orders_screens.dart';
import '../../features/profile/presentation/profile_screens.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/shell/presentation/app_shell.dart';
import '../config/site_config.dart';
import '../web/splash.dart';
import 'route_cover.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/refunds/presentation/refund_screens.dart';
import '../../features/pages/presentation/site_pages.dart';
import '../../features/support/support_screens.dart';
import '../../features/wishlist/presentation/wishlist_screen.dart';
import '../../features/social/social_screens.dart';
import '../../features/admin/presentation/admin_router.dart';
import '../services/firebase_providers.dart';
import '../theme/theme_controller.dart';

/// Routes that need a signed-in user. Guests may browse everything else.
const _protected = ['/cart', '/checkout', '/payment', '/order-success', '/payment-failed', '/orders', '/reader', '/notifications', '/profile/', '/admin', '/refunds', '/support'];

class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Stream<User?> s) {
    _sub = s.listen((_) => notifyListeners());
  }
  late final StreamSubscription<User?> _sub;
  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(firebaseAuthProvider);
  final refresh = _AuthRefresh(auth.userChanges());
  ref.onDispose(refresh.dispose);

  SearchFilters filtersFrom(Uri u) => SearchFilters(
    query: u.queryParameters['q'],
    sort: u.queryParameters['sort'] ?? 'relevance',
    pdfOnly: u.queryParameters['pdf'] == '1',
    author: u.queryParameters['author'],
    category: u.queryParameters['category'],
  );

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [RootRouteObserver()],
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (loc == '/assistant' && !ref.read(configProvider).feature('assistant')) return '/home';
      if (loc == '/splash') return (ref.read(sharedPrefsProvider).getBool('onboarding_seen') ?? false) ? '/home' : '/onboarding';
      final signedIn = isVerified(auth.currentUser);
      if (!signedIn && _protected.any((p) => loc == p || loc.startsWith(p.endsWith('/') ? p : '$p/') || loc == p.replaceAll('/', ''))) {
        return '/login?from=${Uri.encodeComponent(state.uri.toString())}';
      }
      if (signedIn && (loc == '/login' || loc == '/register')) return state.uri.queryParameters['from'] ?? '/home';
      return null;
    },
    errorBuilder: (_, s) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text('Page not found: ${s.uri}')),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/login',
        builder: (_, s) => LoginScreen(from: s.uri.queryParameters['from']),
      ),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/verify-otp',
        builder: (_, s) => OtpScreen(
          email: s.uri.queryParameters['email'] ?? '',
          type: s.uri.queryParameters['type'] ?? 'signup',
          marketing: s.uri.queryParameters['marketing'] == 'true',
        ),
      ),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/reset-password', builder: (_, _) => const ResetPasswordScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (_, s) =>
                    SearchScreen(key: ValueKey(s.uri.toString()), initial: filtersFrom(s.uri), startVoice: s.uri.queryParameters['voice'] == '1'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/library', builder: (_, _) => const LibraryScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/wishlist', builder: (_, _) => const WishlistScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen())],
          ),
        ],
      ),
      GoRoute(
        path: '/book/:id',
        builder: (_, s) => BookDetailsScreen(bookId: s.pathParameters['id']!, heroTag: s.uri.queryParameters['hero']),
      ),
      GoRoute(path: '/categories', builder: (_, _) => const CategoriesScreen()),
      GoRoute(
        path: '/category/:slug',
        builder: (_, s) => CategoryScreen(slug: s.pathParameters['slug']!),
      ),
      GoRoute(path: '/scan', builder: (_, _) => const BarcodeScanScreen()),
      GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
      GoRoute(
        path: '/payment/:orderId',
        builder: (_, s) => PaymentScreen(
          orderId: s.pathParameters['orderId']!,
          paymentId: s.uri.queryParameters['pid'] ?? '',
          method: s.uri.queryParameters['method'] ?? 'sandbox',
        ),
      ),
      GoRoute(
        path: '/order-success/:orderId',
        builder: (_, s) => OrderSuccessScreen(orderId: s.pathParameters['orderId']!),
      ),
      GoRoute(
        path: '/payment-failed/:orderId',
        builder: (_, s) => PaymentFailedScreen(orderId: s.pathParameters['orderId']!),
      ),
      GoRoute(path: '/orders', builder: (_, _) => const OrdersScreen()),
      GoRoute(path: '/orders/:id/refund', builder: (_, s) => RefundRequestScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/refunds', builder: (_, _) => const MyRefundsScreen()),
      GoRoute(path: '/refund-policy', builder: (_, _) => const RefundPolicyScreen()),
      GoRoute(path: '/page/:id', builder: (_, s) => SitePageScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/faq', builder: (_, _) => const FaqScreen()),
      GoRoute(path: '/support', builder: (_, _) => const SupportScreen()),
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) => OrderDetailScreen(orderId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (_, s) => DeferredScreen(load: reader.loadLibrary, builder: () => reader.ReaderScreen(bookId: s.pathParameters['bookId']!, librarian: s.uri.queryParameters['lib'] == '1')),
      ),
      GoRoute(
        path: '/epub/:bookId',
        builder: (_, s) => DeferredScreen(load: epub_reader.loadLibrary, builder: () => epub_reader.EpubReaderScreen(bookId: s.pathParameters['bookId']!)),
      ),
      GoRoute(
        path: '/read-free/:bookId',
        builder: (_, s) => DeferredScreen(load: free_reader.loadLibrary, builder: () => free_reader.FreeReaderScreen(bookId: s.pathParameters['bookId']!, librarian: s.uri.queryParameters['lib'] == '1')),
      ),
      GoRoute(
        path: '/sample/:bookId',
        builder: (_, s) => DeferredScreen(load: reader.loadLibrary, builder: () => reader.ReaderScreen(bookId: s.pathParameters['bookId']!, sample: true, librarian: s.uri.queryParameters['lib'] == '1')),
      ),
      GoRoute(path: '/assistant', builder: (_, _) => const AssistantScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/help', builder: (_, _) => const HelpScreen()),
      GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfileScreen()),
      GoRoute(path: '/profile/addresses', builder: (_, _) => const AddressesScreen()),
      GoRoute(path: '/profile/security', builder: (_, _) => const SecurityScreen()),
      GoRoute(path: '/profile/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/profile/goals', builder: (_, _) => const GoalsScreen()),
      GoRoute(path: '/profile/achievements', builder: (_, _) => const AchievementsScreen()),
      GoRoute(path: '/profile/avatar', builder: (_, _) => const AvatarEditorScreen()),
      GoRoute(
        path: '/universe/:scene',
        builder: (_, s) => DeferredScreen(
          load: universe.loadLibrary,
          builder: () => universe.UniverseLibraryScreen(scene: s.pathParameters['scene'] == 'dome' ? 'dome' : 'station', panorama: s.uri.queryParameters['view'] == '360'),
        ),
      ),
      GoRoute(path: '/stores', builder: (_, _) => DeferredScreen(load: stores.loadLibrary, builder: () => stores.BookstoresScreen())),
      GoRoute(path: '/stores/:id', builder: (_, s) => DeferredScreen(load: stores.loadLibrary, builder: () => stores.BookstoreScreen(key: ValueKey(s.pathParameters['id']), id: s.pathParameters['id']!, guided: s.uri.queryParameters['guide'] == '1'))),
      GoRoute(path: '/friends', builder: (_, _) => const FriendsScreen()),
      GoRoute(path: '/chat/:uid', builder: (_, s) => ChatScreen(otherUid: s.pathParameters['uid']!)),
      GoRoute(path: '/clubs', builder: (_, _) => const ClubsScreen()),
      GoRoute(path: '/clubs/:id', builder: (_, s) => ClubScreen(id: s.pathParameters['id']!)),
      ...adminRoutes,
    ],
  );
  _adminLanding(ref, router);
  return router;
});


/// The store owner's Gmail is the single administrator (see claimOwnerAdmin on the server).
const ownerAdminEmail = 'bookverse.co.pk@gmail.com';

/// Admins land on the dashboard right after signing in (once per sign-in), and the owner's
/// account asks the server to make it the administrator the first time it signs in.
void _adminLanding(Ref ref, GoRouter router) {
  // Theme device previews (iframes in the admin) must show the storefront, not the console.
  final preview = Uri.base.queryParameters.containsKey('previewTheme');
  var landed = false;
  var claimed = false;
  ref.listen<User?>(currentUserProvider, (_, user) {
    if (user == null) {
      landed = false;
      claimed = false;
    }
  });
  ref.listen<AsyncValue<Set<String>>>(rolesProvider, (_, next) {
    final roles = next.value;
    final user = ref.read(currentUserProvider);
    if (user == null) rememberAdmin(false);
    if (roles == null || user == null) return;
    final admin = roles.contains('admin') || roles.contains('super_admin');
    rememberAdmin(admin && !preview);
    if (!admin && !claimed && user.emailVerified && user.email?.toLowerCase() == ownerAdminEmail) {
      claimed = true;
      ref.read(functionsProvider).httpsCallable('claimOwnerAdmin').call<dynamic>().ignore();
    }
    if (admin && !landed && !preview) {
      landed = true;
      final loc = router.routerDelegate.currentConfiguration.uri.path;
      const entry = {'/', '/home', '/splash', '/login', '/register', '/onboarding', '/verify-otp'};
      if (entry.contains(loc)) router.go('/admin');
    }
  }, fireImmediately: true);
}
