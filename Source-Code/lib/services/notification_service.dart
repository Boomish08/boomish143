import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../data/models/booking.dart';
import '../data/models/reminder_preferences.dart';
import 'reminder_planner.dart';

/// Notification boundary so widgets, controller tests and integration tests
/// can swap the real Android implementation for a fake.
abstract class NotificationGateway {
  Future<void> initialize();

  Future<void> syncReminders({
    required List<Booking> bookings,
    required ReminderPreferences preferences,
  });

  Future<bool> notificationsEnabled();

  Future<bool> requestPermission();

  Future<void> showTestNotification();

  Future<void> openSystemSettings();
}

/// flutter_local_notifications implementation for Android.
class LocalNotificationService implements NotificationGateway {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'notifyloop_reminders';
  static const String channelName = 'Booking reminders';
  static const String channelDescription =
      'Upcoming events and payment deadlines for your bookings';

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        icon: 'ic_notification',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
        category: AndroidNotificationCategory.reminder,
        styleInformation: BigTextStyleInformation(''),
      );

  static const NotificationDetails _details = NotificationDetails(
    android: _androidDetails,
  );

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _timeZonesReady = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    await _prepareTimeZones();

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    );
    await _plugin.initialize(settings: settings);

    await _android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
    _initialized = true;
  }

  Future<void> _prepareTimeZones() async {
    if (_timeZonesReady) return;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Keep reminders usable even if the platform cannot report an IANA name.
      tz.setLocalLocation(tz.UTC);
    }
    _timeZonesReady = true;
  }

  @override
  Future<void> syncReminders({
    required List<Booking> bookings,
    required ReminderPreferences preferences,
  }) async {
    await initialize();

    // Only pending (scheduled) notifications are cleared; already delivered
    // notifications stay in the shade until the user dismisses them.
    await _plugin.cancelAllPendingNotifications();

    final plans = ReminderPlanner.plan(
      bookings: bookings,
      preferences: preferences,
      now: DateTime.now(),
    );

    for (final plan in plans) {
      await _plugin.zonedSchedule(
        id: plan.id,
        title: plan.title,
        body: plan.body,
        scheduledDate: tz.TZDateTime.from(plan.triggerAt, tz.local),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            icon: 'ic_notification',
            importance: Importance.high,
            priority: Priority.high,
            enableVibration: true,
            playSound: true,
            category: AndroidNotificationCategory.reminder,
            styleInformation: BigTextStyleInformation(plan.body),
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: plan.payload,
      );
    }
  }

  @override
  Future<bool> notificationsEnabled() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> showTestNotification() async {
    await initialize();
    await _plugin.show(
      id: ReminderPlanner.testNotificationId,
      title: 'Notifyloop reminders are on',
      body: "You'll be notified about upcoming events and payment deadlines.",
      notificationDetails: _details,
      payload: 'test',
    );
  }

  @override
  Future<void> openSystemSettings() async {
    await _android?.openAppNotificationSettings();
  }
}
