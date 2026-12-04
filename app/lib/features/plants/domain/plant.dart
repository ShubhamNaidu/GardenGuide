import 'package:material_ui/material_ui.dart';

import '../../../core/api_enum.dart';
import '../../../core/time_format.dart';

enum Placement implements ApiEnum {
  indoor('indoor', 'Indoors', Icons.home_outlined),
  outdoor('outdoor', 'Outdoors', Icons.park_outlined);

  const Placement(this.apiName, this.label, this.icon);

  @override
  final String apiName;
  final String label;
  final IconData icon;
}

enum MaturityStage implements ApiEnum {
  seedling('seedling', 'Seedling'),
  juvenile('juvenile', 'Young plant'),
  mature('mature', 'Mature'),
  flowering('flowering', 'Flowering'),
  fruiting('fruiting', 'Fruiting'),
  dormant('dormant', 'Resting (dormant)');

  const MaturityStage(this.apiName, this.label);

  @override
  final String apiName;
  final String label;
}

/// A plant the user owns (GET /plants).
class Plant {
  const Plant({
    required this.id,
    required this.nickname,
    required this.placement,
    required this.createdAt,
    this.catalogId,
    this.species,
    this.maturityStage,
    this.healthScore,
    this.healthStatus,
    this.waterEveryDays,
    this.lastWateredAt,
    this.nextWaterAt,
    this.notes,
    this.hasPhoto = false,
  });

  factory Plant.fromJson(Map<String, dynamic> json) => Plant(
    id: json['id'] as int,
    nickname: json['nickname'] as String,
    catalogId: json['catalog_id'] as int?,
    species: json['species'] as String?,
    placement: fromApi(Placement.values, json['placement'] as String),
    maturityStage: fromApiOrNull(
      MaturityStage.values,
      json['maturity_stage'] as String?,
    ),
    healthScore: json['health_score'] as int?,
    healthStatus: json['health_status'] as String?,
    waterEveryDays: json['water_every_days'] as int?,
    lastWateredAt: _date(json['last_watered_at']),
    nextWaterAt: _date(json['next_water_at']),
    notes: json['notes'] as String?,
    hasPhoto: json['has_photo'] as bool? ?? false,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final int id;
  final String nickname;
  final int? catalogId;
  final String? species;
  final Placement placement;
  final MaturityStage? maturityStage;
  final int? healthScore; // set by the photo analysis (Phase 3)
  final String? healthStatus;
  final int? waterEveryDays;
  final DateTime? lastWateredAt;

  /// Worked out by the server: last watering + `waterEveryDays`.
  final DateTime? nextWaterAt;
  final String? notes;

  /// True once a photo check was saved to this plant (GET /plants/{id}/photo).
  final bool hasPhoto;
  final DateTime createdAt;

  /// Calendar days until the next watering: 0 = today, negative = late,
  /// null = no watering schedule.
  int? daysUntilWater({DateTime? now}) => nextWaterAt == null
      ? null
      : calendarDaysBetween(now ?? DateTime.now(), nextWaterAt!);

  /// Due today or late.
  bool needsWater({DateTime? now}) => (daysUntilWater(now: now) ?? 1) <= 0;
}

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
