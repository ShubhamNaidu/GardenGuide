import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../storage/token_storage.dart';

/// Put `Options(extra: {skipAuth: true})` on requests that must not carry a
/// token: login, register, refresh.
const skipAuth = 'skipAuth';
const _retried = 'retriedAfterRefresh';

/// Tells the rest of the app "the session is gone, show the login screen".
class SessionEvents {
  final _expired = StreamController<void>.broadcast();

  Stream<void> get onExpired => _expired.stream;
  void expired() => _expired.add(null);
  void dispose() => _expired.close();
}

final sessionEventsProvider = Provider<SessionEvents>((ref) {
  final events = SessionEvents();
  ref.onDispose(events.dispose);
  return events;
});

final apiClientProvider = Provider<Dio>((ref) {
  return createApiClient(
    tokens: ref.watch(tokenStorageProvider),
    onSessionExpired: ref.watch(sessionEventsProvider).expired,
  );
});

Dio createApiClient({
  required TokenStorage tokens,
  required void Function() onSessionExpired,
  String baseUrl = apiBaseUrl,
  HttpClientAdapter? adapter, // tests pass a fake server here
}) {
  final options = BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 30),
    contentType: Headers.jsonContentType,
  );
  final dio = Dio(options);
  // A second client without interceptors, for refreshing and retrying.
  // Using `dio` itself inside its own queued interceptor could deadlock.
  final plainDio = Dio(options);
  if (adapter != null) {
    dio.httpClientAdapter = adapter;
    plainDio.httpClientAdapter = adapter;
  }
  dio.interceptors.add(
    AuthInterceptor(
      tokens: tokens,
      plainDio: plainDio,
      onSessionExpired: onSessionExpired,
    ),
  );
  return dio;
}

/// Adds `Authorization: Bearer <access token>` to every request. When the
/// server answers 401 (access token expired), it swaps the refresh token for a
/// new pair once and retries the request. If that fails, the user is logged out.
///
/// It's a *Queued* interceptor: when several requests fail at the same moment,
/// they're handled one at a time, so we refresh only once.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.tokens,
    required this.plainDio,
    required this.onSessionExpired,
  });

  final TokenStorage tokens;
  final Dio plainDio;
  final void Function() onSessionExpired;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[skipAuth] != true) {
      final saved = await tokens.read();
      if (saved != null) {
        options.headers['Authorization'] = 'Bearer ${saved.accessToken}';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final canRefresh = err.response?.statusCode == 401 &&
        request.extra[skipAuth] != true &&
        request.extra[_retried] != true;
    if (!canRefresh) return handler.next(err);

    final saved = await tokens.read();
    if (saved == null) {
      onSessionExpired();
      return handler.next(err);
    }

    var accessToken = saved.accessToken;
    final sentToken = request.headers['Authorization'] == 'Bearer $accessToken';
    if (sentToken) {
      // The newest token we have was rejected, so it expired: refresh it.
      try {
        final response = await plainDio.post<Map<String, dynamic>>(
          '/auth/refresh',
          data: {'refresh_token': saved.refreshToken},
        );
        final fresh = AuthTokens.fromJson(response.data!);
        await tokens.save(fresh);
        accessToken = fresh.accessToken;
      } on DioException catch (refreshError) {
        if (refreshError.response?.statusCode == 401) {
          await tokens.clear();
          onSessionExpired();
          return handler.next(err);
        }
        // Network trouble while refreshing: keep the tokens, report the real cause.
        return handler.next(refreshError);
      }
    }
    // Otherwise another request already refreshed while this one waited in the
    // queue: just retry with the new token.

    try {
      request.headers['Authorization'] = 'Bearer $accessToken';
      request.extra[_retried] = true;
      // An upload's FormData can only be sent once, so retry with a fresh copy.
      if (request.data is FormData) {
        request.data = (request.data as FormData).clone();
      }
      handler.resolve(await plainDio.fetch<dynamic>(request));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }
}
