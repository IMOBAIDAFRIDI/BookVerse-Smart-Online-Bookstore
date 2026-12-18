import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/widgets/common.dart';
import '../../cart/data/cart_repository.dart';
import '../../search/presentation/search_screen.dart';
import '../data/wishlist_repository.dart';
import '../../../core/animations/motion.dart';

class WishlistScreen extends ConsumerWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isSignedInProvider)) {
      return Scaffold(
        appBar: AppBar(title: SpaceText(bvT('Wishlist'))),
        body: EmptyState(
          icon: Icons.favorite_border_rounded,
          title: bvT('Save books you love'),
          message: bvT('Sign in to keep a wishlist that syncs everywhere and get price-drop alerts.'),
          actionLabel: bvT('Sign in'),
          onAction: () => context.push('/login?from=/wishlist'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: SpaceText(bvT('Wishlist'))),
      body: ref
          .watch(wishlistProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(
              error: e,
              onRetry: () => ref.invalidate(wishlistProvider),
            ),
            data: (books) => books.isEmpty
                ? EmptyState(
                    icon: Icons.favorite_border_rounded,
                    title: bvT('Your wishlist is empty'),
                    message: bvT("Tap the heart on any book and we'll tell you when its price drops."),
                    actionLabel: bvT('Discover books'),
                    onAction: () => context.go('/home'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                    itemCount: books.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => Entrance3D(
                      index: i,
                      axis: Axis.vertical,
                      child: Builder(
                        builder: (context) {
                          final b = books[i];
                          return Dismissible(
                            key: ValueKey(b.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 24),
                              decoration: BoxDecoration(
                                color: Colors.red.shade400,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(
                                Icons.delete_rounded,
                                color: Colors.white,
                              ),
                            ),
                            onDismissed: (_) =>
                                ref.read(wishlistProvider.notifier).toggle(b),
                            child: BookListTile(
                              book: b,
                              trailing: IconButton(
                                tooltip: bvT('Move to cart'),
                                icon: const Icon(
                                  Icons.add_shopping_cart_rounded,
                                ),
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(cartProvider.notifier)
                                        .add(
                                          b.id,
                                          b.inStock
                                              ? BookFormat.hard
                                              : BookFormat.pdf,
                                        );
                                    await ref
                                        .read(wishlistProvider.notifier)
                                        .toggle(b);
                                    if (context.mounted) {
                                      showAppSnack(context, 'Moved to cart');
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppSnack(
                                        context,
                                        AppException.from(e).message,
                                        error: true,
                                      );
                                    }
                                  }
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
          ),
    );
  }
}
