/// Shares one in-flight credential refresh across concurrent API requests.
///
/// Refresh tokens are rotating credentials: parallel 401 responses must not
/// submit the same refresh token more than once.
class SessionRefreshGate {
  Future<bool>? _inFlight;

  Future<bool> run(Future<bool> Function() refresh) {
    final active = _inFlight;
    if (active != null) return active;

    final pending = Future<bool>.sync(refresh);
    late final Future<bool> shared;
    shared = pending.whenComplete(() {
      if (identical(_inFlight, shared)) _inFlight = null;
    });
    _inFlight = shared;
    return shared;
  }
}
