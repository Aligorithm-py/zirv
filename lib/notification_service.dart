import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'app_strings.dart';
import 'local_store.dart';
import 'plan_engine.dart';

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
    tz.setLocalLocation(_deviceLocation());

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

  // ─────────────── Günlük motivasyon (12:00 / 16:00 / 21:00) ───────────────
  static const int _dailyBaseId = 6000; // 6000 + gün*3 + saat sırası
  static const int _dailyDays = 7;
  static const List<int> _dailyHours = [12, 16, 21];

  static const NotificationDetails _dailyDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'zirv_daily_motivation',
      'ZİRV Günlük Motivasyon',
      channelDescription:
          'Günde 3 kez (12:00, 16:00, 21:00) görev durumuna göre hatırlatma ve tebrik',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  /// Önümüzdeki 7 gün için günde 3 bildirimi kurar. Bugünkü bildirimler
  /// görevlerin güncel durumuna göre yazılır; uygulama her açıldığında ve
  /// her görev işaretlendiğinde yeniden çağrılır.
  static Future<void> syncDailyMotivation({
    required AppLanguage language,
    required Map<String, dynamic>? plan,
    required int todayTotal,
    required int todayDone,
  }) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) await init();
      for (int i = 0; i < _dailyDays * _dailyHours.length; i++) {
        await _plugin.cancel(_dailyBaseId + i);
      }
      // Eski sabah/akşam bildirimlerini de kaldır (yerini bunlar aldı).
      for (int day = 1; day <= 7; day++) {
        await _plugin.cancel(_morningBaseId + day);
        await _plugin.cancel(_eveningBaseId + day);
      }
      if (plan == null || plan.isEmpty) return;

      final isTr = language == AppLanguage.tr;
      final goals = PlanEngine.goalsOf(plan);
      final overrides = LocalStore.loadCalendarOverrides();
      final now = tz.TZDateTime.now(tz.local);

      for (int d = 0; d < _dailyDays; d++) {
        final day = DateTime(now.year, now.month, now.day + d);
        int total;
        int done;
        if (d == 0) {
          total = todayTotal;
          done = todayDone;
        } else {
          final o = overrides[LocalStore.dayKey(day)];
          total = o?.length ??
              (goals.isNotEmpty
                  ? PlanEngine.tasksForDate(goals, day, isTr).length
                  : todayTotal);
          done = 0;
        }

        for (int h = 0; h < _dailyHours.length; h++) {
          final when = tz.TZDateTime(
              tz.local, day.year, day.month, day.day, _dailyHours[h]);
          if (!when.isAfter(now)) continue;
          final msg = _dailyMessage(isTr, h, total, done);
          if (msg == null) continue;
          await _plugin.zonedSchedule(
            _dailyBaseId + d * _dailyHours.length + h,
            msg.$1,
            msg.$2,
            when,
            _dailyDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    } catch (e) {
      debugPrint('[ZIRV notif] günlük bildirimler kurulamadı: $e');
    }
  }

  /// slot: 0 = 12:00, 1 = 16:00, 2 = 21:00
  static (String, String)? _dailyMessage(bool isTr, int slot, int total, int done) {
    final remaining = (total - done).clamp(0, total);
    if (total == 0) {
      // Dinlenme günü: tek bir nazik mesaj yeter.
      if (slot != 0) return null;
      return isTr
          ? ('ZİRV • Dinlenme günü', 'Bugün programında görev yok. Dinlen, enerjini topla; yarın devam!')
          : ('ZİRV • Rest day', 'No tasks scheduled today. Recharge and come back strong tomorrow!');
    }
    final allDone = remaining == 0;
    switch (slot) {
      case 0:
        if (allDone) {
          return isTr
              ? ('ZİRV • Erken bitirdin! 🎉', 'Bugünün tüm görevlerini öğlene kadar tamamladın. Muhteşem disiplin!')
              : ('ZİRV • Done early! 🎉', 'You finished all of today\'s tasks before noon. Amazing discipline!');
        }
        return isTr
            ? ('ZİRV • Hedeflerin seni bekliyor', done == 0
                ? 'Bugün $total görevin var. İlkini şimdi bitir, gerisi kolay gelir!'
                : 'Güzel başlangıç! $done/$total tamam. Kalan $remaining görevi de hallet.')
            : ('ZİRV • Your goals are waiting', done == 0
                ? 'You have $total task(s) today. Knock out the first one now!'
                : 'Nice start! $done/$total done. Finish the remaining $remaining.');
      case 1:
        if (allDone) {
          return isTr
              ? ('ZİRV • Tebrikler! 💪', 'Bugünün görevleri tamam, serin güvende. Böyle devam!')
              : ('ZİRV • Congrats! 💪', 'Today\'s tasks are done and your streak is safe. Keep it up!');
        }
        return isTr
            ? ('ZİRV • Gün bitmeden', 'Daha $remaining görevin var. Şimdi 30 dakika ayır, akşamı rahat geçir!')
            : ('ZİRV • Before the day ends', '$remaining task(s) left. Give it 30 minutes now and relax tonight!');
      default:
        if (allDone) {
          return isTr
              ? ('ZİRV • Harika bir gündü ⭐', 'Bugün tüm görevlerini tamamladın. Yarın seni yine bekliyoruz!')
              : ('ZİRV • Great day ⭐', 'You completed all of today\'s tasks. See you again tomorrow!');
        }
        return isTr
            ? ('ZİRV • Yarın yeni bir gün', done == 0
                ? 'Bugünlük böyle oldu, sorun değil. Yarın kaldığın yerden devam et!'
                : 'Bugün $done/$total görev yaptın, bu da bir adım. Yarın tamamına odaklan!')
            : ('ZİRV • Tomorrow is a new day', done == 0
                ? 'Today didn\'t go as planned, and that\'s okay. Pick it up tomorrow!'
                : 'You did $done/$total today, that counts. Aim for all of them tomorrow!');
    }
  }

  /// Bildirim izninin çalıştığını doğrulamak için hemen bir bildirim gösterir.
  static Future<bool> showTestNotification(AppLanguage language) async {
    if (kIsWeb) return false;
    try {
      if (!_initialized) await init();
      await requestPermissions();
      final isTr = language == AppLanguage.tr;
      await _plugin.show(
        _dailyBaseId + 99,
        isTr ? 'ZİRV • Bildirimler açık ✅' : 'ZİRV • Notifications on ✅',
        isTr
            ? 'Her gün 12:00, 16:00 ve 21:00\'de hedeflerinle ilgili bildirim alacaksın.'
            : 'You\'ll get goal updates every day at 12:00, 16:00 and 21:00.',
        _dailyDetails,
      );
      return true;
    } catch (e) {
      debugPrint('[ZIRV notif] test bildirimi gösterilemedi: $e');
      return false;
    }
  }

  // ─────────────── Hedef hatırlatmaları ───────────────
  static const int _goalBaseId = 3000; // 3000-3099: hedef tarihi bildirimleri
  static const int _goalSlots = 50;
  static const int _weeklyReviewId = 4000;
  static const int _comebackId = 5000;

  static const NotificationDetails _goalDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'zirv_goal_reminders',
      'ZİRV Hedef Hatırlatıcıları',
      channelDescription:
          'Hedef tarihleri, haftalık hedef kontrolü ve geri dönüş hatırlatmaları',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  /// Profildeki hedefler için bildirimleri yeniden kurar.
  /// [goals]: {titleTr, titleEn, targetDate(ISO), completed, isLongTerm}
  static Future<void> syncGoalReminders({
    required AppLanguage language,
    required List<Map<String, dynamic>> goals,
  }) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) await init();
      for (int i = 0; i < _goalSlots * 2; i++) {
        await _plugin.cancel(_goalBaseId + i);
      }
      await _plugin.cancel(_weeklyReviewId);

      final isTr = language == AppLanguage.tr;
      final open = goals.where((g) => g['completed'] != true).toList();
      if (open.isEmpty) return;

      final now = tz.TZDateTime.now(tz.local);
      int slot = 0;
      for (final g in open) {
        if (slot >= _goalSlots) break;
        final title = ((isTr ? g['titleTr'] : g['titleEn']) ??
                g['titleTr'] ??
                '')
            .toString();
        final raw = g['targetDate'];
        final target = raw is String ? DateTime.tryParse(raw) : null;
        if (target == null || title.isEmpty) {
          slot++;
          continue;
        }

        // Hedef tarihinden bir gün önce, 19:00
        final dayBefore = tz.TZDateTime(
            tz.local, target.year, target.month, target.day - 1, 19, 0);
        if (dayBefore.isAfter(now)) {
          await _plugin.zonedSchedule(
            _goalBaseId + slot * 2,
            isTr ? 'ZİRV • Hedefine 1 gün kaldı' : 'ZİRV • 1 day to your goal',
            isTr
                ? '"$title" hedefinin tarihi yarın. Son bir hamle!'
                : '"$title" is due tomorrow. One last push!',
            dayBefore,
            _goalDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }

        // Hedef günü, 09:30
        final onDay = tz.TZDateTime(
            tz.local, target.year, target.month, target.day, 9, 30);
        if (onDay.isAfter(now)) {
          await _plugin.zonedSchedule(
            _goalBaseId + slot * 2 + 1,
            isTr ? 'ZİRV • Bugün hedef günü' : 'ZİRV • Goal day is today',
            isTr
                ? '"$title" hedefin için bugün son gün. Tamamladıysan işaretlemeyi unutma!'
                : 'Today is the day for "$title". Mark it done when you finish!',
            onDay,
            _goalDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
        slot++;
      }

      // Her pazar 19:00: haftalık hedef kontrolü
      await _plugin.zonedSchedule(
        _weeklyReviewId,
        isTr ? 'ZİRV • Haftalık hedef kontrolü' : 'ZİRV • Weekly goal check',
        isTr
            ? '${open.length} açık hedefin var. Haftanı değerlendir ve yeni haftaya plan yap!'
            : 'You have ${open.length} open goal(s). Review your week and plan the next one!',
        _nextInstanceOfWeekdayAndTime(weekday: 7, hour: 19, minute: 0),
        _goalDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (_) {
      // Bildirim kurulamasa bile uygulama akışı bozulmamalı.
    }
  }

  /// Uygulama her açıldığında 2 gün sonrası için "geri dön" hatırlatması kurar.
  /// Kullanıcı uygulamayı açtıkça ileri kayar, yani yalnızca 2 gün
  /// uzak kalındığında görünür.
  static Future<void> scheduleComebackReminder(AppLanguage language) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) await init();
      await _plugin.cancel(_comebackId);
      final isTr = language == AppLanguage.tr;
      final now = tz.TZDateTime.now(tz.local);
      final when =
          tz.TZDateTime(tz.local, now.year, now.month, now.day + 2, 19, 0);
      await _plugin.zonedSchedule(
        _comebackId,
        isTr ? 'ZİRV • Seni özledik' : 'ZİRV • We miss you',
        isTr
            ? 'Hedeflerin seni bekliyor. Bugün küçük bir adımla serini yeniden başlat!'
            : 'Your goals are waiting. Restart your streak with one small step today!',
        when,
        _goalDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {}
  }

  /// Planlanmış tüm bildirimleri iptal eder (hesap silindiğinde).
  static Future<void> cancelAll() async {
    if (kIsWeb) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  /// Cihazın saat dilimine karşılık gelen konumu bulur. Bildirimler
  /// kullanıcının kendi yerel saatinde (09:00, 20:30 vb.) gelir.
  static tz.Location _deviceLocation() {
    try {
      final now = DateTime.now();
      final offsetMs = now.timeZoneOffset.inMilliseconds;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      const preferred = [
        'Europe/Istanbul', 'Europe/London', 'America/New_York',
        'America/Los_Angeles', 'America/Chicago', 'America/Denver',
        'Europe/Berlin', 'Europe/Paris', 'Asia/Tokyo', 'Australia/Sydney',
      ];
      for (final name in preferred) {
        final loc = tz.getLocation(name);
        if (loc.timeZone(nowMs).offset == offsetMs) return loc;
      }
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.timeZone(nowMs).offset == offsetMs) return loc;
      }
    } catch (_) {}
    return tz.UTC;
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

  /// Uygulama içi bildirim panelinde gösterilecek günlük bildirim özetleri
  static List<ZirvNotificationItem> buildInAppNotifications({
    required bool isTr,
    required List<dynamic> tasks,
  }) {
    if (tasks.isEmpty) {
      return [
        ZirvNotificationItem(
          title: isTr ? 'Ada • AI Mentör' : 'Ada • AI Mentor',
          body: isTr
              ? 'Bugün görevin yok. Görev olan günlerde 12:00, 16:00 ve 21:00\'de bildirim alırsın.'
              : 'No tasks today. On task days you get notifications at 12:00, 16:00 and 21:00.',
          timeLabel: isTr ? 'Bilgi' : 'Info',
          isMorning: true,
        ),
      ];
    }
    final total = tasks.length;
    final done = tasks.where((t) => t is Map && t['completed'] == true).length;
    final items = <ZirvNotificationItem>[];
    for (int h = 0; h < _dailyHours.length; h++) {
      final msg = _dailyMessage(isTr, h, total, done);
      if (msg == null) continue;
      final label = '${_dailyHours[h].toString().padLeft(2, '0')}:00';
      items.add(ZirvNotificationItem(
        title: '${msg.$1} • $label',
        body: msg.$2,
        timeLabel: label,
        isMorning: h < 2,
      ));
    }
    return items;
  }
}