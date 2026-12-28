import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DetailsTrigger extends StatefulWidget {
  const DetailsTrigger({
    super.key,
    required this.child,
    required this.onOpen,
  });

  final Widget child;
  final VoidCallback onOpen;

  @override
  State<DetailsTrigger> createState() => _DetailsTriggerState();
}

class _DetailsTriggerState extends State<DetailsTrigger> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'DetailsTrigger');
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.space)) {
          widget.onOpen();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _focusNode.requestFocus(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: widget.child,
        ),
      ),
    );
  }
}
