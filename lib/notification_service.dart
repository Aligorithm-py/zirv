import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'app_strings.dart';

class ZirvNotificationItem {
  final String title;
  final String body;
  final String timeLabel;
  final bool isMorning;

  const ZirvNotificationItem({
    required this.title,
    required this.body,
    required this.timeLabel,
    required this.isMorning,
  });
}

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  static const int _morningBaseId = 1000;
  static const int _eveningBaseId = 2000;

  /// Uygulama açılışında çağrılır
  static Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _plugin.initialize(initSettings);

    // Android 13+ ve iOS bildirim izinlerini iste
    await requestPermissions();
    _initialized = true;
  }

  static Future<void> requestPermissions() async {
    if (kIsWeb) return;

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
    await androidImpl?.requestExactAlarmsPermission();

    final iosImpl = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await iosImpl?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  /// Görev günlerinde sabah (09:00) ve akşam (20:30) bildirimlerini planlar.
  /// [taskDays]: Haftanın günleri (1 = Pazartesi ... 7 = Pazar). Boşsa tüm günler [1..7].
  static Future<void> syncTaskReminders({
    required AppLanguage language,
    required List<dynamic> tasks,
    List<int> taskDays = const [1, 2, 3, 4, 5, 6, 7],
    int morningHour = 9,
    int morningMinute = 0,
    int eveningHour = 20,
    int eveningMinute = 30,
  }) async {
    if (kIsWeb) return;
    if (!_initialized) await init();

    // Önce eski sabah/akşam bildirimlerini temizle
    for (int day = 1; day <= 7; day++) {
      await _plugin.cancel(_morningBaseId + day);
      await _plugin.cancel(_eveningBaseId + day);
    }

    // Aktif görev yoksa yeni bildirim planlama
    if (tasks.isEmpty) return;

    final isTr = language == AppLanguage.tr;
    final uncompletedTasks =
        tasks.where((t) => t is Map && t['completed'] != true).toList();
    final remainingCount = uncompletedTasks.length;

    final morningTitle = isTr
        ? 'ZİRV • Günaydın! Hedeflerin Seni Bekliyor'
        : 'ZİRV • Good Morning! Your Goals Await';
    final morningBody = isTr
        ? 'Bugün tamamlanacak ${tasks.length} görevin var. Güne odaklanarak başla!'
        : 'You have ${tasks.length} task(s) scheduled today. Start strong!';

    final eveningTitle = isTr
        ? 'ZİRV • Akşam Kontrolü'
        : 'ZİRV • Evening Check-In';
    final eveningBody = remainingCount > 0
        ? (isTr
            ? 'Gün bitmeden kalan $remainingCount görevini tamamla, serini koru!'
            : 'Complete your remaining $remainingCount task(s) before the day ends to keep your streak!')
        : (isTr
            ? 'Harika iş! Bugünün tüm görevlerini tamamladın.'
            : 'Great job! You completed all of today\'s tasks.');

    const androidDetails = AndroidNotificationDetails(
      'zirv_daily_reminders',
      'ZİRV Görev Hatırlatıcıları',
      channelDescription: 'Görev günlerinde sabah ve akşam hatırlatma bildirimleri',
      importance: Importance.high,
      priority: Priority.high,
    );

    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
    );

    final activeDays = taskDays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : taskDays;

    for (final weekday in activeDays) {
      if (weekday < 1 || weekday > 7) continue;

      // 1. Sabah Bildirimi
      final morningDate = _nextInstanceOfWeekdayAndTime(
        weekday: weekday,
        hour: morningHour,
        minute: morningMinute,
      );
      await _plugin.zonedSchedule(
        _morningBaseId + weekday,
        morningTitle,
        morningBody,
        morningDate,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );

      // 2. Akşam Bildirimi
      final eveningDate = _nextInstanceOfWeekdayAndTime(
        weekday: weekday,
        hour: eveningHour,
        minute: eveningMinute,
      );
      await _plugin.zonedSchedule(
        _eveningBaseId + weekday,
        eveningTitle,
        eveningBody,
        eveningDate,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  static tz.TZDateTime _nextInstanceOfWeekdayAndTime({
    required int weekday,
    required int hour,
    required int minute,
  }) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// Uygulama içi bildirim panelinde gösterilecek sabah & akşam bildirim özetleri
  static List<ZirvNotificationItem> buildInAppNotifications({
    required bool isTr,
    required List<dynamic> tasks,
  }) {
    if (tasks.isEmpty) {
      return [
        ZirvNotificationItem(
          title: isTr ? 'Ada • AI Mentör' : 'Ada • AI Mentor',
          body: isTr
              ? 'Henüz aktif görevin yok. Hedefini belirlediğinde görev günlerinde sabah (09:00) ve akşam (20:30) bildirim alacaksın.'
              : 'No active tasks yet. Once you set a goal, you will receive morning (09:00) and evening (20:30) reminders on task days.',
          timeLabel: isTr ? 'Bilgi' : 'Info',
          isMorning: true,
        ),
      ];
    }

    final remaining =
        tasks.where((t) => t is Map && t['completed'] != true).length;

    return [
      ZirvNotificationItem(
        title: isTr
            ? 'Sabah Hatırlatması • 09:00'
            : 'Morning Reminder • 09:00',
        body: isTr
            ? 'Bugün planlanan ${tasks.length} görevin var. İlk görevinle serini başlat!'
            : 'You have ${tasks.length} task(s) planned today. Start your streak with your first task!',
        timeLabel: '09:00',
        isMorning: true,
      ),
      ZirvNotificationItem(
        title: isTr
            ? 'Akşam Hatırlatması • 20:30'
            : 'Evening Reminder • 20:30',
        body: remaining > 0
            ? (isTr
                ? 'Gün bitmeden kalan $remaining görevini tamamla ve +1 Gün Seri kazan!'
                : 'Complete your remaining $remaining task(s) before the day ends to earn +1 Day Streak!')
            : (isTr
                ? 'Bugünün tüm görevlerini tamamladın! Yarın sabah 09:00\'da görüşürüz.'
                : 'You completed all tasks for today! See you tomorrow at 09:00.'),
        timeLabel: '20:30',
        isMorning: false,
      ),
    ];
  }
}