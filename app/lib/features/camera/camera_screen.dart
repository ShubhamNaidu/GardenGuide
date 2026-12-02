import 'package:material_ui/material_ui.dart';

import '../../core/widgets/empty_state.dart';

class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Plant check')),
      body: const EmptyState(
        icon: Icons.photo_camera_outlined,
        title: 'Camera coming soon',
        message: 'Snap a photo and get the plant\'s name, how healthy it is, '
            'and what to do next.',
      ),
    );
  }
}
