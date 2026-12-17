import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:oidc/oidc.dart';
import 'package:oidc_default_store/oidc_default_store.dart';

/// Native OIDC login for DABERIA Android and Windows.
/// Only Authorization Code + PKCE is exposed; there is no password-grant API.
class DaberiaOidcAuthService {
  DaberiaOidcAuthService._();

  static final DaberiaOidcAuthService instance = DaberiaOidcAuthService._();

  static const String _issuerStorageKey = 'ifcmms.identity.issuer';
  static const FlutterSecureStorage _settingsStorage = FlutterSecureStorage();

  OidcUserManager? _manager;
  String? _issuer;

  OidcUserManager? get manager => _manager;
  OidcUser? get currentUser => _manager?.currentUser;
  bool get isSignedIn => currentUser != null;

  static String get clientId {
    if (Platform.isAndroid) return 'daberia-android';
    if (Platform.isWindows) return 'daberia-windows';
    throw UnsupportedError('نسخه فعلی ورود سازمانی فقط برای Android و Windows فعال است.');
  }

  static Uri get redirectUri {
    if (Platform.isAndroid) {
      return Uri.parse('com.ifcmms.daberia://oauth2redirect');
    }
    if (Platform.isWindows) {
      // The OIDC package binds an ephemeral loopback port per authorization request.
      return Uri.parse('http://localhost/callback/oauth2');
    }
    throw UnsupportedError('پلتفرم فعلی برای ورود سازمانی پیکربندی نشده است.');
  }

  static Uri get postLogoutRedirectUri {
    if (Platform.isAndroid) return Uri.parse('com.ifcmms.daberia://logout');
    if (Platform.isWindows) return Uri.parse('http://localhost/callback/logout');
    throw UnsupportedError('پلتفرم فعلی برای خروج سازمانی پیکربندی نشده است.');
  }

  static Uri validateIssuer(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.isAbsolute ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'نشانی سرور باید یک URL معتبر و بدون اطلاعات کاربری یا query باشد.',
      );
    }

    final host = uri.host.toLowerCase();
    final isLoopback =
        host == 'localhost' || host == '127.0.0.1' || host == '::1';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLoopback)) {
      throw const FormatException(
        'برای سرور سازمانی HTTPS الزامی است؛ HTTP فقط برای localhost مجاز است.',
      );
    }

    var normalizedPath = uri.path;
    while (normalizedPath.endsWith('/')) {
      normalizedPath = normalizedPath.substring(0, normalizedPath.length - 1);
    }

    return uri.replace(
      path: normalizedPath + '/',
      query: null,
      fragment: null,
    );
  }

  static Future<String?> readSavedIssuer() async {
    return _settingsStorage.read(key: _issuerStorageKey);
  }

  Future<void> initialize(String issuerValue) async {
    final issuerUri = validateIssuer(issuerValue);
    final issuer = issuerUri.toString();
    if (_manager != null && _issuer == issuer) {
      return;
    }

    await _manager?.dispose();
    _manager = OidcUserManager.lazy(
      id: 'daberia-native',
      discoveryDocumentUri: OidcUtils.getOpenIdConfigWellKnownUri(issuerUri),
      clientCredentials: OidcClientAuthentication.none(clientId: clientId),
      store: OidcDefaultStore(
        secureStorageInstance: OidcDefaultStore.createHardenedSecureStorage(),
        storagePrefix: 'daberia',
      ),
      settings: OidcUserManagerSettings(
        redirectUri: redirectUri,
        postLogoutRedirectUri: postLogoutRedirectUri,
        scope: const [
          'openid',
          'profile',
          'email',
          'offline_access',
          'daberia_api',
        ],
        supportOfflineAuth: false,
        revokeTokensOnLogout: true,
        strictIssuerValidation: true,
      ),
    );
    _issuer = issuer;
    await _manager!.init();
  }

  Future<OidcUser> signIn() async {
    final manager = _manager;
    if (manager == null) {
      throw StateError('ابتدا نشانی صادرکننده هویت را پیکربندی کنید.');
    }

    // Authorization Code Flow uses the system browser and PKCE S256.
    final user = await manager.loginAuthorizationCodeFlow();
    if (user == null ||
        user.token.accessToken == null ||
        user.token.accessToken!.isEmpty) {
      throw StateError('سرور هویت توکن دسترسی برای API صادر نکرد.');
    }
    return user;
  }

  Future<String?> getAccessToken({Duration minValidity = const Duration(seconds: 45)}) async {
    final manager = _manager;
    if (manager == null) return null;
    // The package coalesces concurrent refresh calls, which is essential when
    // several dashboard requests happen together and refresh-token rotation is on.
    return manager.getAccessToken(minValidity: minValidity);
  }

  String? get cachedAccessToken => _manager?.currentUser?.token.accessToken;

  Future<void> logout() async {
    final manager = _manager;
    if (manager != null) {
      await manager.logout();
    }
  }

  Future<void> clearLocalSession() async {
    final manager = _manager;
    if (manager != null) {
      await manager.forgetUser();
    }
  }

  Future<void> persistIssuer(String issuer) async {
    final normalized = validateIssuer(issuer).toString();
    await _settingsStorage.write(key: _issuerStorageKey, value: normalized);
  }

  Future<void> dispose() async {
    await _manager?.dispose();
    _manager = null;
    _issuer = null;
  }
}
), '');
    return uri.replace(
      path: '$normalizedPath/',
      query: null,
      fragment: null,
    );
  }

  static Future<String?> readSavedIssuer() async {
    return _settingsStorage.read(key: _issuerStorageKey);
  }

  Future<void> initialize(String issuerValue) async {
    final issuerUri = validateIssuer(issuerValue);
    final issuer = issuerUri.toString();
    if (_manager != null && _issuer == issuer) {
      return;
    }

    await _manager?.dispose();
    _manager = OidcUserManager.lazy(
      id: 'daberia-native',
      discoveryDocumentUri: OidcUtils.getOpenIdConfigWellKnownUri(issuerUri),
      clientCredentials: OidcClientAuthentication.none(clientId: clientId),
      store: OidcDefaultStore(
        secureStorageInstance: OidcDefaultStore.createHardenedSecureStorage(),
        storagePrefix: 'daberia',
      ),
      settings: OidcUserManagerSettings(
        redirectUri: redirectUri,
        postLogoutRedirectUri: postLogoutRedirectUri,
        scope: const [
          'openid',
          'profile',
          'email',
          'offline_access',
          'daberia_api',
        ],
        supportOfflineAuth: false,
        revokeTokensOnLogout: true,
        strictIssuerValidation: true,
      ),
    );
    _issuer = issuer;
    await _manager!.init();
  }

  Future<OidcUser> signIn() async {
    final manager = _manager;
    if (manager == null) {
      throw StateError('ابتدا نشانی صادرکننده هویت را پیکربندی کنید.');
    }

    // Authorization Code Flow uses the system browser and PKCE S256.
    final user = await manager.loginAuthorizationCodeFlow();
    if (user == null ||
        user.token.accessToken == null ||
        user.token.accessToken!.isEmpty) {
      throw StateError('سرور هویت توکن دسترسی برای API صادر نکرد.');
    }
    return user;
  }

  Future<String?> getAccessToken({Duration minValidity = const Duration(seconds: 45)}) async {
    final manager = _manager;
    if (manager == null) return null;
    // The package coalesces concurrent refresh calls, which is essential when
    // several dashboard requests happen together and refresh-token rotation is on.
    return manager.getAccessToken(minValidity: minValidity);
  }

  String? get cachedAccessToken => _manager?.currentUser?.token.accessToken;

  Future<void> logout() async {
    final manager = _manager;
    if (manager != null) {
      await manager.logout();
    }
  }

  Future<void> clearLocalSession() async {
    final manager = _manager;
    if (manager != null) {
      await manager.forgetUser();
    }
  }

  Future<void> persistIssuer(String issuer) async {
    final normalized = validateIssuer(issuer).toString();
    await _settingsStorage.write(key: _issuerStorageKey, value: normalized);
  }

  Future<void> dispose() async {
    await _manager?.dispose();
    _manager = null;
    _issuer = null;
  }
}
