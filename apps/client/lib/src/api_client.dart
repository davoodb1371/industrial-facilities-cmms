import 'dart:convert';
import 'dart:io';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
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

  Future<Map<String, dynamic>> generateDue() async {
    return _asMap(
      await _request('POST', '/api/v1/preventive-maintenance/generate-due'),
    );
  }

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final value = await _request('GET', path);
    if (value is! List) {
      throw const FormatException('پاسخ سرور در قالب فهرست نیست.');
    }
    return value.map((item) => Map<String, dynamic>.from(item as Map)).toList();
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

  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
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
      var message = 'ورود دمو ناموفق بود (' +
          response.statusCode.toString() +
          ').';
      if (response.statusCode == 401) {
        message = 'نام کاربری یا رمز عبور مدیر نمونه صحیح نیست.';
      } else if (response.statusCode == 404) {
        message = 'ورود دمو روی این سرور فعال نیست؛ از اتصال با توکن دستی استفاده کنید.';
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
