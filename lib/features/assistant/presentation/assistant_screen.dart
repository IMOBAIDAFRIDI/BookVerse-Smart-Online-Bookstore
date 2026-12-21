import 'package:flutter_animate/flutter_animate.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../catalog/presentation/book_card.dart';
import '../data/assistant_repository.dart';

class _Msg {
  _Msg(this.user, this.text, {this.reply});
  final bool user;
  final String text;
  final AssistantReply? reply;
}

/// BookVerse Assistant (Gemini via the `assistant` Cloud Function, grounded in real stock).
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _msgs = <_Msg>[];
  final _c = TextEditingController();
  final _scroll = ScrollController();
  bool _thinking = false;

  static const _examples = [
    'Recommend a mystery book under Rs. 2,000',
    'I want to learn Python as a beginner',
    'Suggest five historical books available in PDF format',
    'Find me the best discounted programming books',
    'I want a book that I can finish in three days',
  ];

  Future<void> _send(String text) async {
    if (text.trim().isEmpty || _thinking) return;
    final history = [
      for (final m in _msgs.skip(_msgs.length > 10 ? _msgs.length - 10 : 0)) {'role': m.user ? 'user' : 'model', 'text': m.text},
    ];
    setState(() {
      _msgs.add(_Msg(true, text.trim()));
      _thinking = true;
      _c.clear();
    });
    _toBottom();
    try {
      final r = await ref.read(assistantRepositoryProvider).ask(text.trim(), history);
      setState(() => _msgs.add(_Msg(false, r.text, reply: r)));
    } catch (e) {
      setState(() => _msgs.add(_Msg(false, AppException.from(e).message)));
    } finally {
      if (mounted) setState(() => _thinking = false);
      _toBottom();
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 400, duration: Motion.of(context, Motion.slow), curve: Motion.emphasized);
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        leading: backFallbackLeading(context, '/home'),
        title: Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: AppColors.secondary),
            SizedBox(width: 8),
            Text(bvT('BookVerse Assistant')),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _msgs.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 20),
                      Icon(Icons.auto_awesome_rounded, size: 56, color: AppColors.secondary),
                      const SizedBox(height: 12),
                      Text(bvT('What would you like to read?'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      Text(bvT('I only recommend books that are really in our catalogue, with their real prices.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 24),
                      for (final e in _examples)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OutlinedButton(
                            onPressed: () => _send(e),
                            style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
                            child: Text(bvT('“$e”')),
                          ),
                        ),
                    ],
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: _msgs.length + (_thinking ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _msgs.length) return const _Typing();
                      final m = _msgs[i];
                      final bubble = Align(
                        alignment: m.user ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 560),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: m.user ? AppColors.secondary : (dark ? AppColors.darkSurface : Colors.white),
                            borderRadius: BorderRadius.circular(18)
                                .copyWith(bottomRight: m.user ? const Radius.circular(4) : null, bottomLeft: m.user ? null : const Radius.circular(4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.text, style: TextStyle(color: m.user ? Colors.white : null, height: 1.45)),
                              if (m.reply?.fallback == true)
                                Padding(
                                  padding: EdgeInsets.only(top: 6),
                                  child: Text(bvT('Catalogue search fallback'), style: TextStyle(fontSize: 11, color: AppColors.muted)),
                                ),
                            ],
                          ),
                        ),
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Motion.reduced(context) ? bubble : bubble.animate().fadeIn(duration: 250.ms).slideY(begin: 0.15, end: 0),
                          if (m.reply != null && m.reply!.books.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: BookShelf(books: m.reply!.books, heroPrefix: 'ai-$i'),
                            ),
                        ],
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(hintText: bvT('Ask for a recommendation…')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(tooltip: bvT('Send'), onPressed: _thinking ? null : () => _send(_c.text), icon: const Icon(Icons.send_rounded)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(color: AppColors.secondary, shape: BoxShape.circle),
            ).animate(onPlay: (c) => c.repeat(reverse: true), delay: (i * 150).ms).scaleXY(begin: 0.6, end: 1.2, duration: 400.ms),
        ],
      ),
    ),
  );
}
