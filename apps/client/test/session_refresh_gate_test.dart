import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/session_refresh_gate.dart';

void main() {
  test('concurrent 401 responses share one rotating-token refresh', () async {
    final gate = SessionRefreshGate();
    final response = Completer<bool>();
    var refreshCalls = 0;

    Future<bool> refresh() {
      refreshCalls++;
      return response.future;
    }

    final first = gate.run(refresh);
    final second = gate.run(refresh);
    final third = gate.run(refresh);

    expect(refreshCalls, 1);
    response.complete(true);
    expect(await Future.wait([first, second, third]), [true, true, true]);

    final later = await gate.run(() async {
      refreshCalls++;
      return true;
    });
    expect(later, isTrue);
    expect(refreshCalls, 2);
  });

  test('a failed refresh releases the gate for a later attempt', () async {
    final gate = SessionRefreshGate();
    var refreshCalls = 0;

    final first = await gate.run(() async {
      refreshCalls++;
      return false;
    });
    final second = await gate.run(() async {
      refreshCalls++;
      return true;
    });

    expect(first, isFalse);
    expect(second, isTrue);
    expect(refreshCalls, 2);
  });
}
