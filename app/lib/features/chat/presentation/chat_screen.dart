import 'dart:io';

import 'package:app_settings/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/adaptive_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../camera/photo_picker.dart';
import '../../profile/profile_button.dart';
import '../application/chat_controller.dart';
import '../domain/chat.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  String? _photo;
  bool _answering = false;

  ChatController get _controller => ref.read(chatControllerProvider.notifier);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send([String? suggestion]) {
    final photo = _photo;
    var text = (suggestion ?? _text.text).trim();
    if (text.isEmpty && photo != null) text = 'What do you see in this photo?';
    if (text.isEmpty ||
        (ref.read(chatControllerProvider).value?.busy ?? true)) {
      return;
    }
    _controller.send(text, photoPath: photo);
    _text.clear();
    setState(() => _photo = null);
  }

  Future<void> _pick() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useRootNavigator: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from library'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    try {
      final path = await ref.read(photoPickerProvider).pick(source);
      if (path != null && mounted) setState(() => _photo = path);
    } on PhotoPermissionDenied {
      if (!mounted) return;
      final open = await confirmDialog(
        context,
        title: 'Photo access is off',
        message: 'Allow access for Garden Guide in Settings.',
        confirmLabel: 'Open Settings',
      );
      if (open) await AppSettings.openAppSettings();
    } on PhotoPickFailed catch (error) {
      if (mounted) showMessage(context, error.message);
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_answering) return;
    setState(() => _answering = true);
    try {
      await work();
    } on ApiException catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _answering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatControllerProvider);
    final state = chat.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Garden Buddy'),
        actions: [
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: state == null || state.busy
                ? null
                : () => _run(_controller.startNew),
          ),
          const ProfileButton(),
        ],
      ),
      body: state == null
          ? chat.hasError
                ? ErrorView(
                    error: chat.error!,
                    onRetry: () => ref.invalidate(chatControllerProvider),
                  )
                : const Center(child: CircularProgressIndicator.adaptive())
          : Column(
              children: [
                Expanded(child: _messages(state)),
                if (state.activity != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Chip(
                      avatar: const Icon(Icons.eco, size: 18),
                      label: Text('${state.activity}…'),
                    ),
                  ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: ErrorBanner(state.error!),
                  ),
                _input(state),
              ],
            ),
    );
  }

  Widget _messages(ChatState state) {
    if (state.messages.isEmpty) {
      return EmptyState(
        icon: Icons.chat_bubble_outline,
        title: 'Ask me about your plants',
        message: 'I can look at your garden, your care history and photos.',
        action: Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final question in [
              'What needs care today?',
              'How are my plants doing?',
            ])
              ActionChip(
                label: Text(question),
                onPressed: () => _send(question),
              ),
          ],
        ),
      );
    }
    final messages = state.messages.reversed.toList();
    return ListView.builder(
      reverse: true, // newest at the bottom, and it stays there
      padding: const EdgeInsets.all(12),
      itemCount: messages.length,
      itemBuilder: (_, index) => _bubble(messages[index], state.busy),
    );
  }

  Widget _bubble(ChatMessage message, bool busy) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: message.fromUser
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: message.fromUser
              ? colors.primaryContainer
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.hadPhoto) const Icon(Icons.image_outlined, size: 20),
            if (message.text.isNotEmpty) SelectableText(message.text),
            for (final action in message.actions) ...[
              const Divider(),
              Text(action.label),
              if (action.status != 'pending')
                Text(
                  action.status == 'confirmed' ? 'Done' : 'Dismissed',
                  style: TextStyle(color: colors.primary),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                      onPressed: busy || _answering
                          ? null
                          : () => _run(
                              () => _controller.answer(action, confirm: true),
                            ),
                      child: const Text('Confirm'),
                    ),
                    TextButton(
                      onPressed: busy || _answering
                          ? null
                          : () => _run(
                              () => _controller.answer(action, confirm: false),
                            ),
                      child: const Text('No thanks'),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _input(ChatState state) => Padding(
    // The bottom space keeps the round camera button off the text field.
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 36),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_photo != null)
          InputChip(
            avatar: CircleAvatar(backgroundImage: FileImage(File(_photo!))),
            label: const Text('Photo attached'),
            onDeleted: () => setState(() => _photo = null),
          ),
        Row(
          children: [
            IconButton(
              tooltip: 'Attach a photo',
              onPressed: state.busy ? null : _pick,
              icon: const Icon(Icons.add_a_photo_outlined),
            ),
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                // The server's limit, without showing a counter.
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Ask Garden Buddy',
                  counterText: '',
                ),
              ),
            ),
            IconButton.filled(
              tooltip: 'Send',
              onPressed: state.busy ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    ),
  );
}
