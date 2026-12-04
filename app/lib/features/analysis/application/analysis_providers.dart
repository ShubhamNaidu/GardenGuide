import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../data/analysis_repository.dart';
import '../domain/analysis.dart';

/// One photo check by id (the result screen).
final analysisProvider = FutureProvider.autoDispose.family<PlantAnalysis, int>(
  (ref, id) => ref.watch(analysisRepositoryProvider).get(id),
  retry: noRetry,
);

/// The photo that was checked, as JPEG bytes.
final analysisPhotoProvider = FutureProvider.autoDispose.family<Uint8List, int>(
  (ref, id) => ref.watch(analysisRepositoryProvider).photo(id),
  retry: noRetry,
);

/// A plant's latest photo. Not autoDispose: lists show the same small photos
/// again and again, so we keep them in memory. Invalidate it after a new photo
/// is saved to the plant.
final plantPhotoProvider = FutureProvider.family<Uint8List, int>(
  (ref, plantId) => ref.watch(analysisRepositoryProvider).plantPhoto(plantId),
  retry: noRetry,
);

/// A plant's photo checks, newest first (the plant page).
final plantAnalysesProvider = FutureProvider.autoDispose
    .family<List<AnalysisSummary>, int>(
      (ref, plantId) => ref.watch(analysisRepositoryProvider).forPlant(plantId),
      retry: noRetry,
    );
