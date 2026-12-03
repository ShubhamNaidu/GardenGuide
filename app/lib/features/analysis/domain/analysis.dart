import 'package:material_ui/material_ui.dart';

import '../../../core/api_enum.dart';
import '../../plants/domain/care_task.dart';
import '../../plants/domain/plant.dart';

/// What the backend sends back for a photo check (POST /analysis, GET /analysis/{id}).
/// The `result` part is exactly the structured answer Claude filled in.

enum HealthStatus implements ApiEnum {
  thriving('thriving', 'Thriving'),
  healthy('healthy', 'Healthy'),
  stressed('stressed', 'Stressed'),
  sick('sick', 'Sick'),
  critical('critical', 'Critical');

  const HealthStatus(this.apiName, this.label);

  @override
  final String apiName;
  final String label;

  /// Green for good, amber for "keep an eye on it", red for trouble.
  Color color(ColorScheme colors) => switch (this) {
    thriving || healthy => colors.primary,
    stressed => Colors.amber.shade700,
    sick || critical => colors.error,
  };
}

class SpeciesGuess {
  const SpeciesGuess({
    required this.commonName,
    required this.scientificName,
    required this.confidence,
  });

  factory SpeciesGuess.fromJson(Map<String, dynamic> json) => SpeciesGuess(
    commonName: json['common_name'] as String,
    scientificName: json['scientific_name'] as String,
    confidence: (json['confidence'] as num).toDouble(),
  );

  final String commonName;
  final String scientificName;
  final double confidence; // 0.0 to 1.0

  String get confidencePercent => '${(confidence * 100).round()}%';
}

class Health {
  const Health({
    required this.score,
    required this.status,
    required this.summary,
  });

  factory Health.fromJson(Map<String, dynamic> json) => Health(
    score: json['score'] as int,
    status: fromApi(HealthStatus.values, json['status'] as String),
    summary: json['summary'] as String,
  );

  final int score; // 0-100
  final HealthStatus status;
  final String summary;
}

class Issue {
  const Issue({
    required this.name,
    required this.visualEvidence,
    required this.likelihood,
    required this.severity,
  });

  factory Issue.fromJson(Map<String, dynamic> json) => Issue(
    name: json['name'] as String,
    visualEvidence: json['visual_evidence'] as String,
    likelihood: json['likelihood'] as String,
    severity: json['severity'] as String,
  );

  final String name;
  final String visualEvidence;
  final String likelihood; // low | medium | high
  final String severity; // mild | moderate | severe
}

/// A next step Claude suggests. Saving turns the ones you keep into care tasks.
class SuggestedAction {
  const SuggestedAction({
    required this.title,
    required this.detail,
    required this.category,
    required this.priority,
    required this.dueInDays,
  });

  factory SuggestedAction.fromJson(Map<String, dynamic> json) =>
      SuggestedAction(
        title: json['title'] as String,
        detail: json['detail'] as String,
        category: fromApi(TaskCategory.values, json['category'] as String),
        priority: fromApi(TaskPriority.values, json['priority'] as String),
        dueInDays: json['due_in_days'] as int,
      );

  final String title;
  final String detail;
  final TaskCategory category;
  final TaskPriority priority;
  final int dueInDays;

  String get whenLabel => switch (dueInDays) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'In $dueInDays days',
  };
}

class CareSummary {
  const CareSummary({
    required this.water,
    required this.light,
    required this.humidity,
    required this.temperature,
  });

  factory CareSummary.fromJson(Map<String, dynamic> json) => CareSummary(
    water: json['water'] as String,
    light: json['light'] as String,
    humidity: json['humidity'] as String,
    temperature: json['temperature'] as String,
  );

  final String water;
  final String light;
  final String humidity;
  final String temperature;
}

class AnalysisResult {
  const AnalysisResult({
    required this.isPlant,
    required this.imageQualityOk,
    required this.alternatives,
    required this.issues,
    required this.actions,
    required this.needsExpert,
    this.retakeTip,
    this.species,
    this.maturityStage,
    this.health,
    this.careSummary,
    this.toxicityNote,
    this.trendNote,
  });

  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    T? maybe<T>(String key, T Function(Map<String, dynamic>) parse) =>
        json[key] == null ? null : parse(json[key] as Map<String, dynamic>);
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        (json[key] as List)
            .map((e) => parse(e as Map<String, dynamic>))
            .toList();

    return AnalysisResult(
      isPlant: json['is_plant'] as bool,
      imageQualityOk: json['image_quality_ok'] as bool,
      retakeTip: json['retake_tip'] as String?,
      species: maybe('species', SpeciesGuess.fromJson),
      alternatives: list('alternatives', SpeciesGuess.fromJson),
      maturityStage: fromApiOrNull(
        MaturityStage.values,
        json['maturity_stage'] as String?,
      ),
      health: maybe('health', Health.fromJson),
      issues: list('issues', Issue.fromJson),
      actions: list('actions', SuggestedAction.fromJson),
      careSummary: maybe('care_summary', CareSummary.fromJson),
      toxicityNote: json['toxicity_note'] as String?,
      needsExpert: json['needs_expert'] as bool,
      trendNote: json['trend_note'] as String?,
    );
  }

  final bool isPlant;
  final bool imageQualityOk;
  final String? retakeTip;
  final SpeciesGuess? species;
  final List<SpeciesGuess> alternatives;
  final MaturityStage? maturityStage;
  final Health? health;
  final List<Issue> issues;
  final List<SuggestedAction> actions;
  final CareSummary? careSummary;
  final String? toxicityNote;
  final bool needsExpert;
  final String? trendNote;

  /// Only real plants can be saved to My Plants.
  bool get canSave => isPlant && species != null;
}

class PlantAnalysis {
  const PlantAnalysis({
    required this.id,
    required this.saved,
    required this.createdAt,
    required this.result,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    required this.estimatedCostUsd,
    this.plantId,
    this.note,
    this.catalogMatchId,
    this.catalogMatchName,
  });

  factory PlantAnalysis.fromJson(Map<String, dynamic> json) {
    final match = json['catalog_match'] as Map<String, dynamic>?;
    return PlantAnalysis(
      id: json['id'] as int,
      plantId: json['plant_id'] as int?,
      note: json['note'] as String?,
      saved: json['saved'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      result: AnalysisResult.fromJson(json['result'] as Map<String, dynamic>),
      catalogMatchId: match?['id'] as int?,
      catalogMatchName: match?['common_name'] as String?,
      model: json['model'] as String,
      inputTokens: json['input_tokens'] as int,
      outputTokens: json['output_tokens'] as int,
      estimatedCostUsd: (json['estimated_cost_usd'] as num).toDouble(),
    );
  }

  final int id;
  final int? plantId;
  final String? note;
  final bool saved;
  final DateTime createdAt;
  final AnalysisResult result;
  final int? catalogMatchId;
  final String? catalogMatchName;
  final String model;
  final int inputTokens;
  final int outputTokens;
  final double estimatedCostUsd;
}

/// One row in a plant's list of photo checks (GET /plants/{id}/analyses).
class AnalysisSummary {
  const AnalysisSummary({
    required this.id,
    required this.createdAt,
    this.healthScore,
    this.healthStatus,
    this.species,
  });

  factory AnalysisSummary.fromJson(Map<String, dynamic> json) =>
      AnalysisSummary(
        id: json['id'] as int,
        createdAt: DateTime.parse(json['created_at'] as String),
        healthScore: json['health_score'] as int?,
        healthStatus: fromApiOrNull(
          HealthStatus.values,
          json['health_status'] as String?,
        ),
        species: json['species'] as String?,
      );

  final int id;
  final DateTime createdAt;
  final int? healthScore;
  final HealthStatus? healthStatus;
  final String? species;
}
