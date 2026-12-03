import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/time_format.dart';
import '../../../core/widgets/error_view.dart';
import '../../analysis/application/analysis_providers.dart';
import '../application/garden_providers.dart';
import '../domain/care_event.dart';
import '../domain/care_task.dart';
import '../domain/plant.dart';

/// Widgets shared by Home, My Plants and the plant page.

/// The plant's latest photo, or an icon when it has none yet.
class PlantAvatar extends ConsumerWidget {
  const PlantAvatar({super.key, required this.plant, this.radius = 22});

  final Plant plant;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final photo = plant.hasPhoto
        ? ref.watch(plantPhotoProvider(plant.id)).value
        : null;
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.secondaryContainer,
      backgroundImage: photo == null ? null : MemoryImage(photo),
      child: photo != null
          ? null
          : Icon(
              plant.placement == Placement.outdoor ? Icons.park : Icons.eco,
              size: radius,
              color: colors.onSecondaryContainer,
            ),
    );
  }
}

/// One line about watering, e.g. "Water today (2 days late)" or "Water in 3 days".
/// `urgent` is true when it should be watered today.
({String text, bool urgent}) waterStatus(Plant plant, {DateTime? now}) {
  final days = plant.daysUntilWater(now: now);
  if (days == null) return (text: 'No watering reminders', urgent: false);
  if (days <= 0 && plant.lastWateredAt == null) {
    return (text: 'Check the soil, water if dry', urgent: true);
  }
  if (days < 0) {
    return (text: 'Water today (${dayCount(-days)} late)', urgent: true);
  }
  if (days == 0) return (text: 'Water today', urgent: true);
  if (days == 1) return (text: 'Water tomorrow', urgent: false);
  return (text: 'Water in ${dayCount(days)}', urgent: false);
}

class WaterStatusText extends StatelessWidget {
  const WaterStatusText({super.key, required this.plant});

  final Plant plant;

  @override
  Widget build(BuildContext context) {
    final status = waterStatus(plant);
    final colors = Theme.of(context).colorScheme;
    return Text(
      status.text,
      style: TextStyle(
        color: status.urgent ? colors.tertiary : colors.onSurfaceVariant,
        fontWeight: status.urgent ? FontWeight.w600 : null,
      ),
    );
  }
}

/// "I watered it": logs a watering and shows when the next one is due.
/// [compact] gives a round icon button for lists; otherwise a full-width button.
class WaterNowButton extends ConsumerStatefulWidget {
  const WaterNowButton({super.key, required this.plant, this.compact = true});

  final Plant plant;
  final bool compact;

  @override
  ConsumerState<WaterNowButton> createState() => _WaterNowButtonState();
}

class _WaterNowButtonState extends ConsumerState<WaterNowButton> {
  bool _busy = false;

  Future<void> _water() async {
    final plant = widget.plant;
    setState(() => _busy = true);
    try {
      await ref
          .read(plantsProvider.notifier)
          .logCare(plant.id, CareEventKind.watered);
      if (!mounted) return;
      final every = plant.waterEveryDays;
      showMessage(
        context,
        every == null
            ? 'Watered ${plant.nickname}'
            : 'Watered ${plant.nickname}. Next time: in ${dayCount(every)}.',
      );
    } on ApiException catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const spinner = SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
    );
    if (widget.compact) {
      return IconButton.filledTonal(
        tooltip: 'Mark ${widget.plant.nickname} as watered',
        onPressed: _busy ? null : _water,
        icon: _busy ? spinner : const Icon(Icons.water_drop_outlined),
      );
    }
    return FilledButton.icon(
      onPressed: _busy ? null : _water,
      icon: _busy ? spinner : const Icon(Icons.water_drop),
      label: const Text('I watered it'),
    );
  }
}

String dueLabel(CareTask task, {DateTime? now}) {
  final due = task.dueAt;
  if (due == null) return 'No due date';
  final days = calendarDaysBetween(now ?? DateTime.now(), due);
  if (days < 0) return 'Overdue by ${dayCount(-days)}';
  if (days == 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'Due in ${dayCount(days)}';
}

/// A task with a checkbox. Ticking it completes the task on the server.
/// Long-press to delete it instead.
class TaskTile extends ConsumerStatefulWidget {
  const TaskTile({super.key, required this.task, this.plantName, this.onTap});

  final CareTask task;

  /// Shown on Home, where tasks of many plants are mixed together.
  final String? plantName;
  final VoidCallback? onTap;

  @override
  ConsumerState<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends ConsumerState<TaskTile> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String doneMessage) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showMessage(context, doneMessage);
    } on ApiException catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _complete() {
    final task = widget.task;
    final logged =
        task.category != TaskCategory.check &&
        task.category != TaskCategory.other;
    _run(
      () => ref.read(openTasksProvider.notifier).complete(task),
      logged ? 'Done! Added to the plant\'s history.' : 'Done: ${task.title}',
    );
  }

  Future<void> _delete() async {
    final remove = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true, // above the tab bar
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: Icon(
            Icons.delete_outline,
            color: Theme.of(context).colorScheme.error,
          ),
          title: Text('Delete "${widget.task.title}"'),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ),
    );
    if (remove ?? false) {
      _run(
        () => ref.read(openTasksProvider.notifier).remove(widget.task),
        'Task deleted',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final colors = Theme.of(context).colorScheme;
    final overdue =
        task.dueAt != null &&
        calendarDaysBetween(DateTime.now(), task.dueAt!) < 0;
    final details = [
      ?widget.plantName,
      dueLabel(task),
      if (task.fromAi) 'Suggested by AI',
    ];

    return ListTile(
      leading: _busy
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator.adaptive(strokeWidth: 2),
            )
          : Checkbox.adaptive(
              value: false,
              semanticLabel: 'Mark "${task.title}" as done',
              onChanged: (_) => _complete(),
            ),
      title: Text(task.title),
      subtitle: Text(
        details.join(' · '),
        style: overdue ? TextStyle(color: colors.error) : null,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.priority == TaskPriority.high)
            Tooltip(
              message: 'High priority',
              child: Icon(Icons.priority_high, color: colors.error, size: 20),
            ),
          Icon(task.category.icon, size: 20, color: colors.onSurfaceVariant),
        ],
      ),
      onTap: widget.onTap,
      onLongPress: _busy ? null : _delete,
    );
  }
}
