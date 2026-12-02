import 'package:material_ui/material_ui.dart';

import '../../core/widgets/empty_state.dart';
import '../profile/profile_button.dart';

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catalog'),
        actions: const [ProfileButton()],
      ),
      body: const EmptyState(
        icon: Icons.menu_book_outlined,
        title: 'Plant catalog',
        message: 'Beginner-friendly plants with simple care guides are coming '
            'in the next update.',
      ),
    );
  }
}
