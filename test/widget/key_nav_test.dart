import 'package:bookverse/core/widgets/key_nav.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('arrows and Enter choose in a dialog', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, builder: (_, c) => KeyNav(child: c!), home: const Scaffold(body: Text('page'))));
    KeyNav.active.value = true; // the 3D library reported a key press
    String? got;
    showDialog<String>(
      context: nav.currentContext!,
      builder: (c) => AlertDialog(content: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final o in ['read', 'buy', 'look']) OutlinedButton(onPressed: () => Navigator.pop(c, o), child: Text(o)),
      ])),
    ).then((v) => got = v);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 50));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump(const Duration(milliseconds: 50));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 500));
    expect(got, 'buy', reason: 'starts on the first choice, down goes to the second');
  });

  testWidgets('Enter alone takes the first choice; new content starts on its first choice too', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, builder: (_, c) => KeyNav(child: c!), home: const Scaffold(body: Text('page'))));
    KeyNav.active.value = true;
    final log = <String>[];
    var stage = 1;
    showDialog<void>(
      context: nav.currentContext!,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(content: stage == 1
            ? TextButton(key: const ValueKey('a'), onPressed: () { log.add('category'); set(() => stage = 2); }, child: const Text('category'))
            : Column(mainAxisSize: MainAxisSize.min, children: [ListTile(key: const ValueKey('b'), title: const Text('book'), onTap: () => log.add('book'))])),
      ),
    );
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 2; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(log, ['category', 'book']);
  });

  testWidgets('rows of chips: down and right go where the eye expects', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, builder: (_, c) => KeyNav(child: c!), home: const Scaffold(body: Text('page'))));
    KeyNav.active.value = true;
    final log = <String>[];
    Widget chip(String s) => ActionChip(label: SizedBox(width: 70, child: Text(s)), onPressed: () => log.add(s));
    showDialog<void>(
      context: nav.currentContext!,
      builder: (c) => AlertDialog(content: SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        chip('top'),
        SizedBox(height: 120, child: SingleChildScrollView(child: Wrap(children: [for (final x in ['a', 'b', 'c', 'd', 'e', 'f']) chip(x)]))),
      ]))),
    );
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 50));
    for (final k in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.enter]) {
      await t.sendKeyEvent(k);
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(log, ['d']);
  });

  testWidgets('Esc skips a librarian step even though clicking beside it does not', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, builder: (_, c) => KeyNav(child: c!), home: const Scaffold(body: Text('page'))));
    showDialog<void>(context: nav.currentContext!, barrierDismissible: false, routeSettings: KeyNav.escSkips, builder: (_) => const AlertDialog(content: Text('welcome')));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.text('welcome'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('welcome'), findsNothing);
  });
}
