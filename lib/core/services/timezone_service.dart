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

  tz.TZDateTime toLocal(DateTime dt) {
    if (!_initialized) initialize();
    return tz.TZDateTime.from(dt.toUtc(), tz.local);
  }

  String dateKeyFor(DateTime dt) {
    final local = toLocal(dt);
    return DateFormat('yyyy-MM-dd').format(local);
  }

  String todayKey() => dateKeyFor(now());

  DateTime parseDateKey(String dateKey) {
    final parts = dateKey.split('-');
    return tz.TZDateTime(
      tz.local,
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  String formatDisplayDate(String dateKey) {
    final dt = parseDateKey(dateKey);
    return DateFormat('EEE, dd-MM-yyyy').format(dt);
  }

  String formatDdMmYyyy(DateTime dt) {
    return DateFormat('dd-MM-yyyy').format(toLocal(dt));
  }

  String normalizeDdMmYyyy(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    if (RegExp(r'^\d{2}-\d{2}-\d{4}$').hasMatch(s)) return s;
    final ymd = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(s);
    if (ymd != null) {
      final y = int.parse(ymd.group(1)!);
      final m = int.parse(ymd.group(2)!);
      final d = int.parse(ymd.group(3)!);
      if (y <= 0) {
        return '${d.toString().padLeft(2, '0')}-${m.toString().padLeft(2, '0')}';
      }
      return '${d.toString().padLeft(2, '0')}-${m.toString().padLeft(2, '0')}-${y.toString().padLeft(4, '0')}';
    }
    final zeroMd = RegExp(r'^(?:0+|--)[-/]?(\d{1,2})[-/](\d{1,2})$').firstMatch(s);
    if (zeroMd != null) {
      final m = int.parse(zeroMd.group(1)!);
      final d = int.parse(zeroMd.group(2)!);
      return '${d.toString().padLeft(2, '0')}-${m.toString().padLeft(2, '0')}';
    }
    return s;
  }

  String formatTime(DateTime dt) {
    return DateFormat('h:mm a').format(toLocal(dt));
  }

  static const List<String> commonTimezones = [
    'Asia/Kolkata',
    'UTC',
    'America/New_York',
    'America/Los_Angeles',
    'Europe/London',
    'Europe/Berlin',
    'Asia/Dubai',
    'Asia/Singapore',
    'Asia/Tokyo',
    'Australia/Sydney',
  ];
}
