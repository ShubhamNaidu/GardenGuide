import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/time_format.dart';
import '../../../core/widgets/error_view.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/domain/catalog_plant.dart';
import '../../catalog/presentation/catalog_screen.dart';
import '../data/tasks_repository.dart';
import '../domain/care_event.dart';
import '../domain/care_task.dart';

/// Bottom sheets that collect a little input and hand it back to the caller.
/// They don't talk to the server themselves; the screen that opened them does.

Future<T?> _showSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    // Open above the whole app, not inside the current tab, so the tab bar
    // and camera button don't cover the bottom of the sheet.
    useRootNavigator: true,
    isScrollControlled: true, // lets the sheet grow when the keyboard opens
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      // Keeps the fields above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: child,
    ),
  );
}

// ---------------------------------------------------------------- add a task

Future<TaskDraft?> showAddTaskSheet(
  BuildContext context, {
  required int plantId,
}) => _showSheet(context, _AddTaskForm(plantId: plantId));

enum _Due { none, today, tomorrow, nextWeek, pick }

class _AddTaskForm extends StatefulWidget {
  const _AddTaskForm({required this.plantId});

  final int plantId;

  @override
  State<_AddTaskForm> createState() => _AddTaskFormState();
}

class _AddTaskFormState extends State<_AddTaskForm> {
  final _title = TextEditingController();
  TaskCategory _category = TaskCategory.other;
  TaskPriority _priority = TaskPriority.medium;
  _Due _due = _Due.none;
  DateTime? _pickedDay;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _chooseDue(_Due choice) async {
    if (choice != _Due.pick) return setState(() => _due = choice);
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _pickedDay ?? now,
    );
    if (day != null) {
      setState(() {
        _due = _Due.pick;
        _pickedDay = day;
      });
    }
  }

  /// "Due on a day" means by the end of that day, in the phone's time zone.
  DateTime? get _dueAt {
    final today = DateTime.now();
    return switch (_due) {
      _Due.none => null,
      _Due.today => endOfDay(today),
      _Due.tomorrow => endOfDay(today.add(const Duration(days: 1))),
      _Due.nextWeek => endOfDay(today.add(const Duration(days: 7))),
      _Due.pick => endOfDay(_pickedDay!),
    };
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return setState(() => _error = 'What needs doing?');
    Navigator.of(context).pop(
      TaskDraft(
        plantId: widget.plantId,
        title: title,
        category: _category,
        priority: _priority,
        dueAt: _dueAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pickLabel = _due == _Due.pick && _pickedDay != null
        ? MaterialLocalizations.of(context).formatShortDate(_pickedDay!)
        : 'Pick a date';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New task', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'What needs doing?',
              hintText: 'e.g. Move to a bigger pot',
              errorText: _error,
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          Text('Type', style: theme.textTheme.labelLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final category in TaskCategory.values)
                ChoiceChip(
                  avatar: Icon(category.icon, size: 18),
                  label: Text(category.label),
                  selected: _category == category,
                  onSelected: (_) => setState(() => _category = category),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('When', style: theme.textTheme.labelLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final (choice, label) in [
                (_Due.none, 'No date'),
                (_Due.today, 'Today'),
                (_Due.tomorrow, 'Tomorrow'),
                (_Due.nextWeek, 'In a week'),
                (_Due.pick, pickLabel),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _due == choice,
                  onSelected: (_) => _chooseDue(choice),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Priority', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          SegmentedButton<TaskPriority>(
            segments: [
              for (final priority in TaskPriority.values)
                ButtonSegment(value: priority, label: Text(priority.label)),
            ],
            selected: {_priority},
            onSelectionChanged: (selection) =>
                setState(() => _priority = selection.first),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Add task'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- log care

typedef CareLog = ({CareEventKind kind, String? note});

Future<CareLog?> showLogCareSheet(BuildContext context) =>
    _showSheet(context, const _LogCareForm());

class _LogCareForm extends StatefulWidget {
  const _LogCareForm();

  @override
  State<_LogCareForm> createState() => _LogCareFormState();
}

class _LogCareFormState extends State<_LogCareForm> {
  final _note = TextEditingController();
  CareEventKind _kind = CareEventKind.fertilized;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final note = _note.text.trim();
    Navigator.of(context).pop((kind: _kind, note: note.isEmpty ? null : note));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Log care', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Keeping a history helps you (and later the AI) spot what works.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              for (final kind in CareEventKind.values)
                ChoiceChip(
                  avatar: Icon(kind.icon, size: 18),
                  label: Text(kind.label),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'e.g. New leaf unfurling!',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- pick a kind of plant

/// Lets the user pick which catalog plant theirs is, with a quick search.
Future<CatalogPlant?> showCatalogPicker(BuildContext context) =>
    _showSheet(context, const _CatalogPicker());

class _CatalogPicker extends ConsumerStatefulWidget {
  const _CatalogPicker();

  @override
  ConsumerState<_CatalogPicker> createState() => _CatalogPickerState();
}

class _CatalogPickerState extends ConsumerState<_CatalogPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(fullCatalogProvider);
    final query = _query.trim().toLowerCase();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Which plant is it?',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (text) => setState(() => _query = text),
            ),
          ),
          Expanded(
            child: catalog.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator.adaptive()),
              error: (error, _) => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(fullCatalogProvider),
              ),
              data: (plants) {
                // Only 50 plants, so filtering on the phone is instant.
                final matches = plants
                    .where(
                      (p) =>
                          p.commonName.toLowerCase().contains(query) ||
                          p.scientificName.toLowerCase().contains(query),
                    )
                    .toList();
                return ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, index) => CatalogTile(
                    plant: matches[index],
                    onTap: () => Navigator.of(context).pop(matches[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
