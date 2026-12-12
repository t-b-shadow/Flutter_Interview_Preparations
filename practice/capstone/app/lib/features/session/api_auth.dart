import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthenticatedSession {
  const AuthenticatedSession({
    required this.accessToken,
    required this.accountScopeId,
    required this.displayName,
    required this.expiresAt,
  });

  final String accessToken;
  final String accountScopeId;
  final String displayName;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now.toUtc());

  AuthenticatedSession withIdentity({
    required String accountScopeId,
    required String displayName,
    required DateTime expiresAt,
  }) => AuthenticatedSession(
    accessToken: accessToken,
    accountScopeId: accountScopeId,
    displayName: displayName,
    expiresAt: expiresAt,
  );
}

abstract interface class AuthSessionStorage {
  Future<AuthenticatedSession?> read();
  Future<void> write(AuthenticatedSession session);
  Future<void> clear();
}

abstract interface class SecureKeyValueStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStorage implements SecureKeyValueStorage {
  FlutterSecureKeyValueStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class SecureAuthSessionStorage implements AuthSessionStorage {
  SecureAuthSessionStorage({SecureKeyValueStorage? storage})
    : _storage = storage ?? FlutterSecureKeyValueStorage();

  static const _tokenKey = 'fieldops.access_token';
  static const _scopeKey = 'fieldops.account_scope_id';
  static const _displayNameKey = 'fieldops.display_name';
  static const _expiresAtKey = 'fieldops.expires_at';

  final SecureKeyValueStorage _storage;

  @override
  Future<AuthenticatedSession?> read() async {
    final values = await Future.wait([
      _storage.read(_tokenKey),
      _storage.read(_scopeKey),
      _storage.read(_displayNameKey),
      _storage.read(_expiresAtKey),
    ]);
    if (values.every((value) => value == null)) return null;
    final token = values[0];
    final scopeId = values[1];
    final displayName = values[2];
    final expiresAt = DateTime.tryParse(values[3] ?? '');
    if (token == null ||
        token.isEmpty ||
        scopeId == null ||
        scopeId.isEmpty ||
        displayName == null ||
        displayName.isEmpty ||
        expiresAt == null) {
      await clear();
      return null;
    }
    return AuthenticatedSession(
      accessToken: token,
      accountScopeId: scopeId,
      displayName: displayName,
      expiresAt: expiresAt.toUtc(),
    );
  }

  @override
  Future<void> write(AuthenticatedSession session) async {
    await _storage.write(_tokenKey, session.accessToken);
    await _storage.write(_scopeKey, session.accountScopeId);
    await _storage.write(_displayNameKey, session.displayName);
    await _storage.write(
      _expiresAtKey,
      session.expiresAt.toUtc().toIso8601String(),
    );
  }

  @override
  Future<void> clear() async {
    await Future.wait([
      _storage.delete(_tokenKey),
      _storage.delete(_scopeKey),
      _storage.delete(_displayNameKey),
      _storage.delete(_expiresAtKey),
    ]);
  }
}

class AuthApiException implements Exception {
  const AuthApiException(
    this.message, {
    this.statusCode,
    this.isInvalidSession = false,
  });

  final String message;
  final int? statusCode;
  final bool isInvalidSession;

  @override
  String toString() => 'AuthApiException($message)';
}

class FieldOpsAuthApi {
  FieldOpsAuthApi({
    required this.apiBaseUri,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    _validateApiBaseUri(apiBaseUri);
    if (requestTimeout <= Duration.zero) {
      throw ArgumentError.value(requestTimeout, 'requestTimeout');
    }
  }

  final Uri apiBaseUri;
  final HttpClient _client;
  final bool _ownsClient;
  final Duration requestTimeout;

  Future<AuthenticatedSession> login({
    required String username,
    required String password,
  }) async {
    final response = await _send(
      method: 'POST',
      path: const ['auth', 'login'],
      body: {'username': username, 'password': password},
    );
    return _sessionFromJson(response);
  }

  Future<AuthenticatedSession> validateSession(String accessToken) async {
    final response = await _send(
      method: 'GET',
      path: const ['auth', 'session'],
      accessToken: accessToken,
      invalidSessionStatus: true,
    );
    final _SessionIdentity identity;
    try {
      identity = _sessionIdentityFromJson(response);
    } on AuthApiException {
      throw const AuthApiException(
        'The saved session response was invalid.',
        isInvalidSession: true,
      );
    }
    return AuthenticatedSession(
      accessToken: accessToken,
      accountScopeId: identity.accountScopeId,
      displayName: identity.displayName,
      expiresAt: identity.expiresAt,
    );
  }

  Future<void> logout(String accessToken) async {
    await _send(
      method: 'POST',
      path: const ['auth', 'logout'],
      accessToken: accessToken,
      expectEmpty: true,
    );
  }

  void close({bool force = false}) {
    if (_ownsClient) _client.close(force: force);
  }

  Future<Map<String, dynamic>> _send({
    required String method,
    required List<String> path,
    String? accessToken,
    Map<String, Object?>? body,
    bool expectEmpty = false,
    bool invalidSessionStatus = false,
  }) async {
    try {
      final request = await _client
          .openUrl(method, _endpoint(path))
          .timeout(requestTimeout);
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      if (accessToken != null) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $accessToken',
        );
      }
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close().timeout(requestTimeout);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(requestTimeout)) {
        if (bytes.length + chunk.length > 64 * 1024) {
          throw const AuthApiException(
            'The authentication response was too large.',
          );
        }
        bytes.add(chunk);
      }
      final responseBody = utf8.decode(bytes.takeBytes());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthApiException(
          'The authentication request failed.',
          statusCode: response.statusCode,
          isInvalidSession:
              invalidSessionStatus &&
              (response.statusCode == HttpStatus.unauthorized ||
                  response.statusCode == HttpStatus.forbidden),
        );
      }
      if (expectEmpty && responseBody.trim().isEmpty) return const {};
      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic>) {
        throw const AuthApiException(
          'The authentication response was invalid.',
        );
      }
      return decoded;
    } on AuthApiException {
      rethrow;
    } on FormatException {
      throw const AuthApiException('The authentication response was invalid.');
    } catch (_) {
      throw const AuthApiException(
        'Could not reach the authentication service.',
      );
    }
  }

  Uri _endpoint(List<String> path) => apiBaseUri.replace(
    pathSegments: [
      ...apiBaseUri.pathSegments.where((segment) => segment.isNotEmpty),
      'v1',
      ...path,
    ],
  );

  static AuthenticatedSession _sessionFromJson(Map<String, dynamic> json) {
    final accessToken = json['accessToken'];
    if (accessToken is! String || accessToken.trim().isEmpty) {
      throw const AuthApiException('The authentication response was invalid.');
    }
    final identity = _sessionIdentityFromJson(json);
    return AuthenticatedSession(
      accessToken: accessToken,
      accountScopeId: identity.accountScopeId,
      displayName: identity.displayName,
      expiresAt: identity.expiresAt,
    );
  }

  static _SessionIdentity _sessionIdentityFromJson(Map<String, dynamic> json) {
    final scopeId = json['accountScopeId'];
    final displayName = json['displayName'];
    final expiresAtValue = json['expiresAt'];
    final expiresAt = expiresAtValue is String
        ? DateTime.tryParse(expiresAtValue)
        : null;
    if (scopeId is! String ||
        scopeId.trim().isEmpty ||
        displayName is! String ||
        displayName.trim().isEmpty ||
        expiresAt == null) {
      throw const AuthApiException('The authentication response was invalid.');
    }
    return _SessionIdentity(scopeId, displayName, expiresAt.toUtc());
  }

  static void _validateApiBaseUri(Uri uri) {
    if (!uri.isAbsolute ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && !_isLoopback(uri.host))) {
      throw ArgumentError.value(
        uri,
        'apiBaseUri',
        'Use an absolute HTTPS API URL (HTTP is allowed only on loopback).',
      );
    }
  }

  static bool _isLoopback(String host) {
    if (host.toLowerCase() == 'localhost') return true;
    return InternetAddress.tryParse(host)?.isLoopback ?? false;
  }
}

class _SessionIdentity {
  const _SessionIdentity(this.accountScopeId, this.displayName, this.expiresAt);

  final String accountScopeId;
  final String displayName;
  final DateTime expiresAt;
}
