import 'package:material_ui/material_ui.dart';

import '../../core/widgets/empty_state.dart';
import '../profile/profile_button.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Garden Buddy'),
        actions: const [ProfileButton()],
      ),
      body: const EmptyState(
        icon: Icons.chat_bubble_outline,
        title: 'Your AI gardening helper',
        message: 'Soon you can ask anything about your plants here, and get '
            'answers based on your own garden.',
      ),
    );
  }
}
