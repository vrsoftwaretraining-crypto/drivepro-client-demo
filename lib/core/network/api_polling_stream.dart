import 'dart:async';

/// Loads API-backed records once. Firestore-backed deployments continue to use
/// document snapshots; API-backed screens refresh only when their owning
/// provider is invalidated after a successful write or an explicit refresh.
class ApiPollingStream {
  ApiPollingStream._();

  static Stream<T> periodic<T>(Future<T> Function() load) =>
      Stream<T>.fromFuture(load());
}
