import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class TimezoneService {
  TimezoneService._();
  static final TimezoneService instance = TimezoneService._();

  static const String defaultTimezone = 'Asia/Kolkata';

  bool _initialized = false;
  String _currentTimezone = defaultTimezone;

  String get currentTimezone => _currentTimezone;

  void initialize([String? initialTimezone]) {
    if (!_initialized) {
      tz_data.initializeTimeZones();
      _initialized = true;
    }
    setTimezone(initialTimezone ?? defaultTimezone);
  }

  void setTimezone(String locationName) {
    if (!_initialized) {
      tz_data.initializeTimeZones();
      _initialized = true;
    }
    try {
      final location = tz.getLocation(locationName);
      tz.setLocalLocation(location);
      _currentTimezone = locationName;
    } catch (_) {
      final fallback = tz.getLocation(defaultTimezone);
      tz.setLocalLocation(fallback);
      _currentTimezone = defaultTimezone;
    }
  }

  tz.TZDateTime now() {
    if (!_initialized) initialize();
    return tz.TZDateTime.now(tz.local);
  }

