import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';

class _Page {
  const _Page(this.title, this.body, this.icon, this.colors);
  final String title;
  final String body;
  final IconData icon;
  final List<Color> colors;
}

const _pages = [
  _Page(
    'Discover your next favourite book',
    'Nearly 1,000 real books in 25 sections – from programming and engineering to Shakespeare, horror and mystery.',
    Icons.travel_explore_rounded,
    [Color(0xFF7C3AED), Color(0xFF4F46E5)],
  ),
  _Page(
    'Print or PDF – your choice',
    'Every book comes as a delivered hard copy or an instant PDF that always costs exactly half.',
    Icons.picture_as_pdf_rounded,
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
  ),
  _Page('Read anywhere, track everything', 'A built-in reader with bookmarks, night mode, reading streaks and goals.', Icons.auto_stories_rounded, [
    Color(0xFF10B981),
    Color(0xFF0EA5E9),
  ]),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pc = PageController();
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _pc.addListener(() => setState(() => _page = _pc.page ?? 0));
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _finish() {
    ref.read(sharedPrefsProvider).setBool('onboarding_seen', true);
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final last = _page.round() == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _finish, child: Text(bvT('Skip'))),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: _pages.length,
                itemBuilder: (_, i) {
                  final p = _pages[i];
                  final delta = (_page - i); // parallax offset
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 300,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Transform.translate(
                                offset: Offset(delta * 120, 0),
                                child: Container(
                                  width: 250,
                                  height: 250,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(colors: p.colors.map((c) => c.withValues(alpha: 0.18)).toList()),
                                  ),
                                ),
                              ),
                              for (var k = 0; k < 3; k++) _FloatingBook(index: k, color: p.colors[k % 2], offset: Offset(delta * (60 + k * 50), 0)),
                              Transform.translate(
                                offset: Offset(delta * -40, 0),
                                child: Container(
                                  width: 110,
                                  height: 110,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: p.colors),
                                    borderRadius: BorderRadius.circular(32),
                                    boxShadow: [BoxShadow(color: p.colors.first.withValues(alpha: 0.4), blurRadius: 30, offset: const Offset(0, 14))],
                                  ),
                                  child: Icon(p.icon, color: Colors.white, size: 54),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 36),
                        Opacity(
                          opacity: (1 - delta.abs()).clamp(0, 1),
                          child: Column(
                            children: [
                              Text(p.title, textAlign: TextAlign.center, style: t.headlineMedium),
                              const SizedBox(height: 12),
                              Text(
                                p.body,
                                textAlign: TextAlign.center,
                                style: t.bodyLarge?.copyWith(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.normal),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: (_page.round() == i) ? 28 : 8,
                    height: 8,
                    decoration: BoxDecoration(color: _page.round() == i ? AppColors.secondary : AppColors.border, borderRadius: BorderRadius.circular(8)),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: last ? _finish : () => _pc.nextPage(duration: Motion.of(context, Motion.slow), curve: Motion.emphasized),
                  child: AnimatedSwitcher(
                    duration: Motion.of(context),
                    child: Text(last ? 'Get started' : 'Next', key: ValueKey(last)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingBook extends StatefulWidget {
  const _FloatingBook({required this.index, required this.color, required this.offset});
  final int index;
  final Color color;
  final Offset offset;

  @override
  State<_FloatingBook> createState() => _FloatingBookState();
}

class _FloatingBookState extends State<_FloatingBook> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 2400 + widget.index * 500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Motion.reduced(context) && !_c.isAnimating) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const pos = [Offset(-105, -80), Offset(105, -40), Offset(-80, 95)];
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Transform.translate(
        offset: pos[widget.index] + widget.offset + Offset(0, math.sin(_c.value * math.pi) * 10),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.002)
            ..rotateY(0.5 - widget.index * 0.4)
            ..rotateZ(-0.15 + widget.index * 0.12),
          child: Container(
            width: 46,
            height: 64,
            decoration: BoxDecoration(
              color: widget.color.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(5),
              border: const Border(left: BorderSide(color: Colors.black26, width: 5)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 12, offset: const Offset(4, 8))],
            ),
          ),
        ),
      ),
    );
  }
}
