import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/features/admin_key/data/firebase_admin_api.dart';
import 'package:toolrent_admin/features/admin_key/domain/service_account_key.dart';
import 'package:toolrent_admin/features/auth/data/auth_repository.dart';

Map<String, dynamic> validKey() => {
  'type': 'service_account',
  'project_id': 'toolrent-pro',
  'private_key_id': 'abc123',
  'private_key':
      '-----BEGIN PRIVATE KEY-----\nMIIBfake\n-----END PRIVATE KEY-----\n',
  'client_email': 'toolrent-admin-app@toolrent-pro.iam.gserviceaccount.com',
};

void main() {
  group('ServiceAccountKey.parse', () {
    test('accepts a valid key for toolrent-pro', () {
      final key = ServiceAccountKey.parse(jsonEncode(validKey()));
      expect(key.projectId, 'toolrent-pro');
      expect(
        key.clientEmail,
        'toolrent-admin-app@toolrent-pro.iam.gserviceaccount.com',
      );
      expect(key.privateKeyId, 'abc123');
    });

    test('rejects non-JSON', () {
      expect(
        () => ServiceAccountKey.parse('not json'),
        throwsA(isA<ServiceAccountKeyException>()),
      );
    });

    test('rejects google-services.json (wrong type)', () {
      final wrong = validKey()..remove('type');
      expect(
        () => ServiceAccountKey.parse(jsonEncode(wrong)),
        throwsA(
          predicate<ServiceAccountKeyException>(
            (e) => e.message.contains('google-services.json'),
          ),
        ),
      );
    });

    test('rejects a key from another project', () {
      final wrong = validKey()..['project_id'] = 'someone-elses-project';
      expect(
        () => ServiceAccountKey.parse(jsonEncode(wrong)),
        throwsA(
          predicate<ServiceAccountKeyException>(
            (e) => e.message.contains('someone-elses-project'),
          ),
        ),
      );
    });

    test('rejects a key without a private key', () {
      final wrong = validKey()..['private_key'] = '';
      expect(
        () => ServiceAccountKey.parse(jsonEncode(wrong)),
        throwsA(isA<ServiceAccountKeyException>()),
      );
    });

    test('rejects a key without a client email', () {
      final wrong = validKey()..remove('client_email');
      expect(
        () => ServiceAccountKey.parse(jsonEncode(wrong)),
        throwsA(isA<ServiceAccountKeyException>()),
      );
    });
  });

  group('tokenClaims', () {
    test('builds OAuth2 JWT-bearer claims', () {
      final key = ServiceAccountKey.parse(jsonEncode(validKey()));
      final claims = key.tokenClaims(DateTime.utc(2026, 12, 21, 12));
      expect(claims['iss'], key.clientEmail);
      expect(claims['sub'], key.clientEmail);
      expect(claims['aud'], 'https://oauth2.googleapis.com/token');
      expect(claims['exp'] - claims['iat'], 3600);
      expect(claims['scope'], contains('identitytoolkit'));
    });
  });

  group('error mapping', () {
    test('auth error codes map to friendly messages', () {
      expect(mapAuthErrorCode('wrong-password'), contains('Incorrect'));
      expect(mapAuthErrorCode('user-not-found'), contains('Incorrect'));
      expect(mapAuthErrorCode('network-request-failed'), contains('Network'));
      expect(mapAuthErrorCode('user-disabled'), contains('disabled'));
    });

    test('admin API EMAIL_EXISTS maps with code preserved', () {
      final e = AdminApiException.fromResponse({
        'error': {'message': 'EMAIL_EXISTS'},
      }, statusCode: 400);
      expect(e.code, 'EMAIL_EXISTS');
      expect(e.message, contains('already exists'));
    });

    test('admin API weak password detail is parsed', () {
      final e = AdminApiException.fromResponse({
        'error': {
          'message': 'WEAK_PASSWORD : Password should be at least 6 characters',
        },
      }, statusCode: 400);
      expect(e.code, 'WEAK_PASSWORD');
      expect(e.message, contains('6 characters'));
    });

    test('token exchange invalid_grant explains revoked key', () {
      final e = AdminApiException.fromResponse(
        {'error': 'invalid_grant', 'error_description': 'Bad Request'},
        statusCode: 400,
        isTokenExchange: true,
      );
      expect(e.message, contains('revoked'));
    });
  });
}
