import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'offline_operation_queue.dart';
import 'oidc_auth_service.dart';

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
  static const _demoTenantId = '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001';
  static const _authModeKey = 'ifcmms.session.authMode';
  static const _localDemoAuthMode = 'local-demo';
  static const _manualAuthMode = 'manual';
  static const _oidcAuthMode = 'oidc';
  static const _refreshTokenKey = 'ifcmms.session.refreshToken';
  static const _identityTokenKey = 'ifcmms.session.identityToken';
  static const _oidcIssuerKey = 'ifcmms.session.oidcIssuer';
  static const _accessTokenExpiryKey = 'ifcmms.session.accessTokenExpiry';
  static const _identityUserIdKey = 'ifcmms.session.identityUserId';
  static const _identityTenantIdKey = 'ifcmms.session.identityTenantId';

  static String baseUrl = 'http://127.0.0.1:5080';
  static String bearerToken = '';
  static bool offlineReadOnlyMode = false;
  static bool localDemoMode = false;
  static bool oidcMode = false;
  static String oidcIssuer = '';
  static String refreshToken = '';
  static String identityToken = '';
  static DateTime? accessTokenExpiresAtUtc;
  static String cacheUserId = '';
  static String cacheTenantId = '';
  static bool _legacyLocalDemoCandidate = false;

  static String? get offlineSessionScope {
    if (oidcMode) {
      if (cacheUserId.isEmpty || cacheTenantId.isEmpty) return null;
      return sha256
          .convert(utf8.encode(baseUrl + '|' + cacheTenantId + '|' + cacheUserId))
          .toString();
    }
    return offlineSessionScopeFor(baseUrl, bearerToken);
  }

  /// Returns a stable local cache namespace for the same API, tenant and user.
  /// JWT timestamps, token IDs and signatures intentionally do not affect it.
  static String? offlineSessionScopeFor(String url, String token) {
    try {
      final parts = token.trim().split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map) return null;
      final subject = payload['sub']?.toString();
      final tenant = payload['tenant_id']?.toString();
      if (subject == null || subject.isEmpty || tenant == null || tenant.isEmpty) {
        return null;
      }
      final normalizedUrl = url.trim().replaceFirst(RegExp(r'/+$'), '');
      return sha256
          .convert(utf8.encode(normalizedUrl + '|' + tenant + '|' + subject))
          .toString();
    } catch (_) {
      return null;
    }
  }

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static void beginReadCycle() => offlineReadOnlyMode = false;

  static Future<void> configure({
    required String url,
    required String token,
    bool localDemo = false,
  }) async {
    baseUrl = url.trim().replaceFirst(RegExp(r'/+$'), '');
    bearerToken = token.trim();
    offlineReadOnlyMode = false;
    localDemoMode = localDemo;
    oidcMode = false;
    oidcIssuer = '';
    refreshToken = '';
    identityToken = '';
    accessTokenExpiresAtUtc = null;
    cacheUserId = '';
    cacheTenantId = '';
    _legacyLocalDemoCandidate = false;
    await _secureStorage.delete(key: _refreshTokenKey);
    await _secureStorage.delete(key: _identityTokenKey);
    await _secureStorage.delete(key: _oidcIssuerKey);
    await _secureStorage.delete(key: _accessTokenExpiryKey);
    await _secureStorage.delete(key: _identityUserIdKey);
    await _secureStorage.delete(key: _identityTenantIdKey);
    await _secureStorage.write(key: 'ifcmms.session.baseUrl', value: baseUrl);
    await _secureStorage.write(key: _authModeKey, value: localDemo ? _localDemoAuthMode : _manualAuthMode);
    if (localDemo) {
      await _secureStorage.delete(key: 'ifcmms.session.bearerToken');
    } else {
      await _secureStorage.write(key: 'ifcmms.session.bearerToken', value: bearerToken);
    }
  }

  static Future<bool> restoreSession() async {
    if (bearerToken.isNotEmpty) return true;
    try {
      final savedUrl = await _secureStorage.read(key: 'ifcmms.session.baseUrl');
      final savedAuthMode = await _secureStorage.read(key: _authModeKey);
      final savedToken = await _secureStorage.read(key: 'ifcmms.session.bearerToken');
      final savedRefreshToken = await _secureStorage.read(key: _refreshTokenKey);
      final savedIdentityToken = await _secureStorage.read(key: _identityTokenKey);
      final savedIssuer = await _secureStorage.read(key: _oidcIssuerKey);
      final savedExpiry = await _secureStorage.read(key: _accessTokenExpiryKey);
      final savedIdentityUserId = await _secureStorage.read(key: _identityUserIdKey);
      final savedIdentityTenantId = await _secureStorage.read(key: _identityTenantIdKey);
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        baseUrl = savedUrl.trim().replaceFirst(RegExp(r'/+$'), '');
      }
      localDemoMode = savedAuthMode == _localDemoAuthMode;
      oidcMode = savedAuthMode == _oidcAuthMode;
      _legacyLocalDemoCandidate = savedAuthMode == null &&
          savedToken != null &&
          _isBundledWindowsApi(baseUrl) &&
          _looksLikeLegacyDemoToken(savedToken);
      if (localDemoMode) return await refreshLocalDemoSession();
      if (oidcMode) {
        oidcIssuer = savedIssuer?.trim() ?? (baseUrl + '/');
        refreshToken = savedRefreshToken?.trim() ?? '';
        identityToken = savedIdentityToken?.trim() ?? '';
        cacheUserId = savedIdentityUserId?.trim() ?? '';
        cacheTenantId = savedIdentityTenantId?.trim() ?? '';
        accessTokenExpiresAtUtc = DateTime.tryParse(savedExpiry ?? '')?.toUtc();
        bearerToken = savedToken?.trim() ?? '';
        if (refreshToken.isEmpty) return false;
        final expiresSoon = accessTokenExpiresAtUtc == null ||
            accessTokenExpiresAtUtc!.isBefore(DateTime.now().toUtc().add(const Duration(minutes: 2)));
        if (bearerToken.isEmpty || expiresSoon) return await refreshOidcSession();
        return true;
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

  static bool get canRefreshLocalDemo => localDemoMode || _legacyLocalDemoCandidate;
  static bool canUseLocalDemoAt(String value) => _isBundledWindowsApi(value);

  static Future<void> configureOidc({
    required String issuer,
    required DaberiaOidcTokens tokens,
  }) async {
    final normalizedIssuer = issuer.trim().replaceFirst(RegExp(r'/+
    bearerToken = tokens.accessToken;
    refreshToken = tokens.refreshToken;
    identityToken = tokens.identityToken ?? '';
    cacheUserId = sessionIdentity['userId']!;
    cacheTenantId = sessionIdentity['tenantId']!;
    oidcIssuer = '$normalizedIssuer/';
    accessTokenExpiresAtUtc = tokens.expiresAtUtc.toUtc();
    localDemoMode = false;
    oidcMode = true;
    offlineReadOnlyMode = false;
    _legacyLocalDemoCandidate = false;

    await _secureStorage.write(
      key: 'ifcmms.session.baseUrl',
      value: baseUrl,
    );
    await _secureStorage.write(key: _authModeKey, value: _oidcAuthMode);
    await _secureStorage.write(
      key: 'ifcmms.session.bearerToken',
      value: bearerToken,
    );
    await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
    await _secureStorage.write(key: _identityTokenKey, value: identityToken);
    await _secureStorage.write(key: _oidcIssuerKey, value: oidcIssuer);
    await _secureStorage.write(
      key: _accessTokenExpiryKey,
      value: accessTokenExpiresAtUtc!.toIso8601String(),
    );
    await _secureStorage.write(key: _identityUserIdKey, value: cacheUserId);
    await _secureStorage.write(key: _identityTenantIdKey, value: cacheTenantId);
  }

  static Future<bool> refreshOidcSession() async {
    if (!oidcMode || refreshToken.trim().isEmpty || oidcIssuer.trim().isEmpty) {
      return false;
    }

    try {
      final tokens = await DaberiaOidcAuthService.refresh(
        issuer: oidcIssuer,
        refreshToken: refreshToken,
        previousIdentityToken: identityToken,
      );
      bearerToken = tokens.accessToken;
      refreshToken = tokens.refreshToken;
      identityToken = tokens.identityToken ?? identityToken;
      accessTokenExpiresAtUtc = tokens.expiresAtUtc.toUtc();
      final sessionIdentity = await DaberiaOidcAuthService.fetchSessionIdentity(
        issuer: oidcIssuer,
        accessToken: bearerToken,
      );
      cacheUserId = sessionIdentity['userId']!;
      cacheTenantId = sessionIdentity['tenantId']!;

      await _secureStorage.write(
        key: 'ifcmms.session.bearerToken',
        value: bearerToken,
      );
      await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
      await _secureStorage.write(key: _identityTokenKey, value: identityToken);
      await _secureStorage.write(
        key: _accessTokenExpiryKey,
        value: accessTokenExpiresAtUtc!.toIso8601String(),
      );
      await _secureStorage.write(key: _identityUserIdKey, value: cacheUserId);
      await _secureStorage.write(key: _identityTenantIdKey, value: cacheTenantId);
      return true;
    } catch (_) {
      bearerToken = '';
      return false;
    }
  }

  static Future<void> signOut() async {
    bearerToken = '';
    refreshToken = '';
    identityToken = '';
    oidcIssuer = '';
    accessTokenExpiresAtUtc = null;
    cacheUserId = '';
    cacheTenantId = '';
    localDemoMode = false;
    oidcMode = false;
    offlineReadOnlyMode = false;
    _legacyLocalDemoCandidate = false;

    for (final key in <String>[
      _authModeKey,
      'ifcmms.session.baseUrl',
      'ifcmms.session.bearerToken',
      _refreshTokenKey,
      _identityTokenKey,
      _oidcIssuerKey,
      _accessTokenExpiryKey,
      _identityUserIdKey,
      _identityTenantIdKey,
    ]) {
      await _secureStorage.delete(key: key);
    }
  }

  static bool _isBundledWindowsApi(String url) {
    if (!Platform.isWindows) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return uri.scheme == 'http' &&
        uri.port == 5080 &&
        (host == '127.0.0.1' || host == 'localhost' || host == '::1');
  }

  static bool _looksLikeLegacyDemoToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      return payload is Map &&
          payload['sub'] == demoUserId &&
          payload['name'] == _demoUsername &&
          payload['tenant_id'] == _demoTenantId;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> refreshLocalDemoSession() async {
    if (!canRefreshLocalDemo) return false;
    try {
      final token = await requestDevelopmentToken(baseUrl: baseUrl, username: _demoUsername, password: _demoPassword);
      bearerToken = token;
      localDemoMode = true;
      _legacyLocalDemoCandidate = false;
      await _secureStorage.write(key: _authModeKey, value: _localDemoAuthMode);
      await _secureStorage.delete(key: 'ifcmms.session.bearerToken');
      return true;
    } catch (_) {
      return false;
    }
  }

  static PreventiveMaintenanceApiClient get client => PreventiveMaintenanceApiClient(
        baseUrl: baseUrl,
        bearerToken: bearerToken,
      );
}

class PreventiveMaintenanceApiClient {
  static final OfflineOperationQueue _offlineQueue = OfflineOperationQueue();
  static const Duration _idempotencyRetention = Duration(days: 30);
  PreventiveMaintenanceApiClient({
    required String baseUrl,
    required this.bearerToken,
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  final String baseUrl;
  String bearerToken;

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

  Future<List<Map<String, dynamic>>> listAssetMeterReadings(
    String assetId,
  ) => _getList('/api/v1/assets/' + assetId + '/meter-readings');

  Future<Map<String, dynamic>> createAssetMeterReading(
    String assetId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/assets/' + assetId + '/meter-readings',
        body: body,
        allowOfflineQueue: true,
      ));

  Future<List<Map<String, dynamic>>> listAssetFailureEvents(
    String assetId,
  ) => _getList('/api/v1/assets/' + assetId + '/failure-events');

  Future<Map<String, dynamic>> createAssetFailureEvent(
    String assetId,
    Map<String, dynamic> body,
  ) async =>
      _asMap(await _request(
        'POST',
        '/api/v1/assets/' + assetId + '/failure-events',
        body: body,
        allowOfflineQueue: true,
      ));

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

  Future<Map<String, dynamic>> getReferenceEquipmentCatalog() async =>
      _asMap(await _request('GET', '/api/v1/reference-plant/catalog'));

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


  Future<OfflineSyncSummary> syncPendingOfflineOperations({int maximum = 20}) async {
    final sessionScope = DemoApiSession.offlineSessionScope;
    if (sessionScope == null) return const OfflineSyncSummary();

    final operations = await _offlineQueue.forSession(sessionScope);
    var syncedCount = 0;
    for (final operation in operations.take(maximum)) {
      if (operation.status == OfflineQueueStatus.conflict ||
          operation.status == OfflineQueueStatus.failed ||
          operation.status == OfflineQueueStatus.expired) {
        break;
      }

      if (DateTime.now().toUtc().difference(operation.createdAtUtc) >
          _idempotencyRetention) {
        await _offlineQueue.update(operation.copyWith(
          status: OfflineQueueStatus.expired,
          lastError: 'مهلت امن تکرار عملیات به پایان رسیده است؛ بررسی انسانی لازم است.',
        ));
        break;
      }

      await _offlineQueue.update(operation.copyWith(
        status: OfflineQueueStatus.syncing,
        attemptCount: operation.attemptCount + 1,
        clearLastError: true,
      ));

      try {
        await _request(
          operation.method,
          operation.path,
          body: operation.body,
          idempotencyKey: operation.idempotencyKey,
          allowDemoReauthentication: true,
          allowOfflineQueue: false,
        );
        await _offlineQueue.remove(operation.idempotencyKey);
        syncedCount++;
      } on ApiException catch (error) {
        final status = error.statusCode == 409
            ? OfflineQueueStatus.conflict
            : error.statusCode >= 500
                ? OfflineQueueStatus.pending
                : OfflineQueueStatus.failed;
        await _offlineQueue.update(operation.copyWith(
          status: status,
          lastError: error.message,
        ));
        break;
      } catch (error) {
        await _offlineQueue.update(operation.copyWith(
          status: OfflineQueueStatus.pending,
          lastError: error.toString(),
        ));
        break;
      }
    }

    return OfflineSyncSummary(
      syncedCount: syncedCount,
      pendingCount: await _offlineQueue.pendingCount(sessionScope),
      blockedCount: await _offlineQueue.conflictCount(sessionScope),
    );
  }

  Future<int> pendingOfflineOperationCount() async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) return 0;
    return _offlineQueue.pendingCount(scope);
  }

  Future<int> blockedOfflineOperationCount() async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) return 0;
    return _offlineQueue.conflictCount(scope);
  }

  Future<void> discardBlockedOfflineOperation(String idempotencyKey) async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) return;
    final operations = await _offlineQueue.forSession(scope);
    OfflineQueueOperation? operation;
    for (final item in operations) {
      if (item.idempotencyKey == idempotencyKey) {
        operation = item;
        break;
      }
    }
    if (operation == null ||
        (operation.status != OfflineQueueStatus.conflict &&
         operation.status != OfflineQueueStatus.failed &&
         operation.status != OfflineQueueStatus.expired)) {
      throw StateError('فقط عملیات متعارض یا ناموفق پس از بررسی قابل حذف است.');
    }
    await _offlineQueue.remove(idempotencyKey);
  }

  Future<Object?> _queueOfflineOperation({
    required String method,
    required String path,
    required Map<String, dynamic> body,
    required String idempotencyKey,
    required Object cause,
  }) async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) {
      throw StateError(
        'برای ذخیره آفلاین، توکن باید شناسه کاربر و tenant را در claimهای sub و tenant_id داشته باشد.',
      );
    }

    final isTransition = RegExp(
      r'^/api/v1/work-orders/([^/]+)/(start|hold|resume|complete)$',
    ).firstMatch(path);
    final formWorkOrderId = body['workOrderId']?.toString();
    final category = isTransition != null
        ? 'work-order-transition'
        : 'work-order-form';
    final resourceId = isTransition?.group(1) ??
        ((formWorkOrderId == null || formWorkOrderId.isEmpty)
            ? null
            : formWorkOrderId);

    await _offlineQueue.enqueue(OfflineQueueOperation(
      idempotencyKey: idempotencyKey,
      sessionScope: scope,
      method: method.toUpperCase(),
      path: path,
      body: Map<String, dynamic>.from(body),
      category: category,
      resourceId: resourceId,
      createdAtUtc: DateTime.now().toUtc(),
    ));

    return <String, dynamic>{
      'queuedOffline': true,
      'idempotencyKey': idempotencyKey,
      'queueStatus': 'pending',
      'message': 'عملیات روی دستگاه امن ذخیره شد و پس از اتصال همگام می‌شود.',
      'cause': cause.toString(),
    };
  }

  bool _isQueueableOperation(
    String method,
    String path,
    Map<String, dynamic>? body,
  ) {
    if (method.toUpperCase() != 'POST' || body == null) return false;
    if (RegExp(
      r'^/api/v1/work-orders/[^/]+/(start|hold|resume|complete)$',
    ).hasMatch(path)) {
      return true;
    }
    return path == '/api/v1/forms/submissions' &&
        body['workOrderId'] != null &&
        body['workOrderId'].toString().isNotEmpty;
  }

  bool _isTransientNetworkError(Object error) =>
      error is SocketException ||
      error is HttpException ||
      error is HandshakeException ||
      error is TlsException ||
      error is TimeoutException;

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final accountFingerprint = DemoApiSession.offlineSessionScope ??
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


  String _newIdempotencyKey() {
    final random = math.Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('پاسخ سرور در قالب شیء JSON نیست.');
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    bool allowDemoReauthentication = true,
    bool allowOfflineQueue = true,
  }) async {
    final isMutation = method.toUpperCase() != 'GET' &&
        method.toUpperCase() != 'HEAD';
    final operationKey = isMutation
        ? (idempotencyKey ?? _newIdempotencyKey())
        : null;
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
      if (operationKey != null) {
        request.headers.set('Idempotency-Key', operationKey);
      }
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

      if (response.statusCode == 401 && allowDemoReauthentication) {
        final renewed = DemoApiSession.canRefreshLocalDemo
            ? await DemoApiSession.refreshLocalDemoSession()
            : (DemoApiSession.oidcMode ? await DemoApiSession.refreshOidcSession() : false);
        if (renewed) {
          bearerToken = DemoApiSession.bearerToken;
          return await _request(
            method,
            path,
            body: body,
            idempotencyKey: operationKey,
            allowDemoReauthentication: false,
            allowOfflineQueue: allowOfflineQueue,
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
    } on ApiException catch (error) {
      if (allowOfflineQueue &&
          error.statusCode >= 500 &&
          _isQueueableOperation(method, path, body)) {
        return _queueOfflineOperation(
          method: method,
          path: path,
          body: body!,
          idempotencyKey: operationKey!,
          cause: error,
        );
      }
      rethrow;
    } catch (error) {
      if (allowOfflineQueue &&
          _isTransientNetworkError(error) &&
          _isQueueableOperation(method, path, body)) {
        return _queueOfflineOperation(
          method: method,
          path: path,
          body: body!,
          idempotencyKey: operationKey!,
          cause: error,
        );
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}

class OfflineSyncSummary {
  const OfflineSyncSummary({
    this.syncedCount = 0,
    this.pendingCount = 0,
    this.blockedCount = 0,
  });

  final int syncedCount;
  final int pendingCount;
  final int blockedCount;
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
    if (normalizedIssuer.isEmpty ||
        tokens.accessToken.isEmpty ||
        tokens.refreshToken.isEmpty) {
      throw const FormatException('نشست سازمانی ناقص است.');
    }
    final sessionIdentity = await DaberiaOidcAuthService.fetchSessionIdentity(
      issuer: normalizedIssuer,
      accessToken: tokens.accessToken,
    );

    baseUrl = normalizedIssuer;
    bearerToken = tokens.accessToken;
    refreshToken = tokens.refreshToken;
    identityToken = tokens.identityToken ?? '';
    oidcIssuer = '$normalizedIssuer/';
    accessTokenExpiresAtUtc = tokens.expiresAtUtc.toUtc();
    localDemoMode = false;
    oidcMode = true;
    offlineReadOnlyMode = false;
    _legacyLocalDemoCandidate = false;

    await _secureStorage.write(
      key: 'ifcmms.session.baseUrl',
      value: baseUrl,
    );
    await _secureStorage.write(key: _authModeKey, value: _oidcAuthMode);
    await _secureStorage.write(
      key: 'ifcmms.session.bearerToken',
      value: bearerToken,
    );
    await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
    await _secureStorage.write(key: _identityTokenKey, value: identityToken);
    await _secureStorage.write(key: _oidcIssuerKey, value: oidcIssuer);
    await _secureStorage.write(
      key: _accessTokenExpiryKey,
      value: accessTokenExpiresAtUtc!.toIso8601String(),
    );
  }

  static Future<bool> refreshOidcSession() async {
    if (!oidcMode || refreshToken.trim().isEmpty || oidcIssuer.trim().isEmpty) {
      return false;
    }

    try {
      final tokens = await DaberiaOidcAuthService.refresh(
        issuer: oidcIssuer,
        refreshToken: refreshToken,
        previousIdentityToken: identityToken,
      );
      bearerToken = tokens.accessToken;
      refreshToken = tokens.refreshToken;
      identityToken = tokens.identityToken ?? identityToken;
      accessTokenExpiresAtUtc = tokens.expiresAtUtc.toUtc();

      await _secureStorage.write(
        key: 'ifcmms.session.bearerToken',
        value: bearerToken,
      );
      await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
      await _secureStorage.write(key: _identityTokenKey, value: identityToken);
      await _secureStorage.write(
        key: _accessTokenExpiryKey,
        value: accessTokenExpiresAtUtc!.toIso8601String(),
      );
      return true;
    } catch (_) {
      bearerToken = '';
      return false;
    }
  }

  static Future<void> signOut() async {
    bearerToken = '';
    refreshToken = '';
    identityToken = '';
    oidcIssuer = '';
    accessTokenExpiresAtUtc = null;
    localDemoMode = false;
    oidcMode = false;
    offlineReadOnlyMode = false;
    _legacyLocalDemoCandidate = false;

    for (final key in <String>[
      _authModeKey,
      'ifcmms.session.baseUrl',
      'ifcmms.session.bearerToken',
      _refreshTokenKey,
      _identityTokenKey,
      _oidcIssuerKey,
      _accessTokenExpiryKey,
    ]) {
      await _secureStorage.delete(key: key);
    }
  }

  static bool _isBundledWindowsApi(String url) {
    if (!Platform.isWindows) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return uri.scheme == 'http' &&
        uri.port == 5080 &&
        (host == '127.0.0.1' || host == 'localhost' || host == '::1');
  }

  static bool _looksLikeLegacyDemoToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      return payload is Map &&
          payload['sub'] == demoUserId &&
          payload['name'] == _demoUsername &&
          payload['tenant_id'] == _demoTenantId;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> refreshLocalDemoSession() async {
    if (!canRefreshLocalDemo) return false;
    try {
      final token = await requestDevelopmentToken(baseUrl: baseUrl, username: _demoUsername, password: _demoPassword);
      bearerToken = token;
      localDemoMode = true;
      _legacyLocalDemoCandidate = false;
      await _secureStorage.write(key: _authModeKey, value: _localDemoAuthMode);
      await _secureStorage.delete(key: 'ifcmms.session.bearerToken');
      return true;
    } catch (_) {
      return false;
    }
  }

  static PreventiveMaintenanceApiClient get client => PreventiveMaintenanceApiClient(
        baseUrl: baseUrl,
        bearerToken: bearerToken,
      );
}

class PreventiveMaintenanceApiClient {
  static final OfflineOperationQueue _offlineQueue = OfflineOperationQueue();
  static const Duration _idempotencyRetention = Duration(days: 30);
  PreventiveMaintenanceApiClient({
    required String baseUrl,
    required this.bearerToken,
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  final String baseUrl;
  String bearerToken;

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

  Future<Map<String, dynamic>> getReferenceEquipmentCatalog() async =>
      _asMap(await _request('GET', '/api/v1/reference-plant/catalog'));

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


  Future<OfflineSyncSummary> syncPendingOfflineOperations({int maximum = 20}) async {
    final sessionScope = DemoApiSession.offlineSessionScope;
    if (sessionScope == null) return const OfflineSyncSummary();

    final operations = await _offlineQueue.forSession(sessionScope);
    var syncedCount = 0;
    for (final operation in operations.take(maximum)) {
      if (operation.status == OfflineQueueStatus.conflict ||
          operation.status == OfflineQueueStatus.failed ||
          operation.status == OfflineQueueStatus.expired) {
        break;
      }

      if (DateTime.now().toUtc().difference(operation.createdAtUtc) >
          _idempotencyRetention) {
        await _offlineQueue.update(operation.copyWith(
          status: OfflineQueueStatus.expired,
          lastError: 'مهلت امن تکرار عملیات به پایان رسیده است؛ بررسی انسانی لازم است.',
        ));
        break;
      }

      await _offlineQueue.update(operation.copyWith(
        status: OfflineQueueStatus.syncing,
        attemptCount: operation.attemptCount + 1,
        clearLastError: true,
      ));

      try {
        await _request(
          operation.method,
          operation.path,
          body: operation.body,
          idempotencyKey: operation.idempotencyKey,
          allowDemoReauthentication: true,
          allowOfflineQueue: false,
        );
        await _offlineQueue.remove(operation.idempotencyKey);
        syncedCount++;
      } on ApiException catch (error) {
        final status = error.statusCode == 409
            ? OfflineQueueStatus.conflict
            : error.statusCode >= 500
                ? OfflineQueueStatus.pending
                : OfflineQueueStatus.failed;
        await _offlineQueue.update(operation.copyWith(
          status: status,
          lastError: error.message,
        ));
        break;
      } catch (error) {
        await _offlineQueue.update(operation.copyWith(
          status: OfflineQueueStatus.pending,
          lastError: error.toString(),
        ));
        break;
      }
    }

    return OfflineSyncSummary(
      syncedCount: syncedCount,
      pendingCount: await _offlineQueue.pendingCount(sessionScope),
      blockedCount: await _offlineQueue.conflictCount(sessionScope),
    );
  }

  Future<int> pendingOfflineOperationCount() async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) return 0;
    return _offlineQueue.pendingCount(scope);
  }

  Future<int> blockedOfflineOperationCount() async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) return 0;
    return _offlineQueue.conflictCount(scope);
  }

  Future<void> discardBlockedOfflineOperation(String idempotencyKey) async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) return;
    final operations = await _offlineQueue.forSession(scope);
    OfflineQueueOperation? operation;
    for (final item in operations) {
      if (item.idempotencyKey == idempotencyKey) {
        operation = item;
        break;
      }
    }
    if (operation == null ||
        (operation.status != OfflineQueueStatus.conflict &&
         operation.status != OfflineQueueStatus.failed &&
         operation.status != OfflineQueueStatus.expired)) {
      throw StateError('فقط عملیات متعارض یا ناموفق پس از بررسی قابل حذف است.');
    }
    await _offlineQueue.remove(idempotencyKey);
  }

  Future<Object?> _queueOfflineOperation({
    required String method,
    required String path,
    required Map<String, dynamic> body,
    required String idempotencyKey,
    required Object cause,
  }) async {
    final scope = DemoApiSession.offlineSessionScope;
    if (scope == null) {
      throw StateError(
        'برای ذخیره آفلاین، توکن باید شناسه کاربر و tenant را در claimهای sub و tenant_id داشته باشد.',
      );
    }

    final isTransition = RegExp(
      r'^/api/v1/work-orders/([^/]+)/(start|hold|resume|complete)$',
    ).firstMatch(path);
    final formWorkOrderId = body['workOrderId']?.toString();
    final category = isTransition != null
        ? 'work-order-transition'
        : 'work-order-form';
    final resourceId = isTransition?.group(1) ??
        ((formWorkOrderId == null || formWorkOrderId.isEmpty)
            ? null
            : formWorkOrderId);

    await _offlineQueue.enqueue(OfflineQueueOperation(
      idempotencyKey: idempotencyKey,
      sessionScope: scope,
      method: method.toUpperCase(),
      path: path,
      body: Map<String, dynamic>.from(body),
      category: category,
      resourceId: resourceId,
      createdAtUtc: DateTime.now().toUtc(),
    ));

    return <String, dynamic>{
      'queuedOffline': true,
      'idempotencyKey': idempotencyKey,
      'queueStatus': 'pending',
      'message': 'عملیات روی دستگاه امن ذخیره شد و پس از اتصال همگام می‌شود.',
      'cause': cause.toString(),
    };
  }

  bool _isQueueableOperation(
    String method,
    String path,
    Map<String, dynamic>? body,
  ) {
    if (method.toUpperCase() != 'POST' || body == null) return false;
    if (RegExp(
      r'^/api/v1/work-orders/[^/]+/(start|hold|resume|complete)$',
    ).hasMatch(path)) {
      return true;
    }
    return path == '/api/v1/forms/submissions' &&
        body['workOrderId'] != null &&
        body['workOrderId'].toString().isNotEmpty;
  }

  bool _isTransientNetworkError(Object error) =>
      error is SocketException ||
      error is HttpException ||
      error is HandshakeException ||
      error is TlsException ||
      error is TimeoutException;

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final accountFingerprint = DemoApiSession.offlineSessionScope ??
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


  String _newIdempotencyKey() {
    final random = math.Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('پاسخ سرور در قالب شیء JSON نیست.');
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    bool allowDemoReauthentication = true,
    bool allowOfflineQueue = true,
  }) async {
    final isMutation = method.toUpperCase() != 'GET' &&
        method.toUpperCase() != 'HEAD';
    final operationKey = isMutation
        ? (idempotencyKey ?? _newIdempotencyKey())
        : null;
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
      if (operationKey != null) {
        request.headers.set('Idempotency-Key', operationKey);
      }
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

      if (response.statusCode == 401 && allowDemoReauthentication) {
        final renewed = DemoApiSession.canRefreshLocalDemo
            ? await DemoApiSession.refreshLocalDemoSession()
            : (DemoApiSession.oidcMode ? await DemoApiSession.refreshOidcSession() : false);
        if (renewed) {
          bearerToken = DemoApiSession.bearerToken;
          return await _request(
            method,
            path,
            body: body,
            idempotencyKey: operationKey,
            allowDemoReauthentication: false,
            allowOfflineQueue: allowOfflineQueue,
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
    } on ApiException catch (error) {
      if (allowOfflineQueue &&
          error.statusCode >= 500 &&
          _isQueueableOperation(method, path, body)) {
        return _queueOfflineOperation(
          method: method,
          path: path,
          body: body!,
          idempotencyKey: operationKey!,
          cause: error,
        );
      }
      rethrow;
    } catch (error) {
      if (allowOfflineQueue &&
          _isTransientNetworkError(error) &&
          _isQueueableOperation(method, path, body)) {
        return _queueOfflineOperation(
          method: method,
          path: path,
          body: body!,
          idempotencyKey: operationKey!,
          cause: error,
        );
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}

class OfflineSyncSummary {
  const OfflineSyncSummary({
    this.syncedCount = 0,
    this.pendingCount = 0,
    this.blockedCount = 0,
  });

  final int syncedCount;
  final int pendingCount;
  final int blockedCount;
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
