import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/domain/catalog_plant.dart';
import '../../catalog/presentation/care_guide.dart';
import '../application/garden_providers.dart';
import '../data/plants_repository.dart';
import '../domain/plant.dart';
import 'garden_sheets.dart';

/// Add a plant (optionally starting from a catalog entry), or edit one.
class PlantFormScreen extends ConsumerStatefulWidget {
  const PlantFormScreen.add({super.key, this.catalogId}) : plantId = null;
  const PlantFormScreen.edit({super.key, required int this.plantId})
    : catalogId = null;

  /// Set when the user tapped "Add to my garden" on a catalog page.
  final int? catalogId;

  /// Set when editing an existing plant.
  final int? plantId;

  bool get isEditing => plantId != null;

  @override
  ConsumerState<PlantFormScreen> createState() => _PlantFormScreenState();
}

class _PlantFormScreenState extends ConsumerState<PlantFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nickname = TextEditingController();
  final _species = TextEditingController();
  final _notes = TextEditingController();

  CatalogPlant? _kind; // the catalog entry this plant is, if chosen
  int? _kindId; // its id (known before the entry itself has loaded)
  Placement _placement = Placement.indoor;
  MaturityStage? _stage;
  bool _reminders = true;
  int _waterEveryDays = 7;
  bool _wateredToday = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final plantId = widget.plantId;
    if (plantId != null) {
      final plant = ref
          .read(plantsProvider)
          .value
          ?.where((p) => p.id == plantId)
          .firstOrNull;
      if (plant != null) _fillFrom(plant);
    } else if (widget.catalogId != null) {
      _loadKind(widget.catalogId!);
    }
  }

  @override
  void dispose() {
    for (final controller in [_nickname, _species, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _fillFrom(Plant plant) {
    _nickname.text = plant.nickname;
    _species.text = plant.species ?? '';
    _notes.text = plant.notes ?? '';
    _kindId = plant.catalogId;
    _placement = plant.placement;
    _stage = plant.maturityStage;
    _reminders = plant.waterEveryDays != null;
    _waterEveryDays = plant.waterEveryDays ?? 7;
    if (_kindId != null) _loadKind(_kindId!, prefill: false);
  }

  Future<void> _loadKind(int catalogId, {bool prefill = true}) async {
    _kindId = catalogId;
    try {
      final entry = await ref.read(catalogPlantProvider(catalogId).future);
      if (!mounted) return;
      setState(() => prefill ? _useKind(entry) : _kind = entry);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  /// Copies sensible starting values from the catalog. The user can change them.
  void _useKind(CatalogPlant entry) {
    final previousName = _kind?.commonName;
    _kind = entry;
    _kindId = entry.id;
    if (_nickname.text.trim().isEmpty || _nickname.text == previousName) {
      _nickname.text = entry.commonName;
    }
    if (_species.text.trim().isEmpty || _species.text == previousName) {
      _species.text = entry.commonName;
    }
    _reminders = true;
    _waterEveryDays = entry.waterEveryDays;
    if (!widget.isEditing) {
      _placement = entry.indoor ? Placement.indoor : Placement.outdoor;
    }
  }

  Future<void> _pickKind() async {
    final entry = await showCatalogPicker(context);
    if (entry != null) setState(() => _useKind(entry));
  }

  String? _optional(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final draft = PlantDraft(
      nickname: _nickname.text.trim(),
      catalogId: _kindId,
      species: _optional(_species),
      placement: _placement,
      maturityStage: _stage,
      waterEveryDays: _reminders ? _waterEveryDays : null,
      lastWateredAt: _wateredToday ? DateTime.now() : null,
      notes: _optional(_notes),
    );

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final controller = ref.read(plantsProvider.notifier);
      if (widget.isEditing) {
        await controller.edit(widget.plantId!, draft);
        if (mounted) context.pop();
      } else {
        final plant = await controller.add(draft);
        if (!mounted) return;
        showMessage(context, '${plant.nickname} added to My Plants');
        // Switches to the My Plants tab and opens the new plant.
        context.go(Routes.plantDetail(plant.id));
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit plant' : 'Add a plant'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _KindPicker(
                kind: _kind,
                loading: _kindId != null && _kind == null && _error == null,
                onPick: _busy ? null : _pickKind,
                onClear: _busy
                    ? null
                    : () => setState(() {
                        _kind = null;
                        _kindId = null;
                      }),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nickname,
                textCapitalization: TextCapitalization.words,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Nickname',
                  hintText: 'e.g. Monty, or Kitchen basil',
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Give your plant a name'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _species,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Kind or variety (optional)',
                  hintText: 'e.g. Thai basil',
                ),
              ),
              const SizedBox(height: 8),
              Text('Where does it live?', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<Placement>(
                segments: [
                  for (final placement in Placement.values)
                    ButtonSegment(
                      value: placement,
                      icon: Icon(placement.icon),
                      label: Text(placement.label),
                    ),
                ],
                selected: {_placement},
                onSelectionChanged: (choice) =>
                    setState(() => _placement = choice.first),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<MaturityStage?>(
                initialValue: _stage,
                decoration: const InputDecoration(labelText: 'Growth stage'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Not sure')),
                  for (final stage in MaturityStage.values)
                    DropdownMenuItem(value: stage, child: Text(stage.label)),
                ],
                onChanged: (stage) => setState(() => _stage = stage),
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Watering reminders'),
                subtitle: Text(
                  _kind == null
                      ? 'We\'ll remind you on the Home screen'
                      : 'The catalog suggests every ${_kind!.waterEveryDays} days',
                ),
                value: _reminders,
                onChanged: (on) => setState(() => _reminders = on),
              ),
              if (_reminders)
                _WaterStepper(
                  days: _waterEveryDays,
                  onChanged: (days) => setState(() => _waterEveryDays = days),
                ),
              if (!widget.isEditing)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('I watered it today'),
                  subtitle: const Text(
                    'Otherwise we\'ll ask you to check its soil today',
                  ),
                  value: _wateredToday,
                  onChanged: (on) => setState(() => _wateredToday = on),
                ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _notes,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'e.g. Bought in March, east-facing window',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                ErrorBanner(_error!),
              ],
              const SizedBox(height: 16),
              SubmitButton(
                label: widget.isEditing ? 'Save changes' : 'Add to my garden',
                busy: _busy,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KindPicker extends StatelessWidget {
  const _KindPicker({
    required this.kind,
    required this.loading,
    required this.onPick,
    required this.onClear,
  });

  final CatalogPlant? kind;
  final bool loading;
  final VoidCallback? onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: kind != null
            ? CategoryAvatar(category: kind!.category)
            : CircleAvatar(
                backgroundColor: colors.surfaceContainerHighest,
                child: const Icon(Icons.menu_book_outlined),
              ),
        title: Text(
          kind?.commonName ??
              (loading ? 'Loading…' : 'Choose from the catalog'),
        ),
        subtitle: Text(
          kind != null
              ? 'Care guide and watering tips included'
              : 'Optional, but you get its care guide',
        ),
        trailing: kind != null
            ? IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close),
                onPressed: onClear,
              )
            : const Icon(Icons.chevron_right),
        onTap: onPick,
      ),
    );
  }
}

/// "Water every [−] 7 days [+]" — buttons instead of typing a number.
class _WaterStepper extends StatelessWidget {
  const _WaterStepper({required this.days, required this.onChanged});

  final int days;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.water_drop_outlined),
        const SizedBox(width: 12),
        const Expanded(child: Text('Water every')),
        IconButton.outlined(
          tooltip: 'Fewer days',
          onPressed: days > 1 ? () => onChanged(days - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 72,
          child: Text(
            days == 1 ? '1 day' : '$days days',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton.outlined(
          tooltip: 'More days',
          onPressed: days < 90 ? () => onChanged(days + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
