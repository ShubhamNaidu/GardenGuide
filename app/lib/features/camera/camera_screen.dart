import 'dart:io';

import 'package:app_settings/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/adaptive_dialog.dart';
import '../../core/widgets/form_widgets.dart';
import '../catalog/presentation/care_guide.dart';
import '../analysis/data/analysis_repository.dart';
import '../plants/application/garden_providers.dart';
import 'photo_picker.dart';

/// "Plant check": take or pick a photo, say which plant it is, add a note,
/// and send it to the AI. The answer opens on the result screen.
class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key, this.plantId});

  /// Set when opened from a plant's page: the photo is of that plant.
  final int? plantId;

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen> {
  final _note = TextEditingController();
  String? _photoPath;
  late int? _plantId = widget.plantId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _error = null);
    try {
      final path = await ref.read(photoPickerProvider).pick(source);
      if (path != null && mounted) setState(() => _photoPath = path);
    } on PhotoPermissionDenied catch (denied) {
      if (!mounted) return;
      // The system only asks once. After a "no", only the Settings app can
      // change it, so we explain that and offer a shortcut.
      final open = await confirmDialog(
        context,
        title: denied.camera ? 'Camera access is off' : 'Photo access is off',
        message: denied.camera
            ? 'To photograph your plants, allow camera access for Garden Guide in Settings.'
            : 'To pick plant photos, allow photo access for Garden Guide in Settings.',
        confirmLabel: 'Open Settings',
      );
      if (open) await AppSettings.openAppSettings();
    } on PhotoPickFailed catch (failed) {
      if (mounted) setState(() => _error = failed.message);
    }
  }

  Future<void> _analyze() async {
    final path = _photoPath;
    if (path == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final analysis = await ref
          .read(analysisRepositoryProvider)
          .analyze(photoPath: path, note: _note.text, plantId: _plantId);
      if (!mounted) return;
      // Replace this screen, so "back" from the result goes where you came from.
      context.pushReplacement(Routes.analysis(analysis.id));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Plant check')),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _busy,
          child: _photoPath == null ? _chooser(context) : _details(context),
        ),
      ),
    );
  }

  Widget _chooser(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          Icons.local_florist_outlined,
          size: 64,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 16),
        Text(
          'Snap a plant to find out what it is, how healthy it looks and what to do next.',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => _pick(ImageSource.camera),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.photo_camera),
          label: const Text('Take a photo'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _pick(ImageSource.gallery),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Choose from library'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          ErrorBanner(_error!),
        ],
        const SizedBox(height: 24),
        Text('For the best result', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        const BulletList(
          icon: Icons.lightbulb_outline,
          items: [
            'Use daylight, not a flash.',
            'Hold the phone about 30 cm away, with the leaves in focus.',
            'Worried about one leaf? Photograph it up close, top and underside.',
          ],
        ),
      ],
    );
  }

  Widget _details(BuildContext context) {
    final theme = Theme.of(context);
    final plants = ref.watch(plantsProvider).value ?? const [];
    // If the chosen plant was deleted meanwhile, fall back to "a new plant".
    final selected = plants.any((p) => p.id == _plantId) ? _plantId : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.file(
            File(_photoPath!),
            height: 280,
            fit: BoxFit.cover,
            semanticLabel: 'The photo you picked',
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => setState(() => _photoPath = null),
            icon: const Icon(Icons.refresh),
            label: const Text('Change photo'),
          ),
        ),
        DropdownButtonFormField<int?>(
          initialValue: selected,
          // Use the full width, and shorten long names with "…" instead of
          // overflowing on narrow phones.
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Which plant is this?'),
          items: [
            const DropdownMenuItem(
              value: null,
              child: Text(
                'A new plant (not in My Plants yet)',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final plant in plants)
              DropdownMenuItem(
                value: plant.id,
                child: Text(plant.nickname, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (id) => setState(() => _plantId = id),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Anything worrying you? (optional)',
            hintText: 'e.g. The lower leaves are turning yellow',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          ErrorBanner(_error!),
        ],
        const SizedBox(height: 16),
        SubmitButton(label: 'Check my plant', busy: _busy, onPressed: _analyze),
        if (_busy) ...[
          const SizedBox(height: 16),
          Text(
            'Looking closely at the leaves… This can take up to a minute.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
