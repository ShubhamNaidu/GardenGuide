import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/core/network/api_client.dart';
import 'package:garden_guide/core/network/api_exception.dart';
import 'package:garden_guide/features/chat/data/chat_repository.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:garden_guide/core/storage/token_storage.dart';

import 'fakes.dart';

class _NoTokens extends TokenStorage {
  @override
  Future<AuthTokens?> read() async => null;
}

class _Server implements HttpClientAdapter {
  _Server(this.status, this.body);
  final int status;
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody(
    // One byte at a time, so events and letters arrive in pieces.
    Stream.fromIterable([
      for (final byte in utf8.encode(body)) Uint8List.fromList([byte]),
    ]),
    status,
  );

  @override
  void close({bool force = false}) {}
}

ChatRepository _repository(int status, String body) => ChatRepository(
  createApiClient(
    tokens: _NoTokens(),
    onSessionExpired: () {},
    baseUrl: 'http://test',
    adapter: _Server(status, body),
  ),
);

void main() {
  test('reads a streamed answer', () async {
    const body =
        'data: {"type":"text","text":"18 °C"}\n\ndata: {"type":"done"}\n\n';
    final events = await _repository(200, body).send('Hi').toList();
    expect(events.first['text'], '18 °C');
    expect(events.last['type'], 'done');
  });

  test('shows the server message when sending fails', () async {
    await expectLater(
      _repository(503, '{"detail":"No key"}').send('Hi').toList(),
      throwsA(isA<ApiException>().having((e) => e.message, 'msg', 'No key')),
    );
  });

  testWidgets('ask, read the answer and confirm a reminder', (tester) async {
    final chat = FakeChat()
      ..events = [
        {'type': 'tool', 'label': 'Checking your plants'},
        {
          'type': 'action',
          'id': 7,
          'label': 'Add reminder: Repot',
          'plant_id': 1,
          'status': 'pending',
        },
        {'type': 'text', 'text': 'Monty '},
        {'type': 'text', 'text': 'is fine.'},
        {'type': 'done'},
      ];
    await tester.pumpWidget(testApp(user: ana, chat: chat));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'How is Monty?');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(chat.sent, ['How is Monty?']);
    expect(find.text('Monty is fine.'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(chat.answers, [(7, true)]);
    expect(find.text('Done'), findsOneWidget);
  });
}
