import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reading_plan_models.dart';

abstract interface class ReadingPlanReminderStore {
  Future<bool> requestPermission();
  Future<void> synchronize(ReadingPlanJourney? journey);
  Future<void> cancelJourney(String journeyId);
}

class ReadingPlanReminderService implements ReadingPlanReminderStore {
  ReadingPlanReminderService({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> _initialize() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(DateTime.now().timeZoneName));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    const initialization = InitializationSettings(
      android: android,
      iOS: ios,
    );
    await _plugin.initialize(settings: initialization);
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'eden_reading_plans',
            'Eden reading reminders',
            description: 'Daily reminders for your Bible reading journey.',
            importance: Importance.high,
          ),
        );
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    await _initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        ) ??
        true;
  }

  @override
  Future<void> synchronize(ReadingPlanJourney? journey) async {
    await _initialize();
    if (journey == null ||
        journey.status != ReadingJourneyStatus.active ||
        !journey.preferences.dailyReminderEnabled) {
      await cancelAllEdenReminders();
      return;
    }
    await cancelJourney(journey.id);
    var scheduled = 0;
    final now = DateTime.now();
    for (final day in journey.days) {
      if (scheduled >= 60) break;
      final date = day.date;
      if (date.isBefore(DateTime(now.year, now.month, now.day))) continue;
      final due = DateTime(
        date.year,
        date.month,
        date.day,
        journey.preferences.reminderHour,
        journey.preferences.reminderMinute,
      );
      final dueInZone = tz.TZDateTime.from(due, tz.local);
      if (dueInZone.isBefore(tz.TZDateTime.now(tz.local))) continue;

      final outstanding = day.chapters.length;
      if (outstanding == 0) continue;
      await _plugin.zonedSchedule(
        id: _notificationId(journey.id, day.dayNumber),
        title: 'Time for today’s Bible reading',
        body: outstanding == 1
            ? '${day.chapters.single.bookName} '
                '${day.chapters.single.chapterNumber} is waiting'
            : '$outstanding chapters are waiting in your reading journey',
        scheduledDate: dueInZone,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'eden_reading_plans',
            'Eden reading reminders',
            channelDescription:
                'Daily reminders for your Bible reading journey.',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: '/reading-plans/active',
      );
      scheduled++;
    }
  }

  @override
  Future<void> cancelJourney(String journeyId) async {
    await cancelAllEdenReminders();
  }

  Future<void> cancelAllEdenReminders() async {
    await _initialize();
    final pending = await _plugin.pendingNotificationRequests();
    for (final notification in pending) {
      if (notification.id >= 100000000 && notification.id < 2000000000) {
        await _plugin.cancel(id: notification.id);
      }
    }
  }

  int _notificationId(String journeyId, int dayNumber) {
    var hash = 0x811c9dc5;
    for (final codeUnit in '$journeyId:$dayNumber'.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return 100000000 + (hash % 100000000);
  }
}
