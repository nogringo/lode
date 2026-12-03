import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Tells a double tap from a tap without making taps wait.
/// [GestureDetector.onDoubleTap] holds back every tap beneath it, buttons
/// included, for [kDoubleTapTimeout]. Here the first tap of a double tap is
/// a tap too, and the buttons beneath answer at once.
class QuickDoubleTap extends StatefulWidget {
  const QuickDoubleTap({
    super.key,
    this.onTap,
    required this.onDoubleTap,
    required this.child,
  });

  final VoidCallback? onTap;
  final VoidCallback onDoubleTap;
  final Widget child;

  @override
  State<QuickDoubleTap> createState() => _QuickDoubleTapState();
}

class _QuickDoubleTapState extends State<QuickDoubleTap> {
  Timer? _window;

  void _tap() {
    widget.onTap?.call();
    if (_window?.isActive ?? false) {
      _window!.cancel();
      widget.onDoubleTap();
    } else {
      _window = Timer(kDoubleTapTimeout, () {});
    }
  }

  @override
  void dispose() {
    _window?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: widget.child,
    );
  }
}
