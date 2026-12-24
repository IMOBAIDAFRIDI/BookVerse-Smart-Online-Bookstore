import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/data/auth_repository.dart' show isAdminProvider;
import '../domain/bookstores.dart';
import 'library_target.dart';

/// Every library side by side (/stores). Only admins see it; readers go to the one the admin chose.
class BookstoresScreen extends ConsumerWidget {
  const BookstoresScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isAdminProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.replace(libraryRoute(ref));
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final t = Theme.of(context).textTheme;
    final all = [('station', libraryName('station'), 'A space station with a galaxy window.'), ('dome', libraryName('dome'), 'A glass dome under the stars.'), for (final b in bookstores) (b.id, b.name, b.tagline)];
    return Scaffold(
      appBar: AppBar(
        title: const Text('3D Bookstores'),
        actions: [
          TextButton.icon(onPressed: () => context.push('/universe/station?view=360'), icon: const Icon(Icons.panorama_photosphere_rounded), label: const Text('Station 360°')),
          TextButton.icon(onPressed: () => context.push('/universe/dome?view=360'), icon: const Icon(Icons.panorama_photosphere_select_rounded), label: const Text('Dome 360°')),
        ],
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 380, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 1.25),
        itemCount: all.length,
        itemBuilder: (context, i) {
          final (id, name, tagline) = all[i];
          return Semantics(
            button: true,
            label: '$name. $tagline',
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push('/universe/$id'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: Image.asset(libraryPicture(id), fit: BoxFit.cover, excludeFromSemantics: true)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(tagline, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                    ]),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}
