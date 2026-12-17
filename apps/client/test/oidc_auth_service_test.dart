import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/oidc_auth_service.dart';

void main() {
  test('Windows native authorization uses S256 PKCE and exchanges on loopback', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final issuer = 'http://127.0.0.1:' + server.port.toString() + '/';
    final tokenRequest = Completer<Map<String, String>>();
    final subscription = server.listen((request) async {
      if (request.uri.path == '/.well-known/openid-configuration') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'issuer': issuer,
          'authorization_endpoint': issuer + 'authorize',
          'token_endpoint': issuer + 'token',
        }));
      } else if (request.uri.path == '/token') {
        final body = await utf8.decoder.bind(request).join();
        tokenRequest.complete(Uri.splitQueryString(body));
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'access_token': 'access-token-encrypted',
          'refresh_token': 'rotated-refresh-token',
          'id_token': 'header.payload.signature',
          'token_type': 'Bearer',
          'expires_in': 600,
        }));
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    addTearDown(() async {
      await subscription.cancel();
      await server.close(force: true);
    });

    Uri? receivedAuthorizationUri;
    final tokens = await DaberiaOidcAuthService.authorizeWindows(
      issuer,
      launchExternal: (authorizationUri) async {
        receivedAuthorizationUri = authorizationUri;
        final query = authorizationUri.queryParameters;
        expect(query['client_id'], 'daberia-windows');
        expect(query['response_type'], 'code');
        expect(query['code_challenge_method'], 'S256');
        expect(query['code_challenge'], hasLength(43));
        final redirectUri = Uri.parse(query['redirect_uri']!);
        expect(redirectUri.host, '127.0.0.1');
        expect(redirectUri.path, '/oauth2redirect');
        expect(redirectUri.port, greaterThan(0));

        final callbackClient = HttpClient();
        try {
          final callbackRequest = await callbackClient.getUrl(
            redirectUri.replace(queryParameters: {
              'code': 'authorization-code',
              'state': query['state']!,
            }),
          );
          final callbackResponse = await callbackRequest.close();
          await utf8.decoder.bind(callbackResponse).join();
          expect(callbackResponse.statusCode, HttpStatus.ok);
        } finally {
          callbackClient.close(force: true);
        }
        return true;
      },
    );

    final exchanged = await tokenRequest.future;
    expect(receivedAuthorizationUri, isNotNull);
    expect(exchanged['client_id'], 'daberia-windows');
    expect(exchanged['grant_type'], 'authorization_code');
    expect(exchanged['code'], 'authorization-code');
    expect(exchanged['redirect_uri'], receivedAuthorizationUri!.queryParameters['redirect_uri']);
    final calculated = base64Url
        .encode(sha256.convert(utf8.encode(exchanged['code_verifier']!)).bytes)
        .replaceAll('=', '');
    expect(calculated, receivedAuthorizationUri!.queryParameters['code_challenge']);
    expect(tokens.accessToken, 'access-token-encrypted');
    expect(tokens.refreshToken, 'rotated-refresh-token');
    expect(tokens.expiresAtUtc.isAfter(DateTime.now().toUtc()), isTrue);
  });

  test('refresh-token revocation uses the discovered endpoint for a public client', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final issuer = 'http://127.0.0.1:${server.port}/';
    final revocationRequest = Completer<Map<String, String>>();
    final subscription = server.listen((request) async {
      if (request.uri.path == '/.well-known/openid-configuration') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'issuer': issuer,
          'revocation_endpoint': issuer + 'connect/revoke',
        }));
      } else if (request.uri.path == '/connect/revoke') {
        final body = await utf8.decoder.bind(request).join();
        revocationRequest.complete(Uri.splitQueryString(body));
        request.response.statusCode = HttpStatus.ok;
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    addTearDown(() async {
      await subscription.cancel();
      await server.close(force: true);
    });

    await DaberiaOidcAuthService.revokeRefreshToken(
      issuer: issuer,
      refreshToken: 'rotating-refresh-token',
      clientId: 'daberia-windows',
    );

    final request = await revocationRequest.future;
    expect(request['client_id'], 'daberia-windows');
    expect(request['token'], 'rotating-refresh-token');
    expect(request['token_type_hint'], 'refresh_token');
  });

  test('Windows end-session uses a state-validated loopback callback', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final issuer = 'http://127.0.0.1:${server.port}/';
    final endSessionRequest = Completer<Map<String, String>>();
    final subscription = server.listen((request) async {
      if (request.uri.path == '/.well-known/openid-configuration') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'issuer': issuer,
          'end_session_endpoint': issuer + 'connect/endsession',
        }));
      } else if (request.uri.path == '/connect/endsession') {
        endSessionRequest.complete(request.uri.queryParameters);
        final redirect = Uri.parse(
          request.uri.queryParameters['post_logout_redirect_uri']!,
        ).replace(queryParameters: {
          'state': request.uri.queryParameters['state']!,
        });
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(HttpHeaders.locationHeader, redirect.toString());
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    addTearDown(() async {
      await subscription.cancel();
      await server.close(force: true);
    });

    await DaberiaOidcAuthService.endSessionWindows(
      issuer,
      'identity-token-for-logout',
      launchExternal: (endSessionUri) async {
        final browser = HttpClient();
        try {
          final logoutRequest = await browser.getUrl(endSessionUri);
          // Keep the identity-provider response visible; HttpClient otherwise
          // follows the redirect and hides the 302 Location under test.
          logoutRequest.followRedirects = false;
          final logoutResponse = await logoutRequest.close();
          final callbackUrl = logoutResponse.headers.value(HttpHeaders.locationHeader);
          expect(logoutResponse.statusCode, HttpStatus.found);
          expect(callbackUrl, isNotNull);
          final callbackRequest = await browser.getUrl(Uri.parse(callbackUrl!));
          final callbackResponse = await callbackRequest.close();
          expect(callbackResponse.statusCode, HttpStatus.ok);
          await utf8.decoder.bind(callbackResponse).join();
        } finally {
          browser.close(force: true);
        }
        return true;
      },
    );

    final request = await endSessionRequest.future;
    expect(request['client_id'], 'daberia-windows');
    expect(request['id_token_hint'], 'identity-token-for-logout');
    expect(request['post_logout_redirect_uri'], contains('/oauth2logout'));
    expect(request['state'], isNotEmpty);
  });

  test('OIDC issuer refuses non-loopback plain HTTP', () async {
    await expectLater(
      DaberiaOidcAuthService.authorizeWindows(
        'http://factory.example.com/',
        launchExternal: (_) async => true,
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
