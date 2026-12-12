import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'hijri_calendar_service.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'jood_daily_reminder';
  static const String channelName = 'تذكير الورد القرآني';
  static const String channelDesc = 'تنبيه يومي لمتابعة ورد التلاوة والحفظ في تطبيق جُود';

  static const String hijriMonthChannelId = 'jood_hijri_months';
  static const String hijriMonthChannelName = 'بداية الأشهر الهجرية';
  static const String hijriMonthChannelDesc =
      'إشعار تلقائي في اليوم الأول من كل شهر هجري';

  static const String hijriMonthTitle = 'بداية شهر هجري جديد';

  static String buildHijriMonthNotificationBody(HijriDate hijriDate) {
    return 'مبارك عليكم دخول شهر ${hijriDate.monthNameAr} ${hijriDate.year} هـ';
  }

  static const List<int> _legacyRajabNotificationIds = [2001, 2002, 2003, 2099];
  static const List<int> _hijriMonthNotificationIds = [
    2101,
    2102,
    2103,
    2104,
    2105,
    2106,
    2107,
    2108,
    2109,
    2110,
    2111,
    2112,
  ];

  static Future<void> initialize() async {
    tz.initializeTimeZones();
    try {
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('UTC'));
      } catch (_) {}
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        if (kDebugMode) print('Notification clicked: ${response.payload}');
      },
    );

    final androidPlugin = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    // Create Android notification channels for Android 8.0+
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDesc,
        importance: Importance.high,
      ),
    );

    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        hijriMonthChannelId,
        hijriMonthChannelName,
        description: hijriMonthChannelDesc,
        importance: Importance.high,
      ),
    );
  }

  static Future<bool> requestPermission() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  static Future<bool> hasPermission() async {
    final status = await Permission.notification.status;
    return status.isGranted;
  }

  /// Schedule daily reminder at hour:minute persisting across reboots.
  /// Returns true if permission granted and reminder was scheduled.
  static Future<bool> scheduleDailyReminder({int hour = 20, int minute = 0}) async {
    final granted = await requestPermission();
    if (!granted) return false;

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

    const androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await _notificationsPlugin.zonedSchedule(
      1001,
      'حان موعد وردك اليومي ✨',
      '﴿ أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ ﴾ - افتح تطبيق جُود واستكمل وردك اليوم.',
      scheduledDate,
      notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'daily_wird',
    );
    return true;
  }

  static Future<void> cancelDailyReminder() async {
    await _notificationsPlugin.cancel(1001);
  }

  static Future<void> showInstantReminder() async {
    const androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await _notificationsPlugin.show(
      1002,
      'تطبيق جُود | القرآن الكريم',
      'تم تفعيل التذكيرات اليومية بنجاح.',
      notificationDetails,
      payload: 'confirmed',
    );
  }

  /// Schedules automatic notifications for the upcoming 12 occurrences of
  /// the **1st day of each Hijri month** (at 08:00 AM local time), using the
  /// user's Hijri [dayOffset] (-2..+2).
  static Future<bool> scheduleMonthlyHijriNotifications({
    int dayOffset = 0,
    bool promptPermission = false,
  }) async {
    await cancelMonthlyHijriNotifications();

    final granted = promptPermission ? await requestPermission() : await hasPermission();
    if (!granted) return false;

    final now = DateTime.now();
    final upcomingMonths = HijriCalendarService.upcomingHijriMonthStarts(
      now,
      count: _hijriMonthNotificationIds.length,
      dayOffset: dayOffset,
      hour: 8,
      minute: 0,
    );

    for (int i = 0; i < upcomingMonths.length && i < _hijriMonthNotificationIds.length; i++) {
      final item = upcomingMonths[i];
      final dt = item.scheduledDateTime;
      final body = buildHijriMonthNotificationBody(item.hijriDate);
      final tzDate = tz.TZDateTime(
        tz.local,
        dt.year,
        dt.month,
        dt.day,
        dt.hour,
        dt.minute,
      );
      final notificationDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          hijriMonthChannelId,
          hijriMonthChannelName,
          channelDescription: hijriMonthChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(body),
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(),
      );

      await _notificationsPlugin.zonedSchedule(
        _hijriMonthNotificationIds[i],
        hijriMonthTitle,
        body,
        tzDate,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'hijri_month_start_${item.hijriDate.year}_${item.hijriDate.month}',
      );
    }

    return true;
  }

  static Future<void> cancelMonthlyHijriNotifications() async {
    for (final id in _legacyRajabNotificationIds) {
      await _notificationsPlugin.cancel(id);
    }
    for (final id in _hijriMonthNotificationIds) {
      await _notificationsPlugin.cancel(id);
    }
  }

  /// Refreshes the rolling 12-month schedule for the 1st day of every Hijri month.
  static Future<void> syncMonthlyHijriNotifications({
    int? dayOffset,
    bool promptPermission = false,
  }) async {
    try {
      int effectiveOffset = (dayOffset ?? 0).clamp(-2, 2);
      if (dayOffset == null) {
        final prefs = await SharedPreferences.getInstance();
        effectiveOffset = (prefs.getInt('setting_hijri_day_offset') ?? 0).clamp(-2, 2);
      }
      await scheduleMonthlyHijriNotifications(
        dayOffset: effectiveOffset,
        promptPermission: promptPermission,
      );
    } catch (_) {}
  }
}