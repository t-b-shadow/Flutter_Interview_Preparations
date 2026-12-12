import 'dart:convert';
import 'dart:io';

import 'package:field_ops_capstone/features/session/api_auth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps login, session validation, and logout requests', () async {
    final requests = <_Request>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add(
        _Request(
          method: request.method,
          path: request.uri.path,
          authorization: request.headers.value(HttpHeaders.authorizationHeader),
          body: body.isEmpty ? null : jsonDecode(body) as Map<String, dynamic>,
        ),
      );
      request.response.headers.contentType = ContentType.json;
      switch (request.uri.path) {
        case '/v1/auth/login':
          request.response.write(
            jsonEncode({
              'accessToken': 'opaque-token',
              'accountScopeId': 'scope-from-login',
              'displayName': 'Technician',
              'expiresAt': '2099-05-06T12:00:00Z',
            }),
          );
          break;
        case '/v1/auth/session':
          request.response.write(
            jsonEncode({
              'accountScopeId': 'scope-from-session',
              'displayName': 'Validated technician',
              'expiresAt': '2099-05-07T12:00:00Z',
            }),
          );
          break;
        case '/v1/auth/logout':
          request.response.statusCode = HttpStatus.noContent;
          break;
        default:
          request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final api = FieldOpsAuthApi(
      apiBaseUri: Uri(
        scheme: 'http',
        host: server.address.address,
        port: server.port,
      ),
    );
    addTearDown(api.close);

    final login = await api.login(username: 'tech', password: 'secret');
    expect(login.accessToken, 'opaque-token');
    expect(login.accountScopeId, 'scope-from-login');
    expect(login.displayName, 'Technician');
    expect(requests.first.body, {'username': 'tech', 'password': 'secret'});

    final validated = await api.validateSession(login.accessToken);
    expect(validated.accessToken, login.accessToken);
    expect(validated.accountScopeId, 'scope-from-session');
    expect(validated.displayName, 'Validated technician');
    expect(requests[1].authorization, 'Bearer opaque-token');

    await api.logout(login.accessToken);
    expect(requests.last.method, 'POST');
    expect(requests.last.authorization, 'Bearer opaque-token');
  });

  test('stores only the access token and minimal session identity', () async {
    final values = <String, String>{};
    final secureStorage = SecureAuthSessionStorage(
      storage: _MemorySecureStorage(values),
    );
    final original = AuthenticatedSession(
      accessToken: 'opaque-token',
      accountScopeId: 'server-scope',
      displayName: 'Technician',
      expiresAt: DateTime.utc(2099, 5, 6),
    );

    await secureStorage.write(original);
    expect(values.keys, hasLength(4));
    expect(values.keys, everyElement(startsWith('fieldops.')));
    expect(values.keys.join(' '), isNot(contains('password')));
    expect(values.keys.join(' '), isNot(contains('username')));

    final restored = await secureStorage.read();
    expect(restored?.accessToken, original.accessToken);
    expect(restored?.accountScopeId, original.accountScopeId);
    expect(restored?.displayName, original.displayName);
    expect(restored?.expiresAt, original.expiresAt);

    await secureStorage.clear();
    expect(values, isEmpty);
  });

  test('rejects non-loopback HTTP API URLs', () {
    expect(
      () =>
          FieldOpsAuthApi(apiBaseUri: Uri.parse('http://api.example.invalid')),
      throwsArgumentError,
    );
  });
}

class _MemorySecureStorage implements SecureKeyValueStorage {
  _MemorySecureStorage(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _Request {
  const _Request({
    required this.method,
    required this.path,
    required this.authorization,
    required this.body,
  });

  final String method;
  final String path;
  final String? authorization;
  final Map<String, dynamic>? body;
}
