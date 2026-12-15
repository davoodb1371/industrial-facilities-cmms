import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class DemoApiSession {
  static const demoUserId = '99999999-9999-4999-8999-999999999999';

  static String baseUrl = 'http://127.0.0.1:5080';
  static String bearerToken = '';
  static bool offlineReadOnlyMode = false;

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static void beginReadCycle() => offlineReadOnlyMode = false;

  static Future<void> configure({
    required String url,
    required String token,
  }) async {
    baseUrl = url.trim().replaceFirst(RegExp(r'/+$'), '');
    bearerToken = token.trim();
    offlineReadOnlyMode = false;
    await _secureStorage.write(
      key: 'ifcmms.session.baseUrl',
      value: baseUrl,
    );
    await _secureStorage.write(
      key: 'ifcmms.session.bearerToken',
      value: bearerToken,
    );
  }

  static Future<bool> restoreSession() async {
    if (bearerToken.isNotEmpty) return true;
    try {
      final savedToken =
          await _secureStorage.read(key: 'ifcmms.session.bearerToken');
      final savedUrl =
          await _secureStorage.read(key: 'ifcmms.session.baseUrl');
      if (savedToken == null || savedToken.trim().isEmpty) return false;
      bearerToken = savedToken;
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        baseUrl = savedUrl.trim().replaceFirst(RegExp(r'/+$'), '');
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static PreventiveMaintenanceApiClient get client =>
      PreventiveMaintenanceApiClient(
        baseUrl: baseUrl,
        bearerToken: bearerToken,
      );
}

class PreventiveMaintenanceApiClient {
  PreventiveMaintenanceApiClient({
    required String baseUrl,
    required this.bearerToken,
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  final String baseUrl;
  final String bearerToken;

  Future<List<Map<String, dynamic>>> listPlans() =>
      _getList('/api/v1/preventive-maintenance/plans');

  Future<List<Map<String, dynamic>>> listDuePlans() =>
      _getList('/api/v1/preventive-maintenance/plans/due');

  Future<List<Map<String, dynamic>>> listAssets() =>
      _getList('/api/v1/preventive-maintenance/assets');

  Future<List<Map<String, dynamic>>> listSites() =>
      _getList('/api/v1/sites');

  Future<List<Map<String, dynamic>>> listFunctionalLocations(
    String siteId,
  ) =>
      _getList('/api/v1/sites/' + siteId + '/locations');

  Future<Map<String, dynamic>> createFunctionalLocation(
    String siteId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/sites/' + siteId + '/locations',
        body: body,
      ));

  Future<List<Map<String, dynamic>>> listAssetFamilies() =>
      _getList('/api/v1/asset-families');

  Future<Map<String, dynamic>> createAssetFamily(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/asset-families', body: body));

  Future<List<Map<String, dynamic>>> listAssetTypes(String familyId) =>
      _getList('/api/v1/asset-families/' + familyId + '/types');

  Future<Map<String, dynamic>> createAssetType(
    String familyId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/asset-families/' + familyId + '/types',
        body: body,
      ));

  Future<List<Map<String, dynamic>>> listAssetRegistry() =>
      _getList('/api/v1/assets');

  Future<List<Map<String, dynamic>>> listWorkOrders() =>
      _getList('/api/v1/work-orders');

  Future<List<Map<String, dynamic>>> listFormTemplates() =>
      _getList('/api/v1/forms/templates');

  Future<List<Map<String, dynamic>>> listFormSubmissions() =>
      _getList('/api/v1/forms/submissions');

  Future<Map<String, dynamic>> createFormTemplate(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/forms/templates', body: body));

  Future<Map<String, dynamic>> createFormSubmission(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/forms/submissions', body: body));

  Future<List<Map<String, dynamic>>> getHistory(String planId) =>
      _getList('/api/v1/preventive-maintenance/plans/' + planId + '/history');

  Future<Map<String, dynamic>> createPlan(Map<String, dynamic> body) async {
    return _asMap(
      await _request(
        'POST',
        '/api/v1/preventive-maintenance/plans',
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> updatePlan(
    String planId,
    Map<String, dynamic> body,
  ) async {
    return _asMap(
      await _request(
        'PUT',
        '/api/v1/preventive-maintenance/plans/' + planId,
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> createAsset(Map<String, dynamic> body) async =>
      _asMap(await _request('POST', '/api/v1/assets', body: body));

  Future<Map<String, dynamic>> createWorkOrder(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/work-orders', body: body));

  Future<Map<String, dynamic>> assignWorkOrder(
    String id, {
    required String assignedToUserId,
    required int expectedVersion,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/assign',
          body: {
            'assignedToUserId': assignedToUserId,
            'expectedVersion': expectedVersion,
            'comment': 'Assigned from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> startWorkOrder(
    String id, {
    required int expectedVersion,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/start',
          body: {
            'expectedVersion': expectedVersion,
            'comment': 'Started from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> completeWorkOrder(
    String id, {
    required int expectedVersion,
    required String workPerformed,
    required int actualDurationMinutes,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/complete',
          body: {
            'expectedVersion': expectedVersion,
            'workPerformed': workPerformed,
            'actualDurationMinutes': actualDurationMinutes,
            'comment': 'Completed from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> generateDue() async {
    return _asMap(
      await _request('POST', '/api/v1/preventive-maintenance/generate-due'),
    );
  }

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final accountFingerprint =
        sha256.convert(utf8.encode(bearerToken)).toString().substring(0, 24);
    final resourceFingerprint =
        sha256.convert(utf8.encode(baseUrl + '|' + path)).toString();
    final cacheKey = 'ifcmms.list.' + accountFingerprint + '.' + resourceFingerprint;
    try {
      final value = await _request('GET', path);
      if (value is! List) {
        throw const FormatException('پاسخ سرور در قالب فهرست نیست.');
      }
      final items = value
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      try {
        await const FlutterSecureStorage().write(key: cacheKey, value: jsonEncode(items));
      } catch (_) {
        // A cache write failure must not make a successful online read fail.
      }
      return items;
    } catch (error) {
      if (error is ApiException) rethrow;
      try {
        final cachedJson = await const FlutterSecureStorage().read(key: cacheKey);
        if (cachedJson != null) {
          final cached = jsonDecode(cachedJson);
          if (cached is List) {
            DemoApiSession.offlineReadOnlyMode = true;
            return cached
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
          }
        }
      } catch (_) {
        // Preserve the original network/decoding error when no valid cache exists.
      }
      rethrow;
    }
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('پاسخ سرور در قالب شیء JSON نیست.');
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(baseUrl + path);
    if (!uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException(
        'آدرس سرویس باید یک نشانی HTTP یا HTTPS معتبر باشد.',
      );
    }
    if (bearerToken.trim().isEmpty) {
      throw const FormatException('توکن دسترسی وارد نشده است.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ' + bearerToken.trim(),
      );
      if (body != null) {
        request.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final responseText = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      Object? decoded;
      if (responseText.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(responseText);
        } on FormatException {
          decoded = responseText;
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        var message = 'خطای سرویس (' + response.statusCode.toString() + ')';
        if (decoded is Map) {
          message =
              (decoded['error'] ??
                      decoded['detail'] ??
                      decoded['title'] ??
                      message)
                  .toString();
          if (decoded['errors'] is Map) {
            final errors = decoded['errors'] as Map;
            final details = errors.values
                .expand((value) => value is List ? value : [value])
                .join('\n');
            if (details.isNotEmpty) message = details;
          }
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
        throw ApiException(response.statusCode, message);
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }
}

Future<String> requestDevelopmentToken({
  required String baseUrl,
  required String username,
  required String password,
}) async {
  final normalizedBaseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.parse(normalizedBaseUrl + '/api/v1/dev-auth/login');
  if (!uri.hasScheme ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const FormatException(
      'آدرس سرویس باید یک نشانی HTTP یا HTTPS معتبر باشد.',
    );
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client
        .postUrl(uri)
        .timeout(const Duration(seconds: 25));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/json; charset=utf-8',
    );
    request.write(jsonEncode({'username': username, 'password': password}));

    final response = await request.close().timeout(const Duration(seconds: 30));
    final responseText = await utf8.decoder
        .bind(response)
        .join()
        .timeout(const Duration(seconds: 30));

    Object? decoded;
    if (responseText.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(responseText);
      } on FormatException {
        decoded = responseText;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message =
          'ورود دمو ناموفق بود (' + response.statusCode.toString() + ').';
      if (response.statusCode == 401) {
        message = 'نام کاربری یا رمز عبور مدیر نمونه صحیح نیست.';
      } else if (response.statusCode == 404) {
        message =
            'ورود دمو روی این سرور فعال نیست؛ از اتصال با توکن دستی استفاده کنید.';
      } else if (decoded is Map) {
        message = (decoded['detail'] ?? decoded['title'] ?? message).toString();
      }
      throw ApiException(response.statusCode, message);
    }

    if (decoded is Map && decoded['accessToken'] is String) {
      return decoded['accessToken'] as String;
    }
    throw const FormatException('پاسخ ورود سرور فاقد توکن دسترسی معتبر است.');
  } finally {
    client.close(force: true);
  }
}
), '');
    bearerToken = token.trim();
    offlineReadOnlyMode = false;
    await _secureStorage.write(key: 'ifcmms.session.baseUrl', value: baseUrl);
    await _secureStorage.write(key: 'ifcmms.session.bearerToken', value: bearerToken);
  }

  static Future<bool> restoreSession() async {
    if (bearerToken.isNotEmpty) return true;
    try {
      final savedToken = await _secureStorage.read(key: 'ifcmms.session.bearerToken');
      final savedUrl = await _secureStorage.read(key: 'ifcmms.session.baseUrl');
      if (savedToken == null || savedToken.trim().isEmpty) return false;
      bearerToken = savedToken;
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        baseUrl = savedUrl.trim().replaceFirst(RegExp(r'/+

  static PreventiveMaintenanceApiClient get client =>
      PreventiveMaintenanceApiClient(
        baseUrl: baseUrl,
        bearerToken: bearerToken,
      );
}

class PreventiveMaintenanceApiClient {
  PreventiveMaintenanceApiClient({
    required String baseUrl,
    required this.bearerToken,
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  final String baseUrl;
  final String bearerToken;

  Future<List<Map<String, dynamic>>> listPlans() =>
      _getList('/api/v1/preventive-maintenance/plans');

  Future<List<Map<String, dynamic>>> listDuePlans() =>
      _getList('/api/v1/preventive-maintenance/plans/due');

  Future<List<Map<String, dynamic>>> listAssets() =>
      _getList('/api/v1/preventive-maintenance/assets');

  Future<List<Map<String, dynamic>>> listSites() =>
      _getList('/api/v1/sites');

  Future<List<Map<String, dynamic>>> listFunctionalLocations(
    String siteId,
  ) =>
      _getList('/api/v1/sites/' + siteId + '/locations');

  Future<Map<String, dynamic>> createFunctionalLocation(
    String siteId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/sites/' + siteId + '/locations',
        body: body,
      ));

  Future<List<Map<String, dynamic>>> listAssetFamilies() =>
      _getList('/api/v1/asset-families');

  Future<Map<String, dynamic>> createAssetFamily(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/asset-families', body: body));

  Future<List<Map<String, dynamic>>> listAssetTypes(String familyId) =>
      _getList('/api/v1/asset-families/' + familyId + '/types');

  Future<Map<String, dynamic>> createAssetType(
    String familyId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/asset-families/' + familyId + '/types',
        body: body,
      ));

  Future<List<Map<String, dynamic>>> listAssetRegistry() =>
      _getList('/api/v1/assets');

  Future<List<Map<String, dynamic>>> listWorkOrders() =>
      _getList('/api/v1/work-orders');

  Future<List<Map<String, dynamic>>> listFormTemplates() =>
      _getList('/api/v1/forms/templates');

  Future<List<Map<String, dynamic>>> listFormSubmissions() =>
      _getList('/api/v1/forms/submissions');

  Future<Map<String, dynamic>> createFormTemplate(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/forms/templates', body: body));

  Future<Map<String, dynamic>> createFormSubmission(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/forms/submissions', body: body));

  Future<List<Map<String, dynamic>>> getHistory(String planId) =>
      _getList('/api/v1/preventive-maintenance/plans/' + planId + '/history');

  Future<Map<String, dynamic>> createPlan(Map<String, dynamic> body) async {
    return _asMap(
      await _request(
        'POST',
        '/api/v1/preventive-maintenance/plans',
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> updatePlan(
    String planId,
    Map<String, dynamic> body,
  ) async {
    return _asMap(
      await _request(
        'PUT',
        '/api/v1/preventive-maintenance/plans/' + planId,
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> createAsset(Map<String, dynamic> body) async =>
      _asMap(await _request('POST', '/api/v1/assets', body: body));

  Future<Map<String, dynamic>> createWorkOrder(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/work-orders', body: body));

  Future<Map<String, dynamic>> assignWorkOrder(
    String id, {
    required String assignedToUserId,
    required int expectedVersion,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/assign',
          body: {
            'assignedToUserId': assignedToUserId,
            'expectedVersion': expectedVersion,
            'comment': 'Assigned from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> startWorkOrder(
    String id, {
    required int expectedVersion,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/start',
          body: {
            'expectedVersion': expectedVersion,
            'comment': 'Started from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> completeWorkOrder(
    String id, {
    required int expectedVersion,
    required String workPerformed,
    required int actualDurationMinutes,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/complete',
          body: {
            'expectedVersion': expectedVersion,
            'workPerformed': workPerformed,
            'actualDurationMinutes': actualDurationMinutes,
            'comment': 'Completed from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> generateDue() async {
    return _asMap(
      await _request('POST', '/api/v1/preventive-maintenance/generate-due'),
    );
  }

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final accountFingerprint =
        sha256.convert(utf8.encode(bearerToken)).toString().substring(0, 24);
    final resourceFingerprint =
        sha256.convert(utf8.encode(baseUrl + '|' + path)).toString();
    final cacheKey = 'ifcmms.list.' + accountFingerprint + '.' + resourceFingerprint;
    try {
      final value = await _request('GET', path);
      if (value is! List) {
        throw const FormatException('پاسخ سرور در قالب فهرست نیست.');
      }
      final items = value
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      try {
        await const FlutterSecureStorage().write(key: cacheKey, value: jsonEncode(items));
      } catch (_) {
        // A cache write failure must not make a successful online read fail.
      }
      return items;
    } catch (error) {
      if (error is ApiException) rethrow;
      try {
        final cachedJson = await const FlutterSecureStorage().read(key: cacheKey);
        if (cachedJson != null) {
          final cached = jsonDecode(cachedJson);
          if (cached is List) {
            DemoApiSession.offlineReadOnlyMode = true;
            return cached
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
          }
        }
      } catch (_) {
        // Preserve the original network/decoding error when no valid cache exists.
      }
      rethrow;
    }
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('پاسخ سرور در قالب شیء JSON نیست.');
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(baseUrl + path);
    if (!uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException(
        'آدرس سرویس باید یک نشانی HTTP یا HTTPS معتبر باشد.',
      );
    }
    if (bearerToken.trim().isEmpty) {
      throw const FormatException('توکن دسترسی وارد نشده است.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ' + bearerToken.trim(),
      );
      if (body != null) {
        request.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final responseText = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      Object? decoded;
      if (responseText.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(responseText);
        } on FormatException {
          decoded = responseText;
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        var message = 'خطای سرویس (' + response.statusCode.toString() + ')';
        if (decoded is Map) {
          message =
              (decoded['error'] ??
                      decoded['detail'] ??
                      decoded['title'] ??
                      message)
                  .toString();
          if (decoded['errors'] is Map) {
            final errors = decoded['errors'] as Map;
            final details = errors.values
                .expand((value) => value is List ? value : [value])
                .join('\n');
            if (details.isNotEmpty) message = details;
          }
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
        throw ApiException(response.statusCode, message);
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }
}

Future<String> requestDevelopmentToken({
  required String baseUrl,
  required String username,
  required String password,
}) async {
  final normalizedBaseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.parse(normalizedBaseUrl + '/api/v1/dev-auth/login');
  if (!uri.hasScheme ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const FormatException(
      'آدرس سرویس باید یک نشانی HTTP یا HTTPS معتبر باشد.',
    );
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client
        .postUrl(uri)
        .timeout(const Duration(seconds: 25));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/json; charset=utf-8',
    );
    request.write(jsonEncode({'username': username, 'password': password}));

    final response = await request.close().timeout(const Duration(seconds: 30));
    final responseText = await utf8.decoder
        .bind(response)
        .join()
        .timeout(const Duration(seconds: 30));

    Object? decoded;
    if (responseText.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(responseText);
      } on FormatException {
        decoded = responseText;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message =
          'ورود دمو ناموفق بود (' + response.statusCode.toString() + ').';
      if (response.statusCode == 401) {
        message = 'نام کاربری یا رمز عبور مدیر نمونه صحیح نیست.';
      } else if (response.statusCode == 404) {
        message =
            'ورود دمو روی این سرور فعال نیست؛ از اتصال با توکن دستی استفاده کنید.';
      } else if (decoded is Map) {
        message = (decoded['detail'] ?? decoded['title'] ?? message).toString();
      }
      throw ApiException(response.statusCode, message);
    }

    if (decoded is Map && decoded['accessToken'] is String) {
      return decoded['accessToken'] as String;
    }
    throw const FormatException('پاسخ ورود سرور فاقد توکن دسترسی معتبر است.');
  } finally {
    client.close(force: true);
  }
}
), '');
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static PreventiveMaintenanceApiClient get client =>
      PreventiveMaintenanceApiClient(
        baseUrl: baseUrl,
        bearerToken: bearerToken,
      );
}

class PreventiveMaintenanceApiClient {
  PreventiveMaintenanceApiClient({
    required String baseUrl,
    required this.bearerToken,
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  final String baseUrl;
  final String bearerToken;

  Future<List<Map<String, dynamic>>> listPlans() =>
      _getList('/api/v1/preventive-maintenance/plans');

  Future<List<Map<String, dynamic>>> listDuePlans() =>
      _getList('/api/v1/preventive-maintenance/plans/due');

  Future<List<Map<String, dynamic>>> listAssets() =>
      _getList('/api/v1/preventive-maintenance/assets');

  Future<List<Map<String, dynamic>>> listSites() =>
      _getList('/api/v1/sites');

  Future<List<Map<String, dynamic>>> listFunctionalLocations(
    String siteId,
  ) =>
      _getList('/api/v1/sites/' + siteId + '/locations');

  Future<Map<String, dynamic>> createFunctionalLocation(
    String siteId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/sites/' + siteId + '/locations',
        body: body,
      ));

  Future<List<Map<String, dynamic>>> listAssetFamilies() =>
      _getList('/api/v1/asset-families');

  Future<Map<String, dynamic>> createAssetFamily(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/asset-families', body: body));

  Future<List<Map<String, dynamic>>> listAssetTypes(String familyId) =>
      _getList('/api/v1/asset-families/' + familyId + '/types');

  Future<Map<String, dynamic>> createAssetType(
    String familyId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/asset-families/' + familyId + '/types',
        body: body,
      ));

  Future<List<Map<String, dynamic>>> listAssetRegistry() =>
      _getList('/api/v1/assets');

  Future<List<Map<String, dynamic>>> listWorkOrders() =>
      _getList('/api/v1/work-orders');

  Future<List<Map<String, dynamic>>> listFormTemplates() =>
      _getList('/api/v1/forms/templates');

  Future<List<Map<String, dynamic>>> listFormSubmissions() =>
      _getList('/api/v1/forms/submissions');

  Future<Map<String, dynamic>> createFormTemplate(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/forms/templates', body: body));

  Future<Map<String, dynamic>> createFormSubmission(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/forms/submissions', body: body));

  Future<List<Map<String, dynamic>>> getHistory(String planId) =>
      _getList('/api/v1/preventive-maintenance/plans/' + planId + '/history');

  Future<Map<String, dynamic>> createPlan(Map<String, dynamic> body) async {
    return _asMap(
      await _request(
        'POST',
        '/api/v1/preventive-maintenance/plans',
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> updatePlan(
    String planId,
    Map<String, dynamic> body,
  ) async {
    return _asMap(
      await _request(
        'PUT',
        '/api/v1/preventive-maintenance/plans/' + planId,
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> createAsset(Map<String, dynamic> body) async =>
      _asMap(await _request('POST', '/api/v1/assets', body: body));

  Future<Map<String, dynamic>> createWorkOrder(
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request('POST', '/api/v1/work-orders', body: body));

  Future<Map<String, dynamic>> assignWorkOrder(
    String id, {
    required String assignedToUserId,
    required int expectedVersion,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/assign',
          body: {
            'assignedToUserId': assignedToUserId,
            'expectedVersion': expectedVersion,
            'comment': 'Assigned from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> startWorkOrder(
    String id, {
    required int expectedVersion,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/start',
          body: {
            'expectedVersion': expectedVersion,
            'comment': 'Started from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> completeWorkOrder(
    String id, {
    required int expectedVersion,
    required String workPerformed,
    required int actualDurationMinutes,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/complete',
          body: {
            'expectedVersion': expectedVersion,
            'workPerformed': workPerformed,
            'actualDurationMinutes': actualDurationMinutes,
            'comment': 'Completed from demo client',
          },
        ),
      );

  Future<Map<String, dynamic>> generateDue() async {
    return _asMap(
      await _request('POST', '/api/v1/preventive-maintenance/generate-due'),
    );
  }

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final accountFingerprint =
        sha256.convert(utf8.encode(bearerToken)).toString().substring(0, 24);
    final resourceFingerprint =
        sha256.convert(utf8.encode(baseUrl + '|' + path)).toString();
    final cacheKey = 'ifcmms.list.' + accountFingerprint + '.' + resourceFingerprint;
    try {
      final value = await _request('GET', path);
      if (value is! List) {
        throw const FormatException('پاسخ سرور در قالب فهرست نیست.');
      }
      final items = value
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      try {
        await const FlutterSecureStorage().write(key: cacheKey, value: jsonEncode(items));
      } catch (_) {
        // A cache write failure must not make a successful online read fail.
      }
      return items;
    } catch (error) {
      if (error is ApiException) rethrow;
      try {
        final cachedJson = await const FlutterSecureStorage().read(key: cacheKey);
        if (cachedJson != null) {
          final cached = jsonDecode(cachedJson);
          if (cached is List) {
            DemoApiSession.offlineReadOnlyMode = true;
            return cached
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
          }
        }
      } catch (_) {
        // Preserve the original network/decoding error when no valid cache exists.
      }
      rethrow;
    }
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('پاسخ سرور در قالب شیء JSON نیست.');
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(baseUrl + path);
    if (!uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException(
        'آدرس سرویس باید یک نشانی HTTP یا HTTPS معتبر باشد.',
      );
    }
    if (bearerToken.trim().isEmpty) {
      throw const FormatException('توکن دسترسی وارد نشده است.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ' + bearerToken.trim(),
      );
      if (body != null) {
        request.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final responseText = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      Object? decoded;
      if (responseText.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(responseText);
        } on FormatException {
          decoded = responseText;
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        var message = 'خطای سرویس (' + response.statusCode.toString() + ')';
        if (decoded is Map) {
          message =
              (decoded['error'] ??
                      decoded['detail'] ??
                      decoded['title'] ??
                      message)
                  .toString();
          if (decoded['errors'] is Map) {
            final errors = decoded['errors'] as Map;
            final details = errors.values
                .expand((value) => value is List ? value : [value])
                .join('\n');
            if (details.isNotEmpty) message = details;
          }
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
        throw ApiException(response.statusCode, message);
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }
}

Future<String> requestDevelopmentToken({
  required String baseUrl,
  required String username,
  required String password,
}) async {
  final normalizedBaseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.parse(normalizedBaseUrl + '/api/v1/dev-auth/login');
  if (!uri.hasScheme ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const FormatException(
      'آدرس سرویس باید یک نشانی HTTP یا HTTPS معتبر باشد.',
    );
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client
        .postUrl(uri)
        .timeout(const Duration(seconds: 25));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/json; charset=utf-8',
    );
    request.write(jsonEncode({'username': username, 'password': password}));

    final response = await request.close().timeout(const Duration(seconds: 30));
    final responseText = await utf8.decoder
        .bind(response)
        .join()
        .timeout(const Duration(seconds: 30));

    Object? decoded;
    if (responseText.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(responseText);
      } on FormatException {
        decoded = responseText;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message =
          'ورود دمو ناموفق بود (' + response.statusCode.toString() + ').';
      if (response.statusCode == 401) {
        message = 'نام کاربری یا رمز عبور مدیر نمونه صحیح نیست.';
      } else if (response.statusCode == 404) {
        message =
            'ورود دمو روی این سرور فعال نیست؛ از اتصال با توکن دستی استفاده کنید.';
      } else if (decoded is Map) {
        message = (decoded['detail'] ?? decoded['title'] ?? message).toString();
      }
      throw ApiException(response.statusCode, message);
    }

    if (decoded is Map && decoded['accessToken'] is String) {
      return decoded['accessToken'] as String;
    }
    throw const FormatException('پاسخ ورود سرور فاقد توکن دسترسی معتبر است.');
  } finally {
    client.close(force: true);
  }
}
