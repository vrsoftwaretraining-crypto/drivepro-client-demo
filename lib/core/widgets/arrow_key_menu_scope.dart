import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lets the focused navigation menu move between entries with the arrow keys.
/// Enter/Space continue to activate normal Flutter buttons and menu items.
class ArrowKeyMenuScope extends StatelessWidget {
  const ArrowKeyMenuScope({
    required this.itemCount,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
    this.autofocus = false,
    super.key,
  });

  final int itemCount;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget child;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.arrowDown): _MoveMenuIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowRight): _MoveMenuIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _MoveMenuIntent(-1),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _MoveMenuIntent(-1),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _MoveMenuIntent: CallbackAction<_MoveMenuIntent>(
              onInvoke: (intent) {
                if (itemCount == 0) return null;
                final next = (selectedIndex + intent.delta) % itemCount;
                onSelected(next < 0 ? next + itemCount : next);
                return null;
              },
            ),
          },
          child: Focus(autofocus: autofocus, child: child),
        ),
      );
}

class _MoveMenuIntent extends Intent {
  const _MoveMenuIntent(this.delta);

  final int delta;
}
