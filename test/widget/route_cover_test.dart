import 'package:bookverse/core/router/route_cover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a dialog on the root navigator covers a page in a nested navigator', (t) async {
    late BuildContext page;
    await t.pumpWidget(MaterialApp(
      navigatorObservers: [RootRouteObserver()],
      home: Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (c) {
        page = c;
        return const Scaffold(body: Text('tab page'));
      })),
    ));
    await t.pumpAndSettle();
    expect(isRouteCovered(page), isFalse);
    final before = rootRouteTicks.value;
    showDialog<void>(context: page, builder: (c) => AlertDialog(actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Yes'))]));
    await t.pumpAndSettle();
    expect(ModalRoute.of(page)!.isCurrent, isTrue, reason: 'why isCurrent alone is not enough');
    expect(isRouteCovered(page), isTrue);
    expect(rootRouteTicks.value, greaterThan(before));
    await t.tap(find.text('Yes'));
    await t.pumpAndSettle();
    expect(isRouteCovered(page), isFalse);
  });
}
