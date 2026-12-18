import 'package:dio/dio.dart';
import '../core/constants.dart';

class WeatherService {
  final Dio _dio = Dio();

  Future<Map<String, dynamic>> getCurrentWeather({
    double lat = AppConstants.defaultLat,
    double lon = AppConstants.defaultLon,
  }) async {
    final response = await _dio.get(
      'https://api.open-meteo.com/v1/forecast',
      queryParameters: {
        'latitude': lat,
        'longitude': lon,
        'current_weather': true,
      },
    );

    final data = response.data as Map<String, dynamic>;
    final current = data['current_weather'] as Map<String, dynamic>;
    final temp = (current['temperature'] as num).toDouble();

    return {
      'temperature': temp,
      'weatherCode': current['weathercode'],
      'windSpeed': current['windspeed'],
      'label': _tempToLabel(temp),
    };
  }

  String _tempToLabel(double temp) {
    if (temp > 32) return 'hot';
    if (temp > 24) return 'warm';
    if (temp > 15) return 'mild';
    return 'cold';
  }
}
