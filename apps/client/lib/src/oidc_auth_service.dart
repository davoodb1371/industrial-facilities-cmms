import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:url_launcher/url_launcher.dart';

class DaberiaOidcTokens {
  const DaberiaOidcTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAtUtc,
    this.identityToken,
  });

  final String accessToken;
  final String refreshToken;
  final String? identityToken;
  final DateTime expiresAtUtc;
}

/// Android uses AppAuth and the system browser. Windows uses a temporary
/// 127.0.0.1 callback listener on an ephemeral port with S256 PKCE.
class DaberiaOidcAuthService {
  static const String androidClientId = 'daberia-android';
  static const String windowsClientId = 'daberia-windows';
  static const String androidRedirectUri = 'daberia://oauth2redirect';
  static const String windowsRedirectPath = '/oauth2redirect';
  static const String androidLogoutRedirectUri = 'daberia://oauth2logout';
  static const String windowsLogoutPath = '/oauth2logout';
  static const List<String> scopes = <String>[
    'openid', 'profile', 'email', 'offline_access', 'daberia-api',
  ];
  static final FlutterAppAuth _appAuth = const FlutterAppAuth();

  static Future<DaberiaOidcTokens> authorize(String issuer) async {
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);
    if (Platform.isAndroid) return _authorizeAndroid(normalizedIssuer);
    if (Platform.isWindows) {
      return authorizeWindows(
        normalizedIssuer,
        launchExternal: (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
      );
    }
    throw UnsupportedError('ورود سازمانی فعلاً برای Android و Windows فعال است.');
  }

  static Future<Map<String, String>> fetchSessionIdentity({
    required String issuer,
    required String accessToken,
  }) async {
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);
    if (accessToken.trim().isEmpty) {
      throw const FormatException('نشست سازمانی فاقد access token معتبر است.');
    }

    final uri = Uri.parse(normalizedIssuer).resolve('/api/v1/session/me');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${accessToken.trim()}',
      );

      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'دریافت هویت نشست ناموفق بود (${response.statusCode}).',
          uri: uri,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('پاسخ هویت نشست در قالب JSON معتبر نیست.');
      }
      final userId = decoded['userId']?.toString().trim() ?? '';
      final tenantId = decoded['tenantId']?.toString().trim() ?? '';
      if (userId.isEmpty || tenantId.isEmpty) {
        throw const FormatException('شناسه کاربر یا سازمان در پاسخ نشست وجود ندارد.');
      }
      return <String, String>{
        'userId': userId,
        'tenantId': tenantId,
      };
    } finally {
      client.close(force: true);
    }
  }

  static Future<DaberiaOidcTokens> refresh({
    required String issuer,
    required String refreshToken,
    String? previousIdentityToken,
  }) async {
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);
    if (refreshToken.trim().isEmpty) throw const FormatException('نشست سازمانی فاقد refresh token است.');
    if (Platform.isAndroid) {
      final result = await _appAuth.token(TokenRequest(
        androidClientId, androidRedirectUri,
        issuer: normalizedIssuer, refreshToken: refreshToken, scopes: scopes,
      ));
      return _fromMobileResponse(
        accessToken: result.accessToken,
        refreshToken: result.refreshToken,
        identityToken: result.idToken ?? previousIdentityToken,
        expiresAt: result.accessTokenExpirationDateTime,
        previousRefreshToken: refreshToken,
      );
    }
    if (Platform.isWindows) {
      final discovery = await _discover(normalizedIssuer);
      final payload = await _postForm(_endpoint(discovery, 'token_endpoint'), <String, String>{
        'client_id': windowsClientId,
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        'scope': scopes.join(' '),
      });
      return _fromPayload(
        payload,
        previousRefreshToken: refreshToken,
        previousIdentityToken: previousIdentityToken,
      );
    }
    throw UnsupportedError('تمدید نشست سازمانی برای این پلتفرم پشتیبانی نمی‌شود.');
  }

  static Future<void> endSession({
    required String issuer,
    required String identityToken,
  }) async {
    if (identityToken.trim().isEmpty) {
      throw const FormatException('نشست سازمانی فاقد identity token برای خروج امن است.');
    }
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);

    if (Platform.isAndroid) {
      await _appAuth.endSession(EndSessionRequest(
        issuer: normalizedIssuer,
        idTokenHint: identityToken,
        postLogoutRedirectUrl: androidLogoutRedirectUri,
        additionalParameters: <String, String>{
          'client_id': androidClientId,
        },
      ));
      return;
    }
    if (Platform.isWindows) {
      await endSessionWindows(
        normalizedIssuer,
        identityToken,
        launchExternal: (uri) => launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        ),
      );
      return;
    }
    throw UnsupportedError('خروج سازمانی برای این سیستم‌عامل پشتیبانی نمی‌شود.');
  }

  static Future<void> endSessionWindows(
    String issuer,
    String identityToken, {
    required Future<bool> Function(Uri endSessionUri) launchExternal,
  }) async {
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);
    final discovery = await _discover(normalizedIssuer);
    final endpoint = _endpoint(discovery, 'end_session_endpoint');
    final callbackServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final state = _randomUrlSafe(24);
    final redirectUri = Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: callbackServer.port,
      path: windowsLogoutPath,
    );
    final endSessionUri = endpoint.replace(queryParameters: <String, String>{
      'client_id': windowsClientId,
      'id_token_hint': identityToken,
      'post_logout_redirect_uri': redirectUri.toString(),
      'state': state,
    });
    final callback = Completer<void>();
    final subscription = callbackServer.listen((request) async {
      final validCallback = request.uri.path == windowsLogoutPath &&
          request.uri.queryParameters['state'] == state;
      request.response.statusCode =
          validCallback ? HttpStatus.ok : HttpStatus.badRequest;
      request.response.headers.contentType = ContentType.html;
      request.response.write(validCallback
          ? '<!doctype html><meta charset="utf-8"><title>DABERIA</title><p>خروج انجام شد. می‌توانید این پنجره را ببندید.</p>'
          : '<!doctype html><meta charset="utf-8"><p>درخواست خروج معتبر نیست.</p>');
      await request.response.close();
      if (validCallback && !callback.isCompleted) callback.complete();
    });

    try {
      if (!await launchExternal(endSessionUri)) {
        throw StateError('مرورگر برای خروج سازمانی باز نشد.');
      }
      await callback.future.timeout(const Duration(minutes: 2));
    } finally {
      await subscription.cancel();
      await callbackServer.close(force: true);
    }
  }

  static Future<void> revokeRefreshToken({
    required String issuer,
    required String refreshToken,
    required String clientId,
  }) async {
    if (refreshToken.trim().isEmpty) return;
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);
    final discovery = await _discover(normalizedIssuer);
    final revocationEndpoint = _endpoint(discovery, 'revocation_endpoint');
    await _postForm(revocationEndpoint, <String, String>{
      'client_id': clientId,
      'token': refreshToken.trim(),
      'token_type_hint': 'refresh_token',
    });
  }

  /// Public so the Windows loopback exchange can be tested without opening a browser.
  static Future<DaberiaOidcTokens> authorizeWindows(
    String issuer, {
    required Future<bool> Function(Uri authorizationUri) launchExternal,
  }) async {
    final normalizedIssuer = _normalizeIssuer(issuer);
    _validateIssuer(normalizedIssuer);
    final discovery = await _discover(normalizedIssuer);
    final authorizationEndpoint = _endpoint(discovery, 'authorization_endpoint');
    final tokenEndpoint = _endpoint(discovery, 'token_endpoint');

    final loopbackServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0, shared: false);
    final redirectUri = Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: loopbackServer.port,
      path: windowsRedirectPath,
    );
    final state = _randomUrlSafe(32);
    final verifier = _randomUrlSafe(48);
    final challenge = base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');
    final callback = Completer<Uri>();

    final subscription = loopbackServer.listen((request) async {
      final response = request.response;
      if (request.uri.path != windowsRedirectPath) {
        response.statusCode = HttpStatus.notFound;
        response.write('Not found.');
        await response.close();
        return;
      }
      final parameters = request.uri.queryParameters;
      if (parameters['state'] != state) {
        response.statusCode = HttpStatus.badRequest;
        response.write('Invalid sign-in state. Return to DABERIA and retry.');
        await response.close();
        return;
      }
      if (callback.isCompleted) {
        response.statusCode = HttpStatus.gone;
        response.write('This sign-in response has already been used.');
        await response.close();
        return;
      }
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.html;
      response.write('<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8"><title>DABERIA</title><body>ورود انجام شد. این پنجره را ببندید و به دابریا بازگردید.</body></html>');
      await response.close();
      if (parameters.containsKey('error')) {
        callback.completeError(StateError('ورود سازمانی ناموفق بود: ' + (parameters['error'] ?? 'unknown')));
      } else if ((parameters['code'] ?? '').isEmpty) {
        callback.completeError(const FormatException('پاسخ سرور فاقد authorization code است.'));
      } else {
        callback.complete(request.uri);
      }
    });

    try {
      final authorizationUri = authorizationEndpoint.replace(queryParameters: <String, String>{
        ...authorizationEndpoint.queryParameters,
        'client_id': windowsClientId,
        'response_type': 'code',
        'redirect_uri': redirectUri.toString(),
        'scope': scopes.join(' '),
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
      });
      if (!await launchExternal(authorizationUri)) {
        throw StateError('مرورگر پیش‌فرض سیستم برای ورود سازمانی باز نشد.');
      }
      final callbackUri = await callback.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw TimeoutException('مهلت ورود سازمانی به پایان رسید.'),
      );
      final code = callbackUri.queryParameters['code'];
      if (code == null || code.isEmpty) throw const FormatException('کد ورود از سرور دریافت نشد.');
      final payload = await _postForm(tokenEndpoint, <String, String>{
        'client_id': windowsClientId,
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirectUri.toString(),
        'code_verifier': verifier,
      });
      return _fromPayload(payload);
    } finally {
      await subscription.cancel();
      await loopbackServer.close(force: true);
    }
  }

  static Future<DaberiaOidcTokens> _authorizeAndroid(String issuer) async {
    final result = await _appAuth.authorizeAndExchangeCode(AuthorizationTokenRequest(
      androidClientId, androidRedirectUri, issuer: issuer, scopes: scopes,
    ));
    return _fromMobileResponse(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      identityToken: result.idToken,
      expiresAt: result.accessTokenExpirationDateTime,
    );
  }

  static DaberiaOidcTokens _fromMobileResponse({
    required String? accessToken,
    required String? refreshToken,
    required String? identityToken,
    required DateTime? expiresAt,
    String? previousRefreshToken,
  }) {
    final access = accessToken?.trim() ?? '';
    final returnedRefresh = refreshToken?.trim() ?? '';
    if (previousRefreshToken != null && returnedRefresh.isEmpty) {
      throw const FormatException('سرور refresh token جدید صادر نکرد؛ نشست برای جلوگیری از replay پذیرفته نشد.');
    }
    final refresh = returnedRefresh.isNotEmpty ? returnedRefresh : (previousRefreshToken ?? '');
    if (access.isEmpty || refresh.isEmpty) {
      throw const FormatException('سرور ورود access token یا refresh token معتبر برنگرداند.');
    }
    return DaberiaOidcTokens(
      accessToken: access,
      refreshToken: refresh,
      identityToken: identityToken,
      expiresAtUtc: (expiresAt ?? DateTime.now().toUtc().add(const Duration(minutes: 10))).toUtc(),
    );
  }

  static DaberiaOidcTokens _fromPayload(Map<String, dynamic> payload, {
    String? previousRefreshToken,
    String? previousIdentityToken,
  }) {
    final accessToken = payload['access_token']?.toString().trim() ?? '';
    final returnedRefresh = payload['refresh_token']?.toString().trim() ?? '';
    if (previousRefreshToken != null && returnedRefresh.isEmpty) {
      throw const FormatException('سرور refresh token جدید صادر نکرد؛ نشست برای جلوگیری از replay پذیرفته نشد.');
    }
    final refresh = returnedRefresh.isNotEmpty ? returnedRefresh : (previousRefreshToken ?? '');
    final returnedIdentityToken = payload['id_token']?.toString().trim();
    final expiresIn = payload['expires_in'];
    final seconds = expiresIn is num ? expiresIn.toInt() : int.tryParse(expiresIn?.toString() ?? '') ?? 600;
    if (accessToken.isEmpty || refresh.isEmpty) {
      throw const FormatException('سرور ورود access token یا refresh token معتبر برنگرداند.');
    }
    return DaberiaOidcTokens(
      accessToken: accessToken,
      refreshToken: refresh,
      identityToken: (returnedIdentityToken?.isNotEmpty ?? false) ? returnedIdentityToken : previousIdentityToken,
      expiresAtUtc: DateTime.now().toUtc().add(Duration(seconds: seconds > 0 ? seconds : 600)),
    );
  }

  static Future<Map<String, dynamic>> _discover(String issuer) async {
    final uri = Uri.parse(issuer).resolve('.well-known/openid-configuration');
    final payload = await _getJson(uri);
    if (payload['issuer']?.toString() != issuer) {
      throw const FormatException('شناسه صادرکننده OIDC با نشانی تنظیم‌شده مطابقت ندارد.');
    }
    return payload;
  }

  static Uri _endpoint(Map<String, dynamic> discovery, String name) {
    final uri = Uri.tryParse(discovery[name]?.toString() ?? '');
    if (uri == null || !uri.hasScheme ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && _isLoopbackHost(uri.host)))) {
      throw FormatException('نشانی endpoint معتبر نیست: ' + name);
    }
    return uri;
  }

  static Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('OIDC discovery failed (' + response.statusCode.toString() + ').', uri: uri);
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) throw const FormatException('پاسخ discovery در قالب JSON معتبر نیست.');
      return Map<String, dynamic>.from(decoded);
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, dynamic>> _postForm(Uri uri, Map<String, String> fields) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(uri).timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/x-www-form-urlencoded; charset=utf-8');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.write(Uri(queryParameters: fields).query);
      final response = await request.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 30));
      Object? decoded;
      try { decoded = jsonDecode(body); } on FormatException { decoded = body; }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded is Map ? decoded['error']?.toString() : null;
        throw HttpException('تبادل کد ورود ناموفق بود' + (error == null ? '.' : ': ' + error), uri: uri);
      }
      // RFC 7009 revocation endpoints commonly return HTTP 200 with an empty body.
      if (body.trim().isEmpty) return <String, dynamic>{};
      if (decoded is! Map) throw const FormatException('پاسخ token endpoint معتبر نیست.');
      return Map<String, dynamic>.from(decoded);
    } finally {
      client.close(force: true);
    }
  }

  static String _normalizeIssuer(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) throw const FormatException('نشانی سرور ورود را وارد کنید.');
    return trimmed.replaceFirst(RegExp(r'/+$'), '') + '/';
  }

  static void _validateIssuer(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && _isLoopbackHost(uri.host))) ||
        uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      throw const FormatException('سرور ورود باید HTTPS باشد؛ فقط برای تست، HTTP روی loopback مجاز است.');
    }
  }

  static bool _isLoopbackHost(String host) =>
      host.toLowerCase() == '127.0.0.1' || host.toLowerCase() == 'localhost' || host == '::1';

  static String _randomUrlSafe(int length) {
    final bytes = List<int>.generate(length, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}
