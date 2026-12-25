import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const int focusCompletionNotificationId = 90001;

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      // Safe no-op in headless test or unsupported platform environments.
    }
  }

  Future<bool> requestPermissions() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    final granted = await android.requestNotificationsPermission();
    return granted ?? true;
  }

  Future<void> scheduleDailyHabitReminder({
    required String habitId,
    required String habitName,
    required int minutesFromMidnight,
    int scheduleDaysMask = 127,
  }) async {
    await initialize();
    if (!_initialized) return;
    await requestPermissions();
    await cancelHabitReminder(habitId);

    final hour = minutesFromMidnight ~/ 60;
    final minute = minutesFromMidnight % 60;
    final now = tz.TZDateTime.now(tz.local);

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'habit_reminders',
        'Habit Reminders',
        channelDescription: 'Scheduled reminders for your MithPoint habits',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    if (scheduleDaysMask == 127 || scheduleDaysMask == 0) {
      var scheduled =
          tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      await _scheduleWithFallback(
        id: habitId.hashCode & 0x7FFFFFFF,
        title: 'Habit Reminder',
        body: 'Time for: $habitName',
        scheduled: scheduled,
        details: details,
        match: DateTimeComponents.time,
      );
      return;
    }

    // Schedule per selected weekday (bit 0 = Monday .. bit 6 = Sunday)
    for (var dayIdx = 0; dayIdx < 7; dayIdx++) {
      if ((scheduleDaysMask & (1 << dayIdx)) == 0) continue;
      final targetWeekday = dayIdx + 1; // DateTime.monday == 1
      var scheduled =
          tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      while (scheduled.weekday != targetWeekday || scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      await _scheduleWithFallback(
        id: ((habitId.hashCode ^ (dayIdx + 1)) & 0x7FFFFFFF),
        title: 'Habit Reminder',
        body: 'Time for: $habitName',
        scheduled: scheduled,
        details: details,
        match: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  Future<void> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduled,
    required NotificationDetails details,
    required DateTimeComponents match,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: match,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: match,
        );
      } catch (_) {}
    }
  }

  Future<void> cancelHabitReminder(String habitId) async {
    await initialize();
    if (!_initialized) return;
    await _plugin.cancel(id: habitId.hashCode & 0x7FFFFFFF);
    for (var dayIdx = 0; dayIdx < 7; dayIdx++) {
      await _plugin.cancel(id: ((habitId.hashCode ^ (dayIdx + 1)) & 0x7FFFFFFF));
    }
  }

  Future<void> scheduleFocusCompletion({
    required DateTime endTimeUtc,
    required String label,
  }) async {
    await initialize();
    if (!_initialized) return;
    final scheduled = tz.TZDateTime.from(endTimeUtc, tz.local);
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'focus_timer',
        'Focus Timer',
        channelDescription: 'Notifications when focus or break timers complete',
        importance: Importance.max,
        priority: Priority.high,
      ),
    );

    try {
      await _plugin.zonedSchedule(
        id: focusCompletionNotificationId,
        title: 'Focus Session Complete',
        body: '$label finished. Great work!',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: focusCompletionNotificationId,
          title: 'Focus Session Complete',
          body: '$label finished. Great work!',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (_) {}
    }
  }

  Future<void> cancelFocusCompletion() async {
    await initialize();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: focusCompletionNotificationId);
    } catch (_) {}
  }

  Future<void> scheduleWaterReminders({required List<int> hours}) async {
    await initialize();
    if (!_initialized) return;
    await cancelWaterReminders();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'water_reminders',
        'Water Reminders',
        channelDescription: 'Custom hydration reminders',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    final now = tz.TZDateTime.now(tz.local);
    for (final h in hours) {
      var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, 0);
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      try {
        await _plugin.zonedSchedule(
          id: 9000 + h,
          title: 'Hydration Check',
          body: 'Time to log water in MithPoint!',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } catch (_) {}
    }
  }

  Future<void> cancelWaterReminders() async {
    await initialize();
    if (!_initialized) return;
    for (var h = 0; h < 24; h++) {
      try {
        await _plugin.cancel(id: 9000 + h);
      } catch (_) {}
    }
  }

  Future<void> showImmediateNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await initialize();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'mithpoint_general',
        'MithPoint Alerts',
        channelDescription: 'General MithPoint alerts',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }
}
