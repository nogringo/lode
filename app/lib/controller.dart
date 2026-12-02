import 'package:flutter/foundation.dart';

class Controller extends ChangeNotifier {
  bool _isDisposed = false;

  // Async callbacks (server responses, timers) may land after dispose.
  void update() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
