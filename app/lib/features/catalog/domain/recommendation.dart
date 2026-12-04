import 'catalog_plant.dart';

/// The answers from the "Recommend for me" quiz (POST /catalog/recommend).
/// They're plain words on purpose: they go straight into the AI's prompt.
class RecommendQuiz {
  const RecommendQuiz({
    required this.place,
    required this.light,
    required this.timePerWeek,
    required this.hasPets,
    this.wants = const [],
    this.extra,
  });

  final String place;
  final String light;
  final String timePerWeek;
  final bool hasPets;
  final List<String> wants;
  final String? extra;

  Map<String, dynamic> toJson() => {
    'place': place,
    'light': light,
    'time_per_week': timePerWeek,
    'has_pets': hasPets,
    'wants': wants,
    if (extra != null && extra!.trim().isNotEmpty) 'extra': extra!.trim(),
  };
}

class Recommendation {
  const Recommendation({required this.plant, required this.reason});

  final CatalogPlant plant;
  final String reason;
}

class RecommendResult {
  const RecommendResult({
    required this.picks,
    required this.tip,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    required this.estimatedCostUsd,
  });

  factory RecommendResult.fromJson(Map<String, dynamic> json) =>
      RecommendResult(
        picks: [
          for (final pick in json['picks'] as List)
            Recommendation(
              plant: CatalogPlant.fromJson(
                (pick as Map<String, dynamic>)['plant'] as Map<String, dynamic>,
              ),
              reason: pick['reason'] as String,
            ),
        ],
        tip: json['tip'] as String,
        model: json['model'] as String,
        inputTokens: json['input_tokens'] as int,
        outputTokens: json['output_tokens'] as int,
        estimatedCostUsd: (json['estimated_cost_usd'] as num).toDouble(),
      );

  final List<Recommendation> picks;
  final String tip;
  final String model;
  final int inputTokens;
  final int outputTokens;
  final double estimatedCostUsd;
}
