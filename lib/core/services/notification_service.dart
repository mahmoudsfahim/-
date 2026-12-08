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
  static const String channelDesc = 'تنبيه يومي لمتابعة ورد التلاوة والحفظ في تطبيق جَوِّدْ';

  static const String sacredChannelId = 'jood_sacred_months';
  static const String sacredChannelName = 'إشعارات الأشهر الحرم';
  static const String sacredChannelDesc =
      'تنبيهات دخول الأشهر الحرم والمناسبات الهجرية المباركة (مثل أول يوم من شهر رجب)';

  static const String rajabTitle = 'هلّ شهر رجب المبارك 🌙';
  static const String rajabBody =
      'اليوم هو أول أيام شهر رجب، وهو من الأشهر الحرم التي يُعظّم فيها الأجر؛ فأكثروا فيه من الطاعات والعمل الصالح.';

  static const List<int> _rajabNotificationIds = [2001, 2002, 2003];
  static const int _rajabTestNotificationId = 2099;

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
        sacredChannelId,
        sacredChannelName,
        description: sacredChannelDesc,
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
      '﴿ أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ ﴾ - افتح تطبيق جَوِّدْ واستكمل وردك اليوم.',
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
      'تطبيق جَوِّدْ | القرآن الكريم',
      'تم تفعيل التذكيرات اليومية بنجاح.',
      notificationDetails,
      payload: 'confirmed',
    );
  }

  /// Schedules local notifications for the next 3 consecutive occurrences of
  /// **1 Rajab** (at 08:00 AM local time), respecting the user's Hijri [dayOffset].
  static Future<bool> scheduleRajabNotification({
    int dayOffset = 0,
    bool promptPermission = true,
  }) async {
    final granted = promptPermission ? await requestPermission() : await hasPermission();
    if (!granted) return false;

    await cancelRajabNotification();

    final now = DateTime.now();
    final upcomingDates = HijriCalendarService.upcomingRajabDates(
      now,
      count: _rajabNotificationIds.length,
      dayOffset: dayOffset,
      hour: 8,
      minute: 0,
    );

    const androidDetails = AndroidNotificationDetails(
      sacredChannelId,
      sacredChannelName,
      channelDescription: sacredChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(rajabBody),
      icon: '@mipmap/ic_launcher',
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    for (int i = 0; i < upcomingDates.length && i < _rajabNotificationIds.length; i++) {
      final dt = upcomingDates[i];
      final tzDate = tz.TZDateTime(
        tz.local,
        dt.year,
        dt.month,
        dt.day,
        dt.hour,
        dt.minute,
      );
      await _notificationsPlugin.zonedSchedule(
        _rajabNotificationIds[i],
        rajabTitle,
        rajabBody,
        tzDate,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'sacred_month_rajab',
      );
    }

    return true;
  }

  static Future<void> cancelRajabNotification() async {
    for (final id in _rajabNotificationIds) {
      await _notificationsPlugin.cancel(id);
    }
  }

  /// Immediately displays the 1 Rajab notification so users/developers can test it.
  static Future<bool> showRajabTestNotification() async {
    final granted = await requestPermission();
    if (!granted) return false;

    const androidDetails = AndroidNotificationDetails(
      sacredChannelId,
      sacredChannelName,
      channelDescription: sacredChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(rajabBody),
      icon: '@mipmap/ic_launcher',
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await _notificationsPlugin.show(
      _rajabTestNotificationId,
      rajabTitle,
      rajabBody,
      notificationDetails,
      payload: 'sacred_month_rajab_test',
    );
    return true;
  }

  /// Silently refreshes the rolling 3-year 1 Rajab schedule on app startup if enabled.
  static Future<void> syncRajabNotificationIfEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('setting_rajab_notification_enabled') ?? false;
      if (!enabled) return;
      final offset = prefs.getInt('setting_hijri_day_offset') ?? 0;
      await scheduleRajabNotification(dayOffset: offset, promptPermission: false);
    } catch (_) {}
  }
}