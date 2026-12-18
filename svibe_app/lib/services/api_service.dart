import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../core/constants.dart';

class ApiService {
  final Dio _dio;

  ApiService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConstants.apiBaseUrl,
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(seconds: 120),
            ));

  Future<Map<String, dynamic>> getRecommendations({
    required String userId,
    String weather = 'auto',
    String occasion = 'casual',
    int topK = 3,
  }) async {
    final response = await _dio.post('/recommend', data: {
      'user_id': userId,
      'weather': weather,
      'occasion': occasion,
      'top_k': topK,
    });
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> processImage(
    Uint8List imageBytes, {
    String category = 'tops',
  }) async {
    final formData = FormData.fromMap({
      'image': MultipartFile.fromBytes(imageBytes, filename: 'photo.jpg'),
      'category': category,
    });
    final response = await _dio.post('/process-image', data: formData);
    return response.data as Map<String, dynamic>;
  }

  Future<void> sendFeedback({
    required String userId,
    required Map<String, String> outfitSlots,
    required String action,
  }) async {
    await _dio.post('/feedback', data: {
      'user_id': userId,
      'outfit_slots': outfitSlots,
      'action': action,
    });
  }

  Future<Map<String, dynamic>> analyzeColor(Uint8List imageBytes) async {
    final formData = FormData.fromMap({
      'image': MultipartFile.fromBytes(imageBytes, filename: 'selfie.jpg'),
    });
    final response = await _dio.post('/analyze-color', data: formData);
    return response.data as Map<String, dynamic>;
  }
}
