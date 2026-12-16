import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/api_client.dart';

void main() {
  group('local API authentication recovery', () {
    late HttpServer server;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'title': 'Unauthorized'}));
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('a rejected bearer token is invalidated and reported clearly', () async {
      DemoApiSession.bearerToken = 'stale-token-from-previous-api-run';
      DemoApiSession.offlineReadOnlyMode = true;

      final api = PreventiveMaintenanceApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        bearerToken: 'stale-token-from-previous-api-run',
      );

      await expectLater(
        api.listPlans(),
        throwsA(
          isA<ApiException>()
              .having((error) => error.statusCode, 'statusCode', 401)
              .having((error) => error.message, 'message', contains('نشست')),
        ),
      );

      expect(DemoApiSession.bearerToken, isEmpty);
      expect(DemoApiSession.offlineReadOnlyMode, isFalse);
    });

    test('manual invalidation clears the in-memory token', () async {
      DemoApiSession.bearerToken = 'expired-token';
      DemoApiSession.offlineReadOnlyMode = true;
      final previousInvalidationCount = DemoApiSession.sessionInvalidations.value;

      await DemoApiSession.invalidateSession();

      expect(DemoApiSession.bearerToken, isEmpty);
      expect(DemoApiSession.offlineReadOnlyMode, isFalse);
      expect(
        DemoApiSession.sessionInvalidations.value,
        previousInvalidationCount + 1,
      );
    });
  });
}
