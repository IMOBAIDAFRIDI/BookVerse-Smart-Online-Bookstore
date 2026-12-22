import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Keyboard control for every dialog, sheet and menu of the app: the arrow keys move from one
/// choice to the next, Enter chooses it, and a clear ring shows where you are.
/// Sits once above the navigator (app.dart).
class KeyNav extends StatefulWidget {
  const KeyNav({super.key, required this.child});
  final Widget child;

  /// True while the reader is using the keyboard (also set by the 3D library, which has its own
  /// keyboard handling). Touching or clicking anything turns it off.
  static final active = ValueNotifier<bool>(false);

  /// A dialog that ignores clicks beside it, but where Esc means the same as its "Skip" button.
  static const escSkips = RouteSettings(name: 'esc-skips');

  @override
  State<KeyNav> createState() => _KeyNavState();
}

class _KeyNavState extends State<KeyNav> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _track());
  Rect? _ring;

  static final _dirs = {
    LogicalKeyboardKey.arrowUp: TraversalDirection.up,
    LogicalKeyboardKey.arrowDown: TraversalDirection.down,
    LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
    LogicalKeyboardKey.arrowRight: TraversalDirection.right,
  };

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
    KeyNav.active.addListener(_focusChanged);
    HardwareKeyboard.instance.addHandler(_anyKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    KeyNav.active.removeListener(_focusChanged);
    HardwareKeyboard.instance.removeHandler(_anyKey);
    _ticker.dispose();
    super.dispose();
  }

  bool _anyKey(KeyEvent e) {
    if (e is KeyDownEvent && (_dirs.containsKey(e.logicalKey) || e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.tab)) KeyNav.active.value = true;
    return false;
  }

  bool _inPopup(FocusNode? n) {
    final c = n?.context;
    return c != null && c.mounted && ModalRoute.of(c) is PopupRoute;
  }

  bool _typing(FocusNode n) => n.context?.findAncestorWidgetOfExactType<EditableText>() != null;

  /// The first sensible choice of a dialog: not a text box, not a filter switch.
  FocusNode? _first(FocusScopeNode scope) {
    final all = scope.traversalDescendants.where((n) => n.context != null && n is! FocusScopeNode).toList();
    if (all.isEmpty) return null;
    final sorted = ReadingOrderTraversalPolicy().sortDescendants(all, all.first).toList();
    bool plain(FocusNode n) => !_typing(n) && n.context!.findAncestorWidgetOfExactType<SegmentedButton<bool>>() == null;
    return sorted.where(plain).firstOrNull ?? sorted.first;
  }

  void _focusFirst() {
    final f = FocusManager.instance.primaryFocus;
    if (!mounted || !KeyNav.active.value || f is! FocusScopeNode || !_inPopup(f)) return;
    final n = _first(f);
    if (n == null) return;
    n.requestFocus();
    if (n.context != null) Scrollable.ensureVisible(n.context!, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
  }

  void _focusChanged() {
    if (!mounted) return;
    final f = FocusManager.instance.primaryFocus;
    // a dialog has just opened, or its content changed: go to its first choice
    if (KeyNav.active.value && f is FocusScopeNode && _inPopup(f)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusFirst());
      WidgetsBinding.instance.scheduleFrame();
    }
    final show = KeyNav.active.value && f != null && f is! FocusScopeNode && _inPopup(f) && !_typing(f);
    if (show && !_ticker.isActive) _ticker.start();
    if (!show && _ticker.isActive) _ticker.stop();
    if (!show && _ring != null) setState(() => _ring = null);
  }

  void _track() {
    final f = FocusManager.instance.primaryFocus;
    final box = context.findRenderObject() as RenderBox?;
    if (f?.context == null || box == null || !box.hasSize) return;
    final r = f!.rect.shift(-box.localToGlobal(Offset.zero)).inflate(3);
    if (_ring == null || (r.topLeft - _ring!.topLeft).distance > .5 || (r.size.width - _ring!.width).abs() > .5 || (r.height - _ring!.height).abs() > .5) setState(() => _ring = r);
  }

  /// To the nearest choice in that direction, as the eye sees it (rows of chips, lists, buttons),
  /// whichever scroll area it is in. At the end of a row left / right go on to the next one.
  void _move(FocusNode f, TraversalDirection dir) {
    final scope = f.enclosingScope;
    if (scope == null) return;
    final all = scope.traversalDescendants.where((n) => n != f && n is! FocusScopeNode && n.context != null && !n.rect.isEmpty).toList();
    final r = f.rect;
    FocusNode? best;
    var bs = double.infinity;
    for (final n in all) {
      final q = n.rect;
      final sameRow = (q.center.dy - r.center.dy).abs() < (q.height + r.height) / 4;
      double along, across;
      switch (dir) {
        case TraversalDirection.down || TraversalDirection.up:
          along = (q.center.dy - r.center.dy) * (dir == TraversalDirection.down ? 1 : -1);
          if (sameRow || along <= 0) continue;
          // how far apart sideways: nothing when one lies under the other
          across = q.left > r.right ? q.left - r.right : r.left > q.right ? r.left - q.right : (q.left - r.left).abs() * .05;
        case TraversalDirection.right || TraversalDirection.left:
          along = (q.center.dx - r.center.dx) * (dir == TraversalDirection.right ? 1 : -1);
          if (!sameRow || along <= 0) continue;
          across = 0;
      }
      final score = along + across * .6;
      if (score < bs) {
        bs = score;
        best = n;
      }
    }
    if (best == null) {
      final forward = dir == TraversalDirection.down || dir == TraversalDirection.right;
      final order = ReadingOrderTraversalPolicy().sortDescendants([...all, f], f).toList();
      final i = order.indexOf(f) + (forward ? 1 : -1);
      if (i < 0 || i >= order.length) return;
      best = order[i];
    }
    best.requestFocus();
    Scrollable.ensureVisible(best.context!, alignment: .5, duration: const Duration(milliseconds: 120));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final f = FocusManager.instance.primaryFocus;
    if (e is KeyUpEvent || !_inPopup(f)) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape && e is KeyDownEvent && ModalRoute.of(f!.context!)?.settings.name == KeyNav.escSkips.name) {
      Navigator.of(f.context!).pop();
      return KeyEventResult.handled;
    }
    final dir = _dirs[e.logicalKey];
    if (dir != null) {
      if (_typing(f!) && (dir == TraversalDirection.left || dir == TraversalDirection.right)) return KeyEventResult.ignored;
      if (f is FocusScopeNode) {
        _focusFirst();
      } else {
        _move(f, dir);
      }
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (e is KeyRepeatEvent) return KeyEventResult.handled; // the Enter that opened this dialog is still held
      if (f is FocusScopeNode) {
        _focusFirst();
        return KeyEventResult.handled;
      }
      if (_typing(f!)) return KeyEventResult.ignored;
      Actions.maybeInvoke(f.context!, const ActivateIntent());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => KeyNav.active.value = false,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: Stack(fit: StackFit.expand, children: [
            widget.child,
            if (_ring != null)
              Positioned.fromRect(
                rect: _ring!,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF5EEAD4), width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x885EEAD4), blurRadius: 10, blurStyle: BlurStyle.outer)],
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}

/// Keys for a book: left / right turn the page, Enter opens the librarian's menu, Esc closes it.
class ReaderKeys extends StatelessWidget {
  const ReaderKeys({super.key, required this.onNext, required this.onPrevious, required this.onMenu, required this.child});
  final VoidCallback onNext, onPrevious, onMenu;
  final Widget child;
  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        onKeyEvent: (node, e) {
          if (e is! KeyDownEvent || !node.hasPrimaryFocus) return KeyEventResult.ignored;
          final k = e.logicalKey;
          if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.pageDown) {
            onNext();
          } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.pageUp) {
            onPrevious();
          } else if (k == LogicalKeyboardKey.enter) {
            onMenu();
          } else if (k == LogicalKeyboardKey.escape && Navigator.canPop(context)) {
            Navigator.maybePop(context);
          } else {
            return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: child,
      );
}
