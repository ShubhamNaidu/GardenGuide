import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/user.dart';

/// Talks to the backend's /auth and /me endpoints and keeps the tokens saved.
/// Every method throws [ApiException] with a user-friendly message on failure.
class AuthRepository {
  AuthRepository(this._dio, this._tokens);

  final Dio _dio;
  final TokenStorage _tokens;

  Future<User> login({required String email, required String password}) =>
      _authenticate('/auth/login', {'email': email, 'password': password});

  Future<User> register({
    required String name,
    required String email,
    required String password,
  }) =>
      _authenticate(
        '/auth/register',
        {'name': name, 'email': email, 'password': password},
      );

  Future<User> _authenticate(String path, Map<String, dynamic> body) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: body,
        options: Options(extra: {skipAuth: true}),
      );
      final data = response.data!;
      await _tokens.save(AuthTokens.fromJson(data));
      return User.fromJson(data['user'] as Map<String, dynamic>);
    } catch (error) {
      throw ApiException.from(error);
    }
  }

  /// The logged-in user if a saved session is still valid, otherwise null.
  Future<User?> restoreSession() async {
    if (await _tokens.read() == null) return null;
    try {
      final response = await _dio.get<Map<String, dynamic>>('/me');
      return User.fromJson(response.data!);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        await _tokens.clear();
        return null;
      }
      throw ApiException.from(error);
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _dio.delete<void>('/me');
    } catch (error) {
      throw ApiException.from(error);
    }
    await _tokens.clear();
  }

  /// JWTs are stateless, so logging out just forgets them on this device.
  Future<void> logout() => _tokens.clear();
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(tokenStorageProvider),
  );
});
