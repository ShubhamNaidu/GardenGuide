import 'package:material_ui/material_ui.dart';

import '../../../core/api_enum.dart';

enum TaskCategory implements ApiEnum {
  water('water', 'Water', Icons.water_drop_outlined),
  fertilize('fertilize', 'Fertilize', Icons.compost),
  prune('prune', 'Prune', Icons.content_cut),
  repot('repot', 'Repot', Icons.inventory_2_outlined),
  pestControl('pest_control', 'Pests', Icons.bug_report_outlined),
  check('check', 'Check', Icons.visibility_outlined),
  other('other', 'Other', Icons.task_alt);

  const TaskCategory(this.apiName, this.label, this.icon);

  @override
  final String apiName;
  final String label;
  final IconData icon;
}

enum TaskPriority implements ApiEnum {
  low('low', 'Low'),
  medium('medium', 'Medium'),
  high('high', 'High');

  const TaskPriority(this.apiName, this.label);

  @override
  final String apiName;
  final String label;
}

/// A to-do for one plant (GET /tasks).
class CareTask {
  const CareTask({
    required this.id,
    required this.plantId,
    required this.title,
    required this.category,
    required this.priority,
    required this.createdAt,
    this.dueAt,
    this.doneAt,
    this.fromAi = false,
    this.notes,
  });

  factory CareTask.fromJson(Map<String, dynamic> json) => CareTask(
    id: json['id'] as int,
    plantId: json['plant_id'] as int,
    title: json['title'] as String,
    category: fromApi(TaskCategory.values, json['category'] as String),
    priority: fromApi(TaskPriority.values, json['priority'] as String),
    dueAt: json['due_at'] == null
        ? null
        : DateTime.parse(json['due_at'] as String),
    doneAt: json['done_at'] == null
        ? null
        : DateTime.parse(json['done_at'] as String),
    fromAi: json['source'] == 'ai',
    notes: json['notes'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final int id;
  final int plantId;
  final String title;
  final TaskCategory category;
  final TaskPriority priority;
  final DateTime? dueAt;
  final DateTime? doneAt;
  final bool fromAi; // suggested by the AI (Phase 3+), not typed by the user
  final String? notes;
  final DateTime createdAt;
}

/// The same order the server uses: soonest due first, undated tasks last.
int compareTasks(CareTask a, CareTask b) {
  if (a.dueAt == null && b.dueAt != null) return 1;
  if (a.dueAt != null && b.dueAt == null) return -1;
  if (a.dueAt != null && b.dueAt != null) {
    final byDue = a.dueAt!.compareTo(b.dueAt!);
    if (byDue != 0) return byDue;
  }
  return a.createdAt.compareTo(b.createdAt);
}
