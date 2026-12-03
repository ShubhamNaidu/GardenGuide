import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../plants/domain/plant.dart';
import '../domain/catalog_plant.dart';
import '../domain/recommendation.dart';

/// What the user picked on the catalog screen. Every field maps to one query
/// parameter of GET /catalog. A `false` switch means "don't filter on this".
class CatalogFilters {
  const CatalogFilters({
    this.search = '',
    this.category,
    this.placement,
    this.beginnerFriendly = false,
    this.petSafe = false,
    this.lowLight = false,
    this.edible = false,
    this.airPurifying = false,
    this.smallSpace = false,
  });

  final String search;
  final PlantCategory? category;
  final Placement? placement;
  final bool beginnerFriendly;
  final bool petSafe;
  final bool lowLight;
  final bool edible;
  final bool airPurifying;
  final bool smallSpace;

  bool get isEmpty => this == const CatalogFilters();

  Map<String, String> toQueryParameters() => {
    if (search.trim().isNotEmpty) 'q': search.trim(),
    if (category != null) 'category': category!.apiName,
    if (placement != null) 'placement': placement!.apiName,
    if (beginnerFriendly) 'difficulty': Difficulty.easy.apiName,
    if (petSafe) 'pet_safe': 'true',
    if (lowLight) 'light': LightLevel.low.apiName,
    if (edible) 'edible': 'true',
    if (airPurifying) 'air_purifying': 'true',
    if (smallSpace) 'size': PlantSize.small.apiName,
  };

  /// Returns a copy with some fields changed. `category` and `placement` take a
  /// function so you can set them back to null: `copyWith(category: () => null)`.
  CatalogFilters copyWith({
    String? search,
    PlantCategory? Function()? category,
    Placement? Function()? placement,
    bool? beginnerFriendly,
    bool? petSafe,
    bool? lowLight,
    bool? edible,
    bool? airPurifying,
    bool? smallSpace,
  }) => CatalogFilters(
    search: search ?? this.search,
    category: category != null ? category() : this.category,
    placement: placement != null ? placement() : this.placement,
    beginnerFriendly: beginnerFriendly ?? this.beginnerFriendly,
    petSafe: petSafe ?? this.petSafe,
    lowLight: lowLight ?? this.lowLight,
    edible: edible ?? this.edible,
    airPurifying: airPurifying ?? this.airPurifying,
    smallSpace: smallSpace ?? this.smallSpace,
  );

  // Two filter objects with the same choices are equal, so Riverpod doesn't
  // reload the list when nothing really changed.
  @override
  bool operator ==(Object other) =>
      other is CatalogFilters &&
      other.search == search &&
      other.category == category &&
      other.placement == placement &&
      other.beginnerFriendly == beginnerFriendly &&
      other.petSafe == petSafe &&
      other.lowLight == lowLight &&
      other.edible == edible &&
      other.airPurifying == airPurifying &&
      other.smallSpace == smallSpace;

  @override
  int get hashCode => Object.hash(
    search,
    category,
    placement,
    beginnerFriendly,
    petSafe,
    lowLight,
    edible,
    airPurifying,
    smallSpace,
  );
}

/// Reads the shared plant catalog: GET /catalog and GET /catalog/{id}.
class CatalogRepository {
  CatalogRepository(this._dio);

  final Dio _dio;

  Future<List<CatalogPlant>> search(CatalogFilters filters) =>
      guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/catalog',
          queryParameters: filters.toQueryParameters(),
        );
        return response.data!
            .map((json) => CatalogPlant.fromJson(json as Map<String, dynamic>))
            .toList();
      });

  Future<CatalogPlant> get(int id) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>('/catalog/$id');
    return CatalogPlant.fromJson(response.data!);
  });

  /// Asks the AI to pick catalog plants that suit the quiz answers.
  Future<RecommendResult> recommend(RecommendQuiz quiz) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/catalog/recommend',
      data: quiz.toJson(),
      options: Options(receiveTimeout: const Duration(minutes: 2)),
    );
    return RecommendResult.fromJson(response.data!);
  });
}

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(ref.watch(apiClientProvider)),
);
