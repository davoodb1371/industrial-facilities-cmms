/// Shares one session renewal among requests that fail together with 401.
///
/// Refresh tokens are commonly rotated on use. A burst of parallel API calls
/// must therefore never submit the same refresh token more than once.
class SessionRefreshCoordinator {
  Future<bool>? _inFlight;

  Future<bool> run(Future<bool> Function() refresh) {
    final active = _inFlight;
    if (active != null) return active;

    late final Future<bool> pending;
    pending = Future<bool>.sync(refresh).whenComplete(() {
      if (identical(_inFlight, pending)) {
        _inFlight = null;
      }
    });
    _inFlight = pending;
    return pending;
  }
}
