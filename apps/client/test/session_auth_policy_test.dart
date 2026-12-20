import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/api_client.dart';

void main() {
  test('OIDC sessions restore in both production and preview builds', () {
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: 'oidc',
        allowLocalDemo: false,
        legacyLocalDemoCandidate: false,
      ),
      isTrue,
    );
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: 'oidc',
        allowLocalDemo: true,
        legacyLocalDemoCandidate: false,
      ),
      isTrue,
    );
  });

  test('local demo sessions require the explicit preview build gate', () {
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: 'local-demo',
        allowLocalDemo: false,
        legacyLocalDemoCandidate: false,
      ),
      isFalse,
    );
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: 'local-demo',
        allowLocalDemo: true,
        legacyLocalDemoCandidate: false,
      ),
      isTrue,
    );
  });

  test('manual bearer tokens are rejected even in Windows demo preview', () {
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: 'manual',
        allowLocalDemo: true,
        legacyLocalDemoCandidate: false,
      ),
      isFalse,
    );
  });

  test('legacy demo token migration is limited to preview builds', () {
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: null,
        allowLocalDemo: true,
        legacyLocalDemoCandidate: true,
      ),
      isTrue,
    );
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: null,
        allowLocalDemo: false,
        legacyLocalDemoCandidate: true,
      ),
      isFalse,
    );
    expect(
      DemoApiSession.supportsStoredAuthMode(
        storedAuthMode: null,
        allowLocalDemo: true,
        legacyLocalDemoCandidate: false,
      ),
      isFalse,
    );
  });
}
