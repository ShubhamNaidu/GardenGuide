import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../plants/domain/plant.dart';
import '../domain/analysis.dart';

/// Photo checks: /analysis and the plant photo endpoints.
/// Every method throws [ApiException] with a readable message on failure.
class AnalysisRepository {
  AnalysisRepository(this._dio);

  final Dio _dio;

  /// The AI looks closely and thinks before answering, which can take
  /// 20-60 seconds, much longer than the app's normal 30 s limit.
  static const _aiTimeout = Duration(minutes: 3);

  /// Uploads a photo (a file on the phone) and returns Claude's analysis.
  Future<PlantAnalysis> analyze({
    required String photoPath,
    String? note,
    int? plantId,
  }) => guardApi(() async {
    // multipart/form-data: the photo as a file part, the rest as text fields.
    final form = FormData.fromMap({
      'photo': await MultipartFile.fromFile(
        photoPath,
        filename: 'plant.jpg',
        contentType: DioMediaType('image', 'jpeg'),
      ),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'plant_id': ?plantId?.toString(),
    });
    final response = await _dio.post<Map<String, dynamic>>(
      '/analysis',
      data: form,
      options: Options(sendTimeout: _aiTimeout, receiveTimeout: _aiTimeout),
    );
    return PlantAnalysis.fromJson(response.data!);
  });

  Future<PlantAnalysis> get(int id) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>('/analysis/$id');
    return PlantAnalysis.fromJson(response.data!);
  });

  /// Photos come back as raw JPEG bytes. We fetch them through Dio (not
  /// Image.network) so the login token is sent along.
  Future<Uint8List> photo(int analysisId) =>
      _bytes('/analysis/$analysisId/photo');

  Future<Uint8List> plantPhoto(int plantId) => _bytes('/plants/$plantId/photo');

  Future<Uint8List> _bytes(String path) => guardApi(() async {
    final response = await _dio.get<List<int>>(
      path,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  });

  /// Saves the analysis: creates the plant (or updates [plantId]) and turns
  /// the chosen actions into tasks. Returns the plant and how many tasks.
  Future<(Plant, int)> save(
    int analysisId, {
    int? plantId,
    String? nickname,
    List<int> actionIndexes = const [],
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/analysis/$analysisId/save',
      data: {
        'plant_id': ?plantId,
        if (nickname != null && nickname.trim().isNotEmpty)
          'nickname': nickname.trim(),
        'action_indexes': actionIndexes,
      },
    );
    final data = response.data!;
    return (
      Plant.fromJson(data['plant'] as Map<String, dynamic>),
      data['tasks_created'] as int,
    );
  });

  Future<List<AnalysisSummary>> forPlant(int plantId) => guardApi(() async {
    final response = await _dio.get<List<dynamic>>('/plants/$plantId/analyses');
    return response.data!
        .map((json) => AnalysisSummary.fromJson(json as Map<String, dynamic>))
        .toList();
  });
}

final analysisRepositoryProvider = Provider<AnalysisRepository>(
  (ref) => AnalysisRepository(ref.watch(apiClientProvider)),
);
