import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/deferred.dart';
import 'admin_bundle.dart' deferred as admin;

Widget _lazy(Widget Function() build) => DeferredScreen(load: admin.loadLibrary, builder: build);

/// Flutter Web admin console: open `https://your-host/admin`.
final List<RouteBase> adminRoutes = [
  ShellRoute(
    builder: (_, state, child) => _lazy(() => admin.AdminShell(location: state.matchedLocation, child: child)),
    routes: [
      GoRoute(
        path: '/admin',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminDashboardScreen()))),
      GoRoute(
        path: '/admin/books',
        pageBuilder: (_, s) => NoTransitionPage(child: _lazy(() => admin.AdminBooksScreen(key: ValueKey(s.uri.toString()), filter: s.uri.queryParameters['filter'] ?? 'all'))),
      ),
      GoRoute(
        path: '/admin/books/new',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminBookEditor()))),
      GoRoute(
        path: '/admin/books/:id',
        pageBuilder: (_, s) => NoTransitionPage(child: _lazy(() => admin.AdminBookEditor(key: ValueKey(s.pathParameters['id']), bookId: s.pathParameters['id']))),
      ),
      GoRoute(
        path: '/admin/categories',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminCategoriesScreen()))),
      GoRoute(
        path: '/admin/orders',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminOrdersScreen()))),
      GoRoute(
        path: '/admin/orders/:id',
        pageBuilder: (_, s) => NoTransitionPage(child: _lazy(() => admin.AdminOrderDetail(orderId: s.pathParameters['id']!)))),
      GoRoute(
        path: '/admin/payments',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminPaymentsScreen()))),
      GoRoute(
        path: '/admin/refunds',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminRefundsScreen()))),
      GoRoute(
        path: '/admin/pdf-access',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminPdfAccessScreen()))),
      GoRoute(
        path: '/admin/customers',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminCustomersScreen()))),
      GoRoute(
        path: '/admin/coupons',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminCouponsScreen()))),
      GoRoute(
        path: '/admin/promotions',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminPromotionsScreen()))),
      GoRoute(
        path: '/admin/reviews',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminReviewsScreen()))),
      GoRoute(
        path: '/admin/emails',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminEmailsScreen()))),
      GoRoute(
        path: '/admin/push',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminPushScreen()))),
      GoRoute(
        path: '/admin/complaints',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminComplaintsScreen()))),
      GoRoute(
        path: '/admin/cms',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminCmsScreen()))),
      GoRoute(
        path: '/admin/domain',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminDomainScreen()))),
      GoRoute(
        path: '/admin/space',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminSpaceScreen()))),
      GoRoute(
        path: '/admin/libraries',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminLibrariesScreen()))),
      GoRoute(
        path: '/admin/community',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminCommunityScreen()))),
      GoRoute(
        path: '/admin/themes',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminThemesScreen()))),
      GoRoute(
        path: '/admin/settings',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminSettingsScreen()))),
      GoRoute(
        path: '/admin/audit',
        pageBuilder: (_, _) => NoTransitionPage(child: _lazy(() => admin.AdminAuditScreen()))),
    ],
  ),
];
