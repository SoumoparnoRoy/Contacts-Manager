/// Whether the device has a network at all. A network doesn't promise the
/// server is reachable (a captive portal, a dead router), so callers still
/// treat a request that fails to connect as offline.
abstract interface class NetworkStatus {
  /// Emits the current state first, then each change.
  Stream<bool> watchOnline();
}
