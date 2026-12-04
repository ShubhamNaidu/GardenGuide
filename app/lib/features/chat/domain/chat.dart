/// A change Garden Buddy offers to make. It only happens after Confirm.
class ChatAction {
  const ChatAction({
    required this.id,
    required this.label,
    required this.plantId,
    required this.status,
  });

  factory ChatAction.fromJson(Map<String, dynamic> json) => ChatAction(
    id: json['id'] as int,
    label: json['label'] as String,
    plantId: json['plant_id'] as int,
    status: json['status'] as String,
  );

  final int id;
  final String label;
  final int plantId;
  final String status; // pending | confirmed | dismissed

  ChatAction withStatus(String status) =>
      ChatAction(id: id, label: label, plantId: plantId, status: status);
}

class ChatMessage {
  const ChatMessage({
    required this.fromUser,
    required this.text,
    this.hadPhoto = false,
    this.actions = const [],
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    fromUser: json['role'] == 'user',
    text: json['text'] as String,
    hadPhoto: json['had_photo'] as bool,
    actions: [
      for (final action in json['actions'] as List)
        ChatAction.fromJson(action as Map<String, dynamic>),
    ],
  );

  final bool fromUser;
  final String text;
  final bool hadPhoto;
  final List<ChatAction> actions;

  ChatMessage copyWith({String? text, List<ChatAction>? actions}) =>
      ChatMessage(
        fromUser: fromUser,
        text: text ?? this.text,
        hadPhoto: hadPhoto,
        actions: actions ?? this.actions,
      );
}
