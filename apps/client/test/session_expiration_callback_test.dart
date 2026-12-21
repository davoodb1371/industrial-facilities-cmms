import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/api_client.dart';

void main() {
  tearDown(() {
    DemoApiSession.onSessionExpired = null;
  });

  test('concurrent expired-session notifications share one recovery flow', () async {
    final completion = Completer<void>();
    var calls = 0;
    DemoApiSession.onSessionExpired = () {
      calls++;
      return completion.future;
    };

    final first = DemoApiSession.notifySessionExpired();
    final second = DemoApiSession.notifySessionExpired();
    await Future<void>.delayed(Duration.zero);

    expect(calls, 1);
    completion.complete();
    await Future.wait([first, second]);

    expect(calls, 1);
  });

  test('expired-session notification is safe when the app root is not mounted', () async {
    DemoApiSession.onSessionExpired = null;
    await expectLater(DemoApiSession.notifySessionExpired(), completes);
  });

  test('recovery callback failures do not replace the original HTTP failure', () async {
    var calls = 0;
    DemoApiSession.onSessionExpired = () async {
      calls++;
      throw StateError('navigation teardown failed');
    };

    await expectLater(DemoApiSession.notifySessionExpired(), completes);
    expect(calls, 1);
  });
}
