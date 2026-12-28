import 'dart:async';

/// REST replacement for Firestore snapshot streams in API-only deployments.
/// Polling is intentionally bounded and errors are surfaced to StreamBuilder.
class ApiPollingStream {
  ApiPollingStream._();

  static Stream<T> periodic<T>(Future<T> Function() load, {Duration interval = const Duration(seconds: 15)}) async* {
    while (true) {
      yield await load();
      await Future<void>.delayed(interval);
    }
  }
}
