/// An enum whose values are sent to / received from the API as text.
///
/// Dart names are camelCase (`fullSun`) but the API uses snake_case
/// (`full_sun`), so every value carries its exact API spelling.
abstract interface class ApiEnum {
  String get apiName;
}

/// Finds the value the server meant, e.g. `fromApi(LightLevel.values, 'full_sun')`.
T fromApi<T extends ApiEnum>(List<T> values, String apiName) =>
    values.firstWhere(
      (value) => value.apiName == apiName,
      orElse: () => throw FormatException('Unknown value "$apiName"'),
    );

/// Same, but null stays null.
T? fromApiOrNull<T extends ApiEnum>(List<T> values, String? apiName) =>
    apiName == null ? null : fromApi(values, apiName);
