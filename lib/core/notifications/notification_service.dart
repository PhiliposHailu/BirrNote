import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart'
    as tz_data; // FIXED: Loads complete database!
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static const String eveningReviewPayload = 'evening_review';

  NotificationService._internal();
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _payloadStreamController =
      StreamController<String>.broadcast();

  Stream<String> get onPayloadTapped => _payloadStreamController.stream;

  // 1. INITIALIZE (Silent setup)
  Future<void> initialize() async {
    try {
      // Load the full worldwide timezone database
      tz_data.initializeTimeZones();

      // Fetch the Timezone identifier (e.g. Africa/Addis_Ababa)
      final currentTimeZoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(currentTimeZoneInfo.identifier));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Timezone lookup failed (${e.runtimeType}), falling back.');
      }
      try {
        tz.setLocalLocation(tz.getLocation('Africa/Addis_Ababa'));
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }
    }

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/launcher_icon',
    );
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload != null && response.payload!.isNotEmpty) {
          _payloadStreamController.add(response.payload!);
        }
      },
    );

    // Explicitly request permissions on first launch for Android 13+
    await checkFirstTimePrompt();
  }

  // 2. FIRST LAUNCH PROMPT LOGIC
  Future<void> checkFirstTimePrompt() async {
    final prefs = await SharedPreferences.getInstance();
    final hasPrompted = prefs.getBool('has_prompted_notifications') ?? false;

    if (!hasPrompted) {
      await requestPermission();
      await prefs.setBool('has_prompted_notifications', true);
    }
  }

  // 3. CHECK / REQUEST PERMISSION
  Future<bool> requestPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final granted = await androidPlugin?.requestNotificationsPermission();
    return granted ?? false;
  }

  // NEW: Request EXACT ALARM Permission (Android 14+ requirement)
  Future<bool> requestExactAlarmsPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    // Returns true if permission was granted, false if denied, null if older Android
    final granted = await androidPlugin?.requestExactAlarmsPermission();
    return granted ?? true;
  }

  // 4. SCHEDULE DAILY EVENING CHECK-IN (Unified Routine + Spending Reminder)
  Future<void> scheduleDailyReminder(
    int hour,
    int minute, {
    String? customTitle,
    String? customBody,
    String payload = eveningReviewPayload,
  }) async {
    await cancelReminder();

    const androidDetails = AndroidNotificationDetails(
      'daily_reminder_channel',
      'Evening Check-In',
      channelDescription: 'Daily evening check-in to review or log spending',
      importance: Importance.max,
      priority: Priority.high,
    );

    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    final title = customTitle ?? 'Evening Check-In 📝';
    final body =
        customBody ??
        'Review your spending or add today\'s extras in BirrNote.';

    if (kDebugMode) {
      debugPrint(
        'BirrNote scheduling daily check-in at $hour:$minute (${tz.local.name})',
      );
    }

    try {
      await _plugin.zonedSchedule(
        id: 100,
        title: title,
        body: body,
        payload: payload,
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Exact alarm blocked (${e.runtimeType}), using inexact.');
      }

      await _plugin.zonedSchedule(
        id: 100,
        title: title,
        body: body,
        payload: payload,
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  // 5. INSTANT TEST NOTIFICATION (With Large Icon support!)
  Future<void> showInstantNotification() async {
    const androidDetails = AndroidNotificationDetails(
      'instant_test_channel',
      'Test Notifications',
      channelDescription: 'Used to test if notifications are working',
      importance: Importance.max,
      priority: Priority.high,
    );

    await _plugin.show(
      id: 200,
      title: 'BirrNote Notifications Working! 🎉',
      body:
          'If you see this, your phone\'s local notification system is 100% operational.',
      notificationDetails: const NotificationDetails(android: androidDetails),
    );
  }

  // 5.5 SMS TRANSACTION NOTIFICATION
  Future<void> showSmsTransactionNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'sms_transactions_channel',
      'Bank Transactions',
      channelDescription: 'Alerts when a bank payment SMS is detected',
      importance: Importance.max,
      priority: Priority.high,
    );

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: const NotificationDetails(android: androidDetails),
    );
  }

  // 6. CANCEL REMINDER
  Future<void> cancelReminder() async {
    await _plugin.cancel(id: 100);
  }
}
