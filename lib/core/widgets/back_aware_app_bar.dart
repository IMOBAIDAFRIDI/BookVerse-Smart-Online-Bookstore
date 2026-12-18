import '../animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// An [AppBar] that always has a way back.
///
/// When a page is opened straight from a link or after a browser refresh,
/// there is no page underneath it to pop, so a normal AppBar shows no back
/// arrow and the user is stuck. This one then shows a back arrow that goes to
/// [fallback] instead.
class BackAwareAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BackAwareAppBar({super.key, this.title, this.actions, this.fallback = '/home'});

  final Widget? title;
  final List<Widget>? actions;
  final String fallback;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return AppBar(
      // page titles arrive in the admin-chosen 3D space style
      title: title is Text && (title as Text).data != null ? SpaceText((title as Text).data!, style: (title as Text).style) : title,
      actions: actions,
      leading: canPop ? null : IconButton(tooltip: bvT('Back'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.go(fallback)),
    );
  }
}

/// For custom AppBars: a back arrow to [fallback] when there is nothing to pop.
Widget? backFallbackLeading(BuildContext context, String fallback) => Navigator.of(context).canPop()
    ? null
    : IconButton(tooltip: bvT('Back'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.go(fallback));
