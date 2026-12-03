import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/auth_controller.dart';
import '../../plants/application/garden_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat.dart';

class ChatState {
  const ChatState({
    this.messages = const [],
    this.busy = false,
    this.activity,
    this.error,
  });

  final List<ChatMessage> messages;
  final bool busy;
  final String? activity; // "Checking your plants"
  final String? error;
}

class ChatController extends AsyncNotifier<ChatState> {
  ChatRepository get _repository => ref.read(chatRepositoryProvider);
  ChatState get _now => state.value ?? const ChatState();

  @override
  Future<ChatState> build() async {
    final user = ref.watch(
      authControllerProvider.select((auth) => auth.value?.id),
    );
    if (user == null) return const ChatState();
    return ChatState(messages: await _repository.load());
  }

  Future<void> startNew() async {
    if (_now.busy) return;
    final messages = await _repository.startNew();
    if (ref.mounted) state = AsyncData(ChatState(messages: messages));
  }

  Future<void> send(String text, {String? photoPath}) async {
    if (_now.busy) return;
    final user = ref.read(authControllerProvider).value?.id;
    // If someone else logs in meanwhile, drop this answer.
    bool current() =>
        ref.mounted && ref.read(authControllerProvider).value?.id == user;

    final before = [
      ..._now.messages,
      ChatMessage(fromUser: true, text: text, hadPhoto: photoPath != null),
    ];
    var reply = const ChatMessage(fromUser: false, text: '');
    String? activity = 'Thinking';
    String? error;
    void show({required bool busy}) {
      state = AsyncData(
        ChatState(
          messages: [
            ...before,
            if (reply.text.isNotEmpty || reply.actions.isNotEmpty) reply,
          ],
          busy: busy,
          activity: busy ? activity : null,
          error: error,
        ),
      );
    }

    show(busy: true);
    var finished = false;
    try {
      await for (final event in _repository.send(text, photoPath: photoPath)) {
        if (!current()) return;
        switch (event['type']) {
          case 'text':
            reply = reply.copyWith(
              text: reply.text + (event['text'] as String),
            );
            activity = null;
          case 'tool':
            activity = event['label'] as String;
          case 'action':
            reply = reply.copyWith(
              actions: [...reply.actions, ChatAction.fromJson(event)],
            );
          case 'error':
            error = event['message'] as String;
          case 'done':
            finished = true;
        }
        show(busy: true);
      }
      if (!finished) error ??= 'The answer was interrupted. Please try again.';
    } on ApiException catch (e) {
      error = e.message;
    }
    if (current()) show(busy: false);
  }

  Future<void> answer(ChatAction action, {required bool confirm}) async {
    await _repository.answerAction(action.id, confirm: confirm);
    if (!ref.mounted) return;
    final status = confirm ? 'confirmed' : 'dismissed';
    state = AsyncData(
      ChatState(
        messages: [
          for (final message in _now.messages)
            message.copyWith(
              actions: [
                for (final a in message.actions)
                  a.id == action.id ? a.withStatus(status) : a,
              ],
            ),
        ],
      ),
    );
    if (confirm) {
      ref
        ..invalidate(openTasksProvider)
        ..invalidate(plantsProvider)
        ..invalidate(plantEventsProvider(action.plantId));
    }
  }
}

final chatControllerProvider = AsyncNotifierProvider<ChatController, ChatState>(
  ChatController.new,
  retry: noRetry,
);
