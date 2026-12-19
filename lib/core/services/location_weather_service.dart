import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class LocationWeatherSnapshot {
  const LocationWeatherSnapshot({
    required this.locationName,
    this.latitude,
    this.longitude,
    this.weatherSummary = '',
  });

  final String locationName;
  final double? latitude;
  final double? longitude;
  final String weatherSummary;
}

class LocationWeatherService {
  LocationWeatherService._();
  static final LocationWeatherService instance = LocationWeatherService._();

  static const _channel = MethodChannel('com.mithpoint.mithpoint/location');

  Future<LocationWeatherSnapshot?> fetchCurrentLocationAndWeather({
    bool includeWeather = true,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getCurrentLocation');
      if (raw == null) return null;
      final lat = (raw['latitude'] as num?)?.toDouble();
      final lon = (raw['longitude'] as num?)?.toDouble();
      final name = (raw['locationName'] as String?)?.trim() ?? '';

      var weather = '';
      if (includeWeather && lat != null && lon != null) {
        weather = await fetchWeatherForCoordinates(lat, lon);
      }

      if (name.isEmpty && lat == null) return null;
      return LocationWeatherSnapshot(
        locationName: name.isNotEmpty
            ? name
            : '${lat!.toStringAsFixed(3)}, ${lon!.toStringAsFixed(3)}',
        latitude: lat,
        longitude: lon,
        weatherSummary: weather,
      );
    } catch (_) {
      return null;
    }
  }

  Future<String> fetchWeatherForCoordinates(double lat, double lon) async {
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current_weather=true',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return '';
      final map = jsonDecode(res.body) as Map<String, dynamic>;
      final cw = map['current_weather'] as Map<String, dynamic>?;
      if (cw == null) return '';
      final temp = (cw['temperature'] as num?)?.round();
      final code = (cw['weathercode'] as num?)?.toInt() ?? -1;
      final desc = _describeWmoCode(code);
      if (temp == null) return desc;
      return desc.isEmpty ? '$temp°C' : '$temp°C • $desc';
    } catch (_) {
      return '';
    }
  }

  static String _describeWmoCode(int code) {
    if (code == 0) return 'Clear';
    if (code >= 1 && code <= 3) return 'Partly Cloudy';
    if (code == 45 || code == 48) return 'Foggy';
    if (code >= 51 && code <= 67) return 'Rain';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Showers';
    if (code >= 95) return 'Thunderstorm';
    return '';
  }
}
