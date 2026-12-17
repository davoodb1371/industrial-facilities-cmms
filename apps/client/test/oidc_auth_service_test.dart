import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/oidc_auth_service.dart';

void main() {
  group('DaberiaOidcAuthService.validateIssuer', () {
    test('normalizes an HTTPS issuer with a trailing slash', () {
      final result = DaberiaOidcAuthService.validateIssuer(
        'https://identity.example.com/tenant///',
      );

      expect(result.toString(), 'https://identity.example.com/tenant/');
    });

    test('normalizes a root issuer consistently with the OpenIddict server', () {
      final result =
          DaberiaOidcAuthService.validateIssuer('https://identity.example.com');

      expect(result.toString(), 'https://identity.example.com/');
    });

    test('permits HTTP only for loopback development issuers', () {
      expect(
        DaberiaOidcAuthService.validateIssuer('http://localhost:5080').toString(),
        'http://localhost:5080/',
      );
      expect(
        DaberiaOidcAuthService.validateIssuer('http://127.0.0.1:5080').toString(),
        'http://127.0.0.1:5080/',
      );
    });

    test('rejects plain HTTP identity servers on the network', () {
      expect(
        () => DaberiaOidcAuthService.validateIssuer('http://identity.example.com'),
        throwsFormatException,
      );
    });

    test('rejects issuer URLs containing user information', () {
      expect(
        () => DaberiaOidcAuthService.validateIssuer(
          'https://admin:secret@identity.example.com',
        ),
        throwsFormatException,
      );
    });

    test('rejects issuer URLs containing query parameters or fragments', () {
      expect(
        () => DaberiaOidcAuthService.validateIssuer(
          'https://identity.example.com?tenant=1',
        ),
        throwsFormatException,
      );
      expect(
        () => DaberiaOidcAuthService.validateIssuer(
          'https://identity.example.com/#fragment',
        ),
        throwsFormatException,
      );
    });
  });
}
