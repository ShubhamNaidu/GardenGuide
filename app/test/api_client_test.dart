import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/core/network/api_client.dart';
import 'package:garden_guide/core/storage/token_storage.dart';

/// Keeps tokens in memory instead of the Keychain / Keystore.
class _MemoryTokenStorage extends TokenStorage {
  _MemoryTokenStorage(this.tokens);

  AuthTokens? tokens;

  @override
  Future<AuthTokens?> read() async => tokens;

  @override
  Future<void> save(AuthTokens value) async => tokens = value;

  @override
  Future<void> clear() async => tokens = null;
}

/// A tiny fake backend: `/me` accepts only the access token "fresh";
/// `/auth/refresh` accepts only the refresh token "good-refresh".
class _FakeServer implements HttpClientAdapter {
  int refreshCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      final body = options.data as Map<String, dynamic>;
      if (body['refresh_token'] == 'good-refresh') {
        // Simulate a little latency so concurrent requests overlap.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return _json(200, {
          'access_token': 'fresh',
          'refresh_token': 'good-refresh-2',
          'token_type': 'bearer',
        });
      }
      return _json(401, {'detail': 'Session expired, please log in again'});
    }
    if (options.path == '/me') {
      return options.headers['Authorization'] == 'Bearer fresh'
          ? _json(200, {'id': 1, 'email': 'ana@example.com'})
          : _json(401, {'detail': 'Not authenticated'});
    }
    return _json(404, {'detail': 'Not Found'});
  }

  ResponseBody _json(int status, Map<String, dynamic> body) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeServer server;
  late _MemoryTokenStorage storage;
  late int sessionExpiredCalls;

  Dio client() => createApiClient(
    tokens: storage,
    onSessionExpired: () => sessionExpiredCalls++,
    baseUrl: 'http://test',
    adapter: server,
  );

  setUp(() {
    server = _FakeServer();
    sessionExpiredCalls = 0;
  });

  test(
    'an expired access token is refreshed and the request retried',
    () async {
      storage = _MemoryTokenStorage(
        const AuthTokens(accessToken: 'stale', refreshToken: 'good-refresh'),
      );

      final response = await client().get<Map<String, dynamic>>('/me');

      expect(response.statusCode, 200);
      expect(response.data!['email'], 'ana@example.com');
      expect(storage.tokens!.accessToken, 'fresh');
      expect(storage.tokens!.refreshToken, 'good-refresh-2');
      expect(server.refreshCalls, 1);
      expect(sessionExpiredCalls, 0);
    },
  );

  test('a rejected refresh token logs the user out', () async {
    storage = _MemoryTokenStorage(
      const AuthTokens(accessToken: 'stale', refreshToken: 'revoked'),
    );

    await expectLater(
      client().get<void>('/me'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          401,
        ),
      ),
    );
    expect(storage.tokens, isNull);
    expect(sessionExpiredCalls, 1);
  });

  test('several requests failing at once trigger only one refresh', () async {
    storage = _MemoryTokenStorage(
      const AuthTokens(accessToken: 'stale', refreshToken: 'good-refresh'),
    );
    final dio = client();

    final responses = await Future.wait([
      for (var i = 0; i < 3; i++) dio.get<Map<String, dynamic>>('/me'),
    ]);

    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(server.refreshCalls, 1);
  });
}
