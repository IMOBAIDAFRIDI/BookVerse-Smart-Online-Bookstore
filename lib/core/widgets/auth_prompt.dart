import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../services/firebase_providers.dart';
import '../theme/app_colors.dart';

/// Guests can browse freely; purchases, wishlist sync and library need an
/// account. Returns true when the user is (already) signed in.
Future<bool> requireSignIn(BuildContext context, WidgetRef ref, {String reason = 'continue'}) async {
  if (ref.read(isSignedInProvider)) return true;
  // also works from inside a dialog or sheet
  final from = GoRouter.of(context).routerDelegate.currentConfiguration.uri.toString();
  final router = GoRouter.of(context);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_open_rounded, size: 44, color: AppColors.secondary),
          const SizedBox(height: 12),
          Text(bvT('Sign in to $reason'), style: Theme.of(ctx).textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(bvT('Your cart, wishlist and digital library sync across all your devices.'), textAlign: TextAlign.center),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                router.push('/login?from=${Uri.encodeComponent(from)}');
              },
              child: Text(bvT('Sign in')),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                Navigator.pop(ctx);
                router.push('/register');
              },
              child: Text(bvT('Create an account')),
            ),
          ),
        ],
      ),
    ),
  );
  return false;
}
