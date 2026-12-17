import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bookverse/core/pricing/pricing.dart';
import 'package:bookverse/core/theme/app_theme.dart';
import 'package:bookverse/core/widgets/common.dart';
import 'package:bookverse/core/widgets/price_widgets.dart';
import 'package:bookverse/features/auth/presentation/auth_widgets.dart';
import 'package:bookverse/features/catalog/domain/book.dart';
import 'package:bookverse/features/catalog/presentation/format_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child, {Brightness brightness = Brightness.light, Size size = const Size(400, 900), bool reduceMotion = true}) {
  return MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: reduceMotion),
    child: MaterialApp(
      theme: brightness == Brightness.light ? AppTheme.light() : AppTheme.dark(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  testWidgets('PriceBlock shows the spec layout (strike, price, badge, savings)', (t) async {
    await t.pumpWidget(host(PriceBlock(price: Book.sample().hard)));
    expect(find.text('Rs. 15,000'), findsOneWidget);
    expect(find.text('Rs. 3,000'), findsOneWidget);
    expect(find.text('80% OFF'), findsOneWidget);
    expect(find.text('You Save Rs. 12,000'), findsOneWidget);
    final strike = t.widget<Text>(find.text('Rs. 15,000'));
    expect(strike.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('PriceBlock without genuine reference shows no discount', (t) async {
    final p = BookPricing(hardSelling: dec(3000)); // unverified
    await t.pumpWidget(host(PriceBlock(price: p.pdf)));
    expect(find.text('Rs. 1,500'), findsOneWidget);
    expect(find.textContaining('OFF'), findsNothing);
    expect(find.textContaining('You Save'), findsNothing);
  });

  testWidgets('FormatSelector switches format and shows PDF badges', (t) async {
    var selected = BookFormat.hard;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (context, set) => host(FormatSelector(book: Book.sample(), selected: selected, onChanged: (f) => set(() => selected = f))),
      ),
    );
    expect(find.text('Instant access'), findsOneWidget);
    expect(find.text('50% cheaper'), findsOneWidget);
    expect(find.text('No delivery charges'), findsOneWidget);
    expect(find.text('Rs. 7,500'), findsOneWidget); // PDF original
    await t.tap(find.text('Soft Copy (PDF)'));
    await t.pumpAndSettle();
    expect(selected, BookFormat.pdf);
  });

  testWidgets('dark mode renders prices legibly', (t) async {
    await t.pumpWidget(host(PriceBlock(price: Book.sample().pdf), brightness: Brightness.dark));
    final price = t.widget<Text>(find.text('Rs. 1,500'));
    expect(price.style?.color, Colors.white);
  });

  testWidgets('EmptyState retry button works', (t) async {
    var tapped = 0;
    await t.pumpWidget(
      host(EmptyState(icon: Icons.wifi_off, title: 'No internet connection', message: 'x', actionLabel: 'Try again', onAction: () => tapped++)),
    );
    await t.tap(find.text('Try again'));
    expect(tapped, 1);
  });

  testWidgets('OTP input completes after six digits', (t) async {
    String? code;
    await t.pumpWidget(host(OtpInput(onCompleted: (c) => code = c)));
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(6));
    for (var i = 0; i < 6; i++) {
      await t.enterText(fields.at(i), '${i + 1}');
      await t.pump();
    }
    expect(code, '123456');
  });

  testWidgets('password strength indicator labels', (t) async {
    await t.pumpWidget(host(const PasswordStrengthBar(password: 'Readmore2026!')));
    expect(find.text('Strong'), findsOneWidget);
  });

  testWidgets('responsive auth layout: brand panel only on desktop', (t) async {
    Future<void> pumpAt(Size s) async {
      t.view.physicalSize = s;
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AuthScaffold(title: 'Welcome back', subtitle: 's', showBack: false, child: SizedBox()),
          ),
        ),
      );
    }

    await pumpAt(const Size(1400, 900));
    expect(find.text('Every Book Opens\na New World.'), findsOneWidget);
    await pumpAt(const Size(390, 844));
    expect(find.text('Every Book Opens\na New World.'), findsNothing);
    t.view.reset();
  });

  testWidgets('CountBadge shows cart count', (t) async {
    await t.pumpWidget(host(const CountBadge(count: 3, child: Icon(Icons.shopping_bag))));
    expect(find.text('3'), findsOneWidget);
  });
}
