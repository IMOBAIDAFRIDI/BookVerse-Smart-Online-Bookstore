import 'package:material_ui/material_ui.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../animations/immersive.dart';

/// For menus and buttons that float over page content. While a 3D library lies underneath (its
/// own web page), clicks would go through to it; this keeps them on the button.
class OverLibrary extends StatelessWidget {
  const OverLibrary({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: immersive3d,
        builder: (_, n, c) => PointerInterceptor(intercepting: n > 0, child: c!),
        child: child,
      );
}
