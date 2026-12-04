import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/care_task.dart';

class TaskDraft {
  const TaskDraft({
    required this.plantId,
    required this.title,
    this.category = TaskCategory.other,
    this.priority = TaskPriority.medium,
    this.dueAt,
  });

  final int plantId;
  final String title;
  final TaskCategory category;
  final TaskPriority priority;
  final DateTime? dueAt;

  Map<String, dynamic> toJson() => {
    'plant_id': plantId,
    'title': title,
    'category': category.apiName,
    'priority': priority.apiName,
    'due_at': dueAt?.toUtc().toIso8601String(),
  };
}

/// Care tasks: /tasks. Every method throws [ApiException] on failure.
class TasksRepository {
  TasksRepository(this._dio);

  final Dio _dio;

  /// Every open task of the user, soonest due first.
  Future<List<CareTask>> listOpen() => guardApi(() async {
    final response = await _dio.get<List<dynamic>>(
      '/tasks',
      queryParameters: {'status': 'open'},
    );
    return response.data!
        .map((json) => CareTask.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  Future<CareTask> create(TaskDraft draft) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/tasks',
      data: draft.toJson(),
    );
    return CareTask.fromJson(response.data!);
  });

  /// Ticks the task off. The server also logs it in the plant's history.
  Future<CareTask> complete(int id) => guardApi(() async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/tasks/$id',
      data: {'done': true},
    );
    return CareTask.fromJson(response.data!);
  });

  Future<void> delete(int id) =>
      guardApi(() => _dio.delete<void>('/tasks/$id'));
}

final tasksRepositoryProvider = Provider<TasksRepository>(
  (ref) => TasksRepository(ref.watch(apiClientProvider)),
);
