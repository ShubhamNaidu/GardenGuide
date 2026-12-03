import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/chat.dart';

class ChatRepository {
  ChatRepository(this._dio);

  final Dio _dio;

  Future<List<ChatMessage>> load() => guardApi(
    () async => _messages(await _dio.get<Map<String, dynamic>>('/chat')),
  );

  Future<List<ChatMessage>> startNew() => guardApi(
    () async => _messages(await _dio.post<Map<String, dynamic>>('/chat/new')),
  );

  List<ChatMessage> _messages(Response<Map<String, dynamic>> response) => [
    for (final json in response.data!['messages'] as List)
      ChatMessage.fromJson(json as Map<String, dynamic>),
  ];

  Future<void> answerAction(int id, {required bool confirm}) => guardApi(
    () =>
        _dio.post<void>('/chat/actions/$id/${confirm ? 'confirm' : 'dismiss'}'),
  );

  /// Sends a message and yields the answer's events as they arrive.
  /// Each event is one `data: {...}` line (server-sent events).
  Stream<Map<String, dynamic>> send(String text, {String? photoPath}) async* {
    try {
      final response = await _dio.post<ResponseBody>(
        '/chat/messages',
        data: FormData.fromMap({
          'text': text,
          if (photoPath != null)
            'photo': await MultipartFile.fromFile(
              photoPath,
              filename: 'plant.jpg',
              contentType: DioMediaType('image', 'jpeg'),
            ),
        }),
        options: Options(
          responseType: ResponseType.stream,
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 3),
        ),
      );
      final lines = response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (line.startsWith('data: ')) {
          yield jsonDecode(line.substring(6)) as Map<String, dynamic>;
        }
      }
    } on DioException catch (error) {
      // In stream mode even an error's text is a stream: read it first.
      final body = error.response?.data;
      if (body is ResponseBody) {
        try {
          error.response!.data = jsonDecode(
            await utf8.decodeStream(body.stream.cast<List<int>>()),
          );
        } catch (_) {
          error.response!.data = null;
        }
      }
      throw ApiException.from(error);
    } catch (error) {
      throw ApiException.from(error);
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.watch(apiClientProvider)),
);
