import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/services/push_service.dart';
import 'core/services/firebase_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/theme/app_colors.dart';
import 'core/config/site_config.dart';
import 'core/config/texts.dart';
import 'core/config/env.dart';
import 'core/theme/active_theme.dart';
import 'core/theme/theme_background.dart';
import 'core/animations/ambient_3d.dart';
import 'core/animations/immersive.dart';
import 'core/widgets/key_nav.dart';
import 'core/animations/game_fx.dart';
import 'core/animations/space_fx.dart';
import 'core/services/web_head/web_head.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/splash/presentation/splash_screen.dart';

final connectivityProvider = StreamProvider<bool>(
  (ref) => Connectivity().onConnectivityChanged.map(
    (r) => !r.contains(ConnectivityResult.none) || r.isEmpty,
  ),
);

class BookVerseApp extends ConsumerWidget {
  const BookVerseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    ref.listen(currentUserProvider, (prev, next) {
      if (next != null && prev?.uid != next.uid) PushService.registerToken();
    });
    final online = ref.watch(connectivityProvider).value ?? true;
    final spec = ref.watch(activeThemeSpecProvider);
    final cfg = ref.watch(configProvider);
    final userMode = ref.watch(themeModeProvider);
    final seo = cfg.seo;
    applyWebHead(
      title: '${seo['title'] ?? ''}'.trim().isEmpty ? '${cfg.appName} – Smart Online Bookstore' : '${seo['title']}',
      description: seo['description'] as String?,
      keywords: seo['keywords'] as String?,
      favicon: cfg.faviconUrl,
      ogImage: seo['og_image'] as String?,
    );
    final isAdmin = ref.watch(isAdminProvider);
    // site-wide 3D space style (Admin → Themes → 3D Space); ?spaceHome= previews it in one tab
    // admin wording (CMS → Words & texts) and the brand name, used by bvT() everywhere
    textOverrides
      ..clear()
      ..addAll(cfg.texts);
    wordReplacements
      ..clear()
      ..addAll(cfg.words);
    currentAppName = cfg.appName;
    Env.liveUrl = cfg.domainUrl ?? Env.appUrl;
    final textsSig = Object.hashAll([cfg.appName, ...cfg.texts.entries.map((e) => '${e.key}=${e.value}'), ...cfg.words.entries.map((e) => '${e.key}=${e.value}')]);
    final variantId = Uri.base.queryParameters['spaceHome'] ?? cfg.spaceHome;
    spaceVariant.value = spaceVariantById(variantId) ?? spaceVariants.first;
    spaceStyle.value = spaceStyleFrom(variantId);
    final previewing = ref.watch(configPreviewProvider) != null;
    return MaterialApp.router(
      title: '${cfg.appName} – Smart Online Bookstore',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(spec),
      darkTheme: AppTheme.dark(spec),
      // Some themes are designed only for dark (Luxury, Neon, Cinematic…) or only for light.
      themeMode: switch (spec.forced) {
        Brightness.dark => ThemeMode.dark,
        Brightness.light => ThemeMode.light,
        null => userMode,
      },
      themeAnimationDuration:
          Duration.zero, // circular reveal handles the transition
      routerConfig: router,
      builder: (context, child) => LaunchSplash(child: ThemeRevealScope(
        child: ColoredBox(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBackground
              : AppColors.background,
          child: ThemeBackground(
            key: ValueKey('bg-${spec.id}'),
            spec: spec,
            child: Column(
              children: [
                // A new theme re-creates the page tree so every widget picks up the new palette.
                if (ref.watch(localThemePreviewProvider) != null)
                  Material(
                    color: AppColors.accent,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Row(children: [
                          const Icon(Icons.visibility_rounded, size: 18, color: Colors.black),
                          const SizedBox(width: 8),
                          Expanded(child: Text('Previewing theme "${spec.name}" – only you can see this', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600))),
                          TextButton(
                            onPressed: () {
                              ref.read(localThemePreviewProvider.notifier).set(null);
                              router.go('/admin/themes');
                            },
                            child: const Text('Exit preview', style: TextStyle(color: Colors.black)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                if (previewing)
                  Material(
                    color: AppColors.accent,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Row(children: [
                          const Icon(Icons.visibility_rounded, size: 18, color: Colors.black),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('Previewing unpublished CMS changes – only you can see this', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w600))),
                          TextButton(
                            onPressed: () {
                              ref.read(configPreviewProvider.notifier).set(null);
                              router.go('/admin/cms');
                            },
                            child: const Text('Exit preview', style: TextStyle(color: Colors.black)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: router.routerDelegate,
                    builder: (context, _) {
                      final path = router.routerDelegate.currentConfiguration.uri.path;
                      final authPage = const ['/login', '/register', '/verify-otp', '/forgot-password'].any(path.startsWith);
                      if (cfg.maintenanceOn && !isAdmin && !authPage) {
                        return MaintenanceView(message: cfg.maintenanceMessage, appName: cfg.appName, onAdminLogin: () => router.go('/login'));
                      }
                      // This outer Scaffold sits above every page, dialog and sheet, so messages
                      // ("Sign in first", errors…) are shown on top of them and never hidden behind.
                      final theme = Theme.of(context);
                      return Theme(
                        // on phones messages float above the bottom dock
                        data: MediaQuery.sizeOf(context).width < 900 ? theme.copyWith(snackBarTheme: theme.snackBarTheme.copyWith(insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96))) : theme,
                        child: Scaffold(
                        backgroundColor: Colors.transparent,
                        resizeToAvoidBottomInset: false,
                        primary: false,
                        body: GameFxLayer(
                        child: Stack(children: [
                        // living 3D particles & tumbling books behind every page
                        // Robot World paints its own sky – skip the ambient layer there to save GPU
                        if (cfg.feature('ambient_motion') && variantId != 'robot_world') Positioned.fill(child: ValueListenableBuilder<int>(valueListenable: immersive3d, builder: (_, n, _) => n > 0 ? const SizedBox() : const Ambient3D())),
                        Positioned.fill(child: KeyedSubtree(key: ValueKey('theme-$textsSig-${spec.id}-${spec.primary}-${spec.secondary}-${spec.accent}-${spec.radius}-${spec.displayFont}-${spec.bodyFont}'), child: KeyNav(child: child ?? const SizedBox()))),
                      ]),
                      ),
                      ));
                    },
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  child: online
                      ? const SizedBox(width: double.infinity)
                      : Material(
                          color: const Color(0xFF101828),
                          child: SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.wifi_off_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'No internet connection – showing cached content',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        ref.invalidate(connectivityProvider),
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      )),
    );
  }
}

/// Shown to visitors while Admin → CMS → Maintenance mode is on.
class MaintenanceView extends StatelessWidget {
  const MaintenanceView({super.key, required this.message, required this.appName, required this.onAdminLogin});
  final String message, appName;
  final VoidCallback onAdminLogin;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.construction_rounded, size: 72, color: AppColors.secondary),
            const SizedBox(height: 18),
            Text('$appName is under maintenance', style: t.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Text(message, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: AppColors.muted))),
            const SizedBox(height: 26),
            TextButton(onPressed: onAdminLogin, child: const Text('Administrator sign in')),
          ]),
        ),
      ),
    );
  }
}
