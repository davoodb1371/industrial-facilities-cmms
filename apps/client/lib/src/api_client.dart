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
  static const _demoUsername = 'demo-admin';
  static const _demoPassword = 'Demo-Only-2026!';
  static const _authModeKey = 'ifcmms.session.authMode';
  static const _localDemoAuthMode = 'local-demo';
  static const _manualAuthMode = 'manual';

  static String baseUrl = 'http://127.0.0.1:5080';
  static String bearerToken = '';
  static bool offlineReadOnlyMode = false;
  static bool localDemoMode = false;
  static bool _legacyLocalDemoCandidate = false;

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static void beginReadCycle() => offlineReadOnlyMode = false;

  static Future<void> configure({
    required String url,
    required String token,
    bool localDemo = false,
  }) async {
    baseUrl = url.trim().replaceFirst(RegExp(r'/+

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

  Future<Map<String, dynamic>> installStandardMaintenanceForAsset(
    String assetId,
  ) async => _asMap(await _request(
        'POST',
        '/api/v1/reference-plant/assets/' + assetId + '/install-maintenance',
        body: const {},
      ));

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

  Future<List<Map<String, dynamic>>> listWorkOrders({
    String? assetId,
    bool assignedToMe = false,
    bool includeClosed = false,
  }) {
    final query = <String, String>{
      if (assetId != null) 'assetId': assetId,
      if (assignedToMe) 'assignedToMe': 'true',
      if (includeClosed) 'includeClosed': 'true',
    };
    final suffix = query.isEmpty ? '' : '?' + Uri(queryParameters: query).query;
    return _getList('/api/v1/work-orders' + suffix);
  }

  Future<List<Map<String, dynamic>>> listWorkOrderAssignees() =>
      _getList('/api/v1/work-orders/assignees');

  Future<Map<String, dynamic>> issuePreventivePlanWorkOrder(
    String planId, {
    required int expectedVersion,
  }) async => _asMap(await _request(
        'POST',
        '/api/v1/preventive-maintenance/plans/' + planId + '/issue',
        body: {'expectedVersion': expectedVersion},
      ));

  Future<Map<String, dynamic>> revisePreventivePlanChecklist(
    String planId, {
    required int expectedVersion,
    required List<Map<String, dynamic>> fields,
  }) async => _asMap(await _request(
        'PUT',
        '/api/v1/preventive-maintenance/plans/' + planId + '/checklist',
        body: {
          'expectedVersion': expectedVersion,
          'schema': {'fields': fields},
        },
      ));

  Future<List<Map<String, dynamic>>> listTenantMembers() =>
      _getList('/api/v1/access/members');

  Future<Map<String, dynamic>> saveTenantMember(
    String userId, {
    required String displayName,
    String? email,
    required List<String> roleCodes,
  }) async => _asMap(await _request(
        'PUT',
        '/api/v1/access/members/' + userId,
        body: {
          'displayName': displayName,
          'email': email,
          'roleCodes': roleCodes,
        },
      ));

  Future<void> revokeTenantMember(String userId) async {
    await _request('DELETE', '/api/v1/access/members/' + userId);
  }

  Future<List<Map<String, dynamic>>> listWorkOrderHistory(String workOrderId) =>
      _getList('/api/v1/work-orders/' + workOrderId + '/history');

  Future<List<Map<String, dynamic>>> listFormTemplates({
    bool includeInactive = false,
  }) =>
      _getList(
        '/api/v1/forms/templates' +
            (includeInactive ? '?includeInactive=true' : ''),
      );

  Future<List<Map<String, dynamic>>> listFormSubmissions({
    String? assetId,
    String? workOrderId,
  }) {
    final query = <String, String>{
      if (assetId != null) 'assetId': assetId,
      if (workOrderId != null) 'workOrderId': workOrderId,
    };
    final suffix = query.isEmpty ? '' : '?' + Uri(queryParameters: query).query;
    return _getList('/api/v1/forms/submissions' + suffix);
  }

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

  Future<Map<String, dynamic>> installReferencePlant({
    required String siteId,
    required List<String> familyCodes,
    bool includeMaintenancePlans = true,
    bool includeForms = true,
  }) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/reference-plant/install',
        body: {
          'siteId': siteId,
          'familyCodes': familyCodes,
          'includeMaintenancePlans': includeMaintenancePlans,
          'includeForms': includeForms,
        },
      ));

  Future<Map<String, dynamic>> retireAsset(
    String assetId, {
    required int expectedVersion,
    required String reason,
  }) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/assets/' + assetId + '/retire',
        body: {'expectedVersion': expectedVersion, 'reason': reason},
      ));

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

  Future<Map<String, dynamic>> holdWorkOrder(
    String id, {
    required int expectedVersion,
    required String reason,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/hold',
          body: {
            'expectedVersion': expectedVersion,
            'comment': reason,
          },
        ),
      );

  Future<Map<String, dynamic>> resumeWorkOrder(
    String id, {
    required int expectedVersion,
    required String comment,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/resume',
          body: {
            'expectedVersion': expectedVersion,
            'comment': comment,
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

  Future<Map<String, dynamic>> askMaintenanceAssistant(String message) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/intelligence/assistant',
        body: {'message': message},
      ));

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
    bool allowDemoReauthentication = true,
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

      if (response.statusCode == 401 &&
          allowDemoReauthentication &&
          DemoApiSession.canRefreshLocalDemo) {
        final renewed = await DemoApiSession.refreshLocalDemoSession();
        if (renewed) {
          return await DemoApiSession.client._request(
            method,
            path,
            body: body,
            allowDemoReauthentication: false,
          );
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
    localDemoMode = localDemo;
    _legacyLocalDemoCandidate = false;

    await _secureStorage.write(
      key: 'ifcmms.session.baseUrl',
      value: baseUrl,
    );
    await _secureStorage.write(
      key: _authModeKey,
      value: localDemo ? _localDemoAuthMode : _manualAuthMode,
    );

    // A local-demo JWT is signed with a process-lifetime key by the bundled
    // API. Never persist that short-lived token: the next API launch creates
    // a new key, so restoring the previous token would deterministically 401.
    if (localDemo) {
      await _secureStorage.delete(key: 'ifcmms.session.bearerToken');
    } else {
      await _secureStorage.write(
        key: 'ifcmms.session.bearerToken',
        value: bearerToken,
      );
    }
  }

  static Future<bool> restoreSession() async {
    if (bearerToken.isNotEmpty) return true;
    try {
      final savedUrl =
          await _secureStorage.read(key: 'ifcmms.session.baseUrl');
      final savedAuthMode = await _secureStorage.read(key: _authModeKey);
      final savedToken =
          await _secureStorage.read(key: 'ifcmms.session.bearerToken');

      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        baseUrl = savedUrl.trim().replaceFirst(RegExp(r'/+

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

  Future<Map<String, dynamic>> installStandardMaintenanceForAsset(
    String assetId,
  ) async => _asMap(await _request(
        'POST',
        '/api/v1/reference-plant/assets/' + assetId + '/install-maintenance',
        body: const {},
      ));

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

  Future<List<Map<String, dynamic>>> listWorkOrders({
    String? assetId,
    bool assignedToMe = false,
    bool includeClosed = false,
  }) {
    final query = <String, String>{
      if (assetId != null) 'assetId': assetId,
      if (assignedToMe) 'assignedToMe': 'true',
      if (includeClosed) 'includeClosed': 'true',
    };
    final suffix = query.isEmpty ? '' : '?' + Uri(queryParameters: query).query;
    return _getList('/api/v1/work-orders' + suffix);
  }

  Future<List<Map<String, dynamic>>> listWorkOrderAssignees() =>
      _getList('/api/v1/work-orders/assignees');

  Future<Map<String, dynamic>> issuePreventivePlanWorkOrder(
    String planId, {
    required int expectedVersion,
  }) async => _asMap(await _request(
        'POST',
        '/api/v1/preventive-maintenance/plans/' + planId + '/issue',
        body: {'expectedVersion': expectedVersion},
      ));

  Future<Map<String, dynamic>> revisePreventivePlanChecklist(
    String planId, {
    required int expectedVersion,
    required List<Map<String, dynamic>> fields,
  }) async => _asMap(await _request(
        'PUT',
        '/api/v1/preventive-maintenance/plans/' + planId + '/checklist',
        body: {
          'expectedVersion': expectedVersion,
          'schema': {'fields': fields},
        },
      ));

  Future<List<Map<String, dynamic>>> listTenantMembers() =>
      _getList('/api/v1/access/members');

  Future<Map<String, dynamic>> saveTenantMember(
    String userId, {
    required String displayName,
    String? email,
    required List<String> roleCodes,
  }) async => _asMap(await _request(
        'PUT',
        '/api/v1/access/members/' + userId,
        body: {
          'displayName': displayName,
          'email': email,
          'roleCodes': roleCodes,
        },
      ));

  Future<void> revokeTenantMember(String userId) async {
    await _request('DELETE', '/api/v1/access/members/' + userId);
  }

  Future<List<Map<String, dynamic>>> listWorkOrderHistory(String workOrderId) =>
      _getList('/api/v1/work-orders/' + workOrderId + '/history');

  Future<List<Map<String, dynamic>>> listFormTemplates({
    bool includeInactive = false,
  }) =>
      _getList(
        '/api/v1/forms/templates' +
            (includeInactive ? '?includeInactive=true' : ''),
      );

  Future<List<Map<String, dynamic>>> listFormSubmissions({
    String? assetId,
    String? workOrderId,
  }) {
    final query = <String, String>{
      if (assetId != null) 'assetId': assetId,
      if (workOrderId != null) 'workOrderId': workOrderId,
    };
    final suffix = query.isEmpty ? '' : '?' + Uri(queryParameters: query).query;
    return _getList('/api/v1/forms/submissions' + suffix);
  }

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

  Future<Map<String, dynamic>> installReferencePlant({
    required String siteId,
    required List<String> familyCodes,
    bool includeMaintenancePlans = true,
    bool includeForms = true,
  }) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/reference-plant/install',
        body: {
          'siteId': siteId,
          'familyCodes': familyCodes,
          'includeMaintenancePlans': includeMaintenancePlans,
          'includeForms': includeForms,
        },
      ));

  Future<Map<String, dynamic>> retireAsset(
    String assetId, {
    required int expectedVersion,
    required String reason,
  }) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/assets/' + assetId + '/retire',
        body: {'expectedVersion': expectedVersion, 'reason': reason},
      ));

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

  Future<Map<String, dynamic>> holdWorkOrder(
    String id, {
    required int expectedVersion,
    required String reason,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/hold',
          body: {
            'expectedVersion': expectedVersion,
            'comment': reason,
          },
        ),
      );

  Future<Map<String, dynamic>> resumeWorkOrder(
    String id, {
    required int expectedVersion,
    required String comment,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/resume',
          body: {
            'expectedVersion': expectedVersion,
            'comment': comment,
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

  Future<Map<String, dynamic>> askMaintenanceAssistant(String message) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/intelligence/assistant',
        body: {'message': message},
      ));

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

      localDemoMode = savedAuthMode == _localDemoAuthMode;
      // Previous DABERIA builds did not store an auth-mode marker. On Windows,
      // treat a legacy token for the bundled loopback API as a demo candidate
      // so a token signed before an API restart can be replaced automatically.
      _legacyLocalDemoCandidate = savedAuthMode == null &&
          savedToken != null &&
          savedToken.trim().isNotEmpty &&
          _isBundledWindowsApi(baseUrl);

      if (localDemoMode) {
        return refreshLocalDemoSession();
      }

      if (savedToken == null || savedToken.trim().isEmpty) return false;
      bearerToken = savedToken;
      return true;
    } catch (_) {
      bearerToken = '';
      localDemoMode = false;
      _legacyLocalDemoCandidate = false;
      return false;
    }
  }

  static bool get canRefreshLocalDemo =>
      localDemoMode || _legacyLocalDemoCandidate;

  static bool _isBundledWindowsApi(String url) {
    if (!Platform.isWindows) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        (host == '127.0.0.1' || host == 'localhost' || host == '::1');
  }

  static Future<bool> refreshLocalDemoSession() async {
    if (!canRefreshLocalDemo) return false;
    try {
      final token = await requestDevelopmentToken(
        baseUrl: baseUrl,
        username: _demoUsername,
        password: _demoPassword,
      );
      bearerToken = token;
      localDemoMode = true;
      _legacyLocalDemoCandidate = false;
      await _secureStorage.write(
        key: _authModeKey,
        value: _localDemoAuthMode,
      );
      await _secureStorage.delete(key: 'ifcmms.session.bearerToken');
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

  Future<Map<String, dynamic>> installStandardMaintenanceForAsset(
    String assetId,
  ) async => _asMap(await _request(
        'POST',
        '/api/v1/reference-plant/assets/' + assetId + '/install-maintenance',
        body: const {},
      ));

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

  Future<List<Map<String, dynamic>>> listWorkOrders({
    String? assetId,
    bool assignedToMe = false,
    bool includeClosed = false,
  }) {
    final query = <String, String>{
      if (assetId != null) 'assetId': assetId,
      if (assignedToMe) 'assignedToMe': 'true',
      if (includeClosed) 'includeClosed': 'true',
    };
    final suffix = query.isEmpty ? '' : '?' + Uri(queryParameters: query).query;
    return _getList('/api/v1/work-orders' + suffix);
  }

  Future<List<Map<String, dynamic>>> listWorkOrderAssignees() =>
      _getList('/api/v1/work-orders/assignees');

  Future<Map<String, dynamic>> issuePreventivePlanWorkOrder(
    String planId, {
    required int expectedVersion,
  }) async => _asMap(await _request(
        'POST',
        '/api/v1/preventive-maintenance/plans/' + planId + '/issue',
        body: {'expectedVersion': expectedVersion},
      ));

  Future<Map<String, dynamic>> revisePreventivePlanChecklist(
    String planId, {
    required int expectedVersion,
    required List<Map<String, dynamic>> fields,
  }) async => _asMap(await _request(
        'PUT',
        '/api/v1/preventive-maintenance/plans/' + planId + '/checklist',
        body: {
          'expectedVersion': expectedVersion,
          'schema': {'fields': fields},
        },
      ));

  Future<List<Map<String, dynamic>>> listTenantMembers() =>
      _getList('/api/v1/access/members');

  Future<Map<String, dynamic>> saveTenantMember(
    String userId, {
    required String displayName,
    String? email,
    required List<String> roleCodes,
  }) async => _asMap(await _request(
        'PUT',
        '/api/v1/access/members/' + userId,
        body: {
          'displayName': displayName,
          'email': email,
          'roleCodes': roleCodes,
        },
      ));

  Future<void> revokeTenantMember(String userId) async {
    await _request('DELETE', '/api/v1/access/members/' + userId);
  }

  Future<List<Map<String, dynamic>>> listWorkOrderHistory(String workOrderId) =>
      _getList('/api/v1/work-orders/' + workOrderId + '/history');

  Future<List<Map<String, dynamic>>> listFormTemplates({
    bool includeInactive = false,
  }) =>
      _getList(
        '/api/v1/forms/templates' +
            (includeInactive ? '?includeInactive=true' : ''),
      );

  Future<List<Map<String, dynamic>>> listFormSubmissions({
    String? assetId,
    String? workOrderId,
  }) {
    final query = <String, String>{
      if (assetId != null) 'assetId': assetId,
      if (workOrderId != null) 'workOrderId': workOrderId,
    };
    final suffix = query.isEmpty ? '' : '?' + Uri(queryParameters: query).query;
    return _getList('/api/v1/forms/submissions' + suffix);
  }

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

  Future<Map<String, dynamic>> installReferencePlant({
    required String siteId,
    required List<String> familyCodes,
    bool includeMaintenancePlans = true,
    bool includeForms = true,
  }) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/reference-plant/install',
        body: {
          'siteId': siteId,
          'familyCodes': familyCodes,
          'includeMaintenancePlans': includeMaintenancePlans,
          'includeForms': includeForms,
        },
      ));

  Future<Map<String, dynamic>> retireAsset(
    String assetId, {
    required int expectedVersion,
    required String reason,
  }) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/assets/' + assetId + '/retire',
        body: {'expectedVersion': expectedVersion, 'reason': reason},
      ));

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

  Future<Map<String, dynamic>> holdWorkOrder(
    String id, {
    required int expectedVersion,
    required String reason,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/hold',
          body: {
            'expectedVersion': expectedVersion,
            'comment': reason,
          },
        ),
      );

  Future<Map<String, dynamic>> resumeWorkOrder(
    String id, {
    required int expectedVersion,
    required String comment,
  }) async =>
      _asMap(
        await _request(
          'POST',
          '/api/v1/work-orders/' + id + '/resume',
          body: {
            'expectedVersion': expectedVersion,
            'comment': comment,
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

  Future<Map<String, dynamic>> askMaintenanceAssistant(String message) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/intelligence/assistant',
        body: {'message': message},
      ));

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
