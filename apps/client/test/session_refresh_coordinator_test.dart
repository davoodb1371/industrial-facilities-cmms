import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/session_refresh_coordinator.dart';

void main() {
  group('SessionRefreshCoordinator', () {
    test(
      'coalesces simultaneous startup 401 responses into one refresh',
      () async {
        final coordinator = SessionRefreshCoordinator();
        final gate = Completer<bool>();
        var refreshCalls = 0;

        Future<bool> refresh() {
          refreshCalls++;
          return gate.future;
        }

        final first = coordinator.run(refresh);
        final second = coordinator.run(refresh);
        final third = coordinator.run(refresh);

        expect(refreshCalls, 1);
        gate.complete(true);

        expect(await Future.wait([first, second, third]), [true, true, true]);
        expect(refreshCalls, 1);
      },
    );

    test('allows a new refresh after the shared attempt completes', () async {
      final coordinator = SessionRefreshCoordinator();
      var refreshCalls = 0;

      final first = await coordinator.run(() async {
        refreshCalls++;
        return false;
      });
      final second = await coordinator.run(() async {
        refreshCalls++;
        return true;
      });

      expect(first, isFalse);
      expect(second, isTrue);
      expect(refreshCalls, 2);
    });

    test('clears the in-flight lock after an exception', () async {
      final coordinator = SessionRefreshCoordinator();

      await expectLater(
        coordinator.run(() async => throw StateError('identity service offline')),
        throwsA(isA<StateError>()),
      );

      expect(await coordinator.run(() async => true), isTrue);
    });
  });
}
