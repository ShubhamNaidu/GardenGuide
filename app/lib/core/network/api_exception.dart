import 'package:dio/dio.dart';

/// An error with a message that's safe to show to the user.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  factory ApiException.from(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      final response = error.response;
      if (response == null) {
        return ApiException(switch (error.type) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout =>
            'The server took too long to answer. Please try again.',
          _ => "Can't reach the server. Check your internet connection "
              'and that the backend is running.',
        });
      }
      return ApiException(
        _detail(response.data) ??
            'Something went wrong (error ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return ApiException('Something went wrong. Please try again.');
  }

  final String message;
  final int? statusCode;

  /// FastAPI errors look like {"detail": "..."}, or for validation errors (422)
  /// {"detail": [{"msg": "...", ...}]}.
  static String? _detail(Object? data) {
    if (data is! Map) return null;
    final detail = data['detail'];
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty && detail.first is Map) {
      return (detail.first as Map)['msg']?.toString();
    }
    return null;
  }

  @override
  String toString() => message;
}
