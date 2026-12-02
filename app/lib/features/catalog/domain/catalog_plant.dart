import 'package:material_ui/material_ui.dart';

import '../../../core/api_enum.dart';

/// The catalog's value lists. Each enum knows the exact text the API uses
/// (`apiName`) and the words we show people (`label`).

enum PlantCategory implements ApiEnum {
  houseplant('houseplant', 'Houseplant', 'Houseplants', Icons.yard),
  succulent('succulent', 'Succulent', 'Succulents', Icons.spa),
  herb('herb', 'Herb', 'Herbs', Icons.eco),
  vegetable('vegetable', 'Vegetable', 'Vegetables', Icons.grass),
  fruit('fruit', 'Fruit', 'Fruit', Icons.park),
  flower('flower', 'Flower', 'Flowers', Icons.local_florist);

  const PlantCategory(this.apiName, this.label, this.pluralLabel, this.icon);

  @override
  final String apiName;
  final String label;
  final String pluralLabel;
  final IconData icon;
}

enum Difficulty implements ApiEnum {
  easy('easy', 'Easy'),
  medium('medium', 'Some care'),
  hard('hard', 'Tricky');

  const Difficulty(this.apiName, this.label);

  @override
  final String apiName;
  final String label;
}

enum LightLevel implements ApiEnum {
  low('low', 'Low light', 'Copes a few metres from a window'),
  medium('medium', 'Medium light', 'Near a window, or part shade outside'),
  bright(
    'bright',
    'Bright, indirect',
    'Close to a bright window, little harsh sun',
  ),
  fullSun('full_sun', 'Full sun', '6+ hours of direct sun a day');

  const LightLevel(this.apiName, this.label, this.explanation);

  @override
  final String apiName;
  final String label;
  final String explanation;
}

enum Humidity implements ApiEnum {
  low('low', 'Low', 'Normal room air is fine'),
  medium('medium', 'Medium', 'Average humidity'),
  high('high', 'High', 'Likes moist air: a bathroom or pebble tray helps');

  const Humidity(this.apiName, this.label, this.explanation);

  @override
  final String apiName;
  final String label;
  final String explanation;
}

enum PlantSize implements ApiEnum {
  small('small', 'Small', 'Under 30 cm, fits a windowsill'),
  medium('medium', 'Medium', '30 cm to 1 m'),
  large('large', 'Large', 'Over 1 m');

  const PlantSize(this.apiName, this.label, this.explanation);

  @override
  final String apiName;
  final String label;
  final String explanation;
}

/// One kind of plant from the shared catalog (GET /catalog).
class CatalogPlant {
  const CatalogPlant({
    required this.id,
    required this.slug,
    required this.commonName,
    required this.scientificName,
    required this.category,
    required this.description,
    required this.difficulty,
    required this.light,
    required this.waterEveryDays,
    required this.humidity,
    required this.tempMinC,
    required this.tempMaxC,
    required this.petSafe,
    required this.indoor,
    required this.outdoor,
    required this.edible,
    required this.airPurifying,
    required this.size,
    required this.tips,
    required this.commonProblems,
  });

  factory CatalogPlant.fromJson(Map<String, dynamic> json) => CatalogPlant(
    id: json['id'] as int,
    slug: json['slug'] as String,
    commonName: json['common_name'] as String,
    scientificName: json['scientific_name'] as String,
    category: fromApi(PlantCategory.values, json['category'] as String),
    description: json['description'] as String,
    difficulty: fromApi(Difficulty.values, json['difficulty'] as String),
    light: fromApi(LightLevel.values, json['light'] as String),
    waterEveryDays: json['water_every_days'] as int,
    humidity: fromApi(Humidity.values, json['humidity'] as String),
    tempMinC: json['temp_min_c'] as int,
    tempMaxC: json['temp_max_c'] as int,
    petSafe: json['pet_safe'] as bool,
    indoor: json['indoor'] as bool,
    outdoor: json['outdoor'] as bool,
    edible: json['edible'] as bool,
    airPurifying: json['air_purifying'] as bool,
    size: fromApi(PlantSize.values, json['size'] as String),
    tips: List<String>.from(json['tips'] as List),
    commonProblems: List<String>.from(json['common_problems'] as List),
  );

  final int id;
  final String slug;
  final String commonName;
  final String scientificName;
  final PlantCategory category;
  final String description;
  final Difficulty difficulty;
  final LightLevel light;
  final int waterEveryDays;
  final Humidity humidity;
  final int tempMinC;
  final int tempMaxC;
  final bool petSafe;
  final bool indoor;
  final bool outdoor;
  final bool edible;
  final bool airPurifying;
  final PlantSize size;
  final List<String> tips;
  final List<String> commonProblems;

  String get whereItGrows => switch ((indoor, outdoor)) {
    (true, true) => 'Indoors or outdoors',
    (true, false) => 'Indoors',
    _ => 'Outdoors',
  };
}
