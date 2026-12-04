import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/care_event.dart';
import '../domain/plant.dart';

/// What the add/edit form sends. Optional fields left null are sent as null,
/// which clears them on edit.
class PlantDraft {
  const PlantDraft({
    required this.nickname,
    this.catalogId,
    this.species,
    this.placement = Placement.indoor,
    this.maturityStage,
    this.waterEveryDays,
    this.lastWateredAt,
    this.notes,
  });

  final String nickname;
  final int? catalogId;
  final String? species;
  final Placement placement;
  final MaturityStage? maturityStage;
  final int? waterEveryDays;
  final DateTime? lastWateredAt; // only used when adding
  final String? notes;

  Map<String, dynamic> toJson() => {
    'nickname': nickname,
    'catalog_id': catalogId,
    'species': species,
    'placement': placement.apiName,
    'maturity_stage': maturityStage?.apiName,
    'water_every_days': waterEveryDays,
    'notes': notes,
    // Always send UTC; the server stores UTC and sends it back with a "Z".
    if (lastWateredAt != null)
      'last_watered_at': lastWateredAt!.toUtc().toIso8601String(),
  };
}

/// The user's own plants and their care history: /plants and /plants/{id}/events.
/// Every method throws [ApiException] with a readable message on failure.
class PlantsRepository {
  PlantsRepository(this._dio);

  final Dio _dio;

  Future<List<Plant>> list() => guardApi(() async {
    final response = await _dio.get<List<dynamic>>('/plants');
    return response.data!
        .map((json) => Plant.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  Future<Plant> get(int id) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>('/plants/$id');
    return Plant.fromJson(response.data!);
  });

  Future<Plant> create(PlantDraft draft) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/plants',
      data: draft.toJson(),
    );
    return Plant.fromJson(response.data!);
  });

  Future<Plant> update(int id, PlantDraft draft) => guardApi(() async {
    final body = draft.toJson()..remove('last_watered_at');
    final response = await _dio.patch<Map<String, dynamic>>(
      '/plants/$id',
      data: body,
    );
    return Plant.fromJson(response.data!);
  });

  Future<void> delete(int id) =>
      guardApi(() => _dio.delete<void>('/plants/$id'));

  Future<List<CareEvent>> events(int plantId) => guardApi(() async {
    final response = await _dio.get<List<dynamic>>('/plants/$plantId/events');
    return response.data!
        .map((json) => CareEvent.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  Future<CareEvent> logEvent(int plantId, CareEventKind kind, {String? note}) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/plants/$plantId/events',
          data: {'kind': kind.apiName, 'note': note},
        );
        return CareEvent.fromJson(response.data!);
      });
}

final plantsRepositoryProvider = Provider<PlantsRepository>(
  (ref) => PlantsRepository(ref.watch(apiClientProvider)),
);
