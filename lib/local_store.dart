import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;
import 'package:shared_preferences/shared_preferences.dart';

/// ZİRV'in cihaz üzerindeki kalıcı verisi.
/// Uygulama kapanıp açıldığında plan, profil, hedefler, paylaşımlar,
/// takvim düzenlemeleri, günlük görev durumu ve seri burada saklanır.
class LocalStore {
  LocalStore._();

  static SharedPreferences? _prefs;

  static const String _kStarted = 'zirv_started_v1';
  static const String _kLang = 'zirv_lang_v1';
  static const String _kThemeDark = 'zirv_theme_dark_v1';
  static const String _kPlan = 'zirv_plan_v1';
  static const String _kProfile = 'zirv_profile_v1';
  static const String _kGoals = 'zirv_goals_v1';
  static const String _kPosts = 'zirv_posts_v1';
  static const String _kCalendar = 'zirv_calendar_v1';
  static const String _kHomeDone = 'zirv_home_done_v1';
  static const String _kStreakDays = 'zirv_streak_days_v1';
  static const String _kAvatarPublic = 'zirv_avatar_public_v1';

  /// Profil fotoğrafı herkese açık mı (varsayılan: açık).
  static bool get avatarPublic => _prefs?.getBool(_kAvatarPublic) ?? true;
  static void setAvatarPublic(bool v) => _prefs?.setBool(_kAvatarPublic, v);

  static Future<void> init() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null;
    }
  }

  // ---------- yardımcılar ----------
  static dynamic _readJson(String key) {
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static void _writeJson(String key, Object? value) {
    final p = _prefs;
    if (p == null) return;
    if (value == null) {
      p.remove(key);
    } else {
      p.setString(key, jsonEncode(value));
    }
  }

  static String dayKey(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  // ---------- açılış / dil / tema ----------
  static bool get hasStarted => _prefs?.getBool(_kStarted) ?? false;
  static void setStarted(bool v) => _prefs?.setBool(_kStarted, v);

  /// Cihazın dili: Türkçe ise 'tr', diğer tüm dillerde 'en'.
  static String get deviceLanguageCode {
    try {
      final code =
          PlatformDispatcher.instance.locale.languageCode.toLowerCase();
      return code == 'tr' ? 'tr' : 'en';
    } catch (_) {
      return 'tr';
    }
  }

  /// Kullanıcı uygulama içinden dil seçmediyse cihaz dili kullanılır.
  static String get languageCode =>
      _prefs?.getString(_kLang) ?? deviceLanguageCode;

  /// Hesap silindiğinde cihazdaki tüm ZİRV verisini temizler.
  static Future<void> clearAll() async {
    await _prefs?.clear();
  }

  // ---------- topluluk: kurallar, engellenenler, şikayet edilenler ----------
  static const String _kRulesOk = 'zirv_community_rules_ok_v1';
  static const String _kBlocked = 'zirv_blocked_users_v1';
  static const String _kReported = 'zirv_reported_posts_v1';

  static bool get communityRulesAccepted =>
      _prefs?.getBool(_kRulesOk) ?? false;
  static void setCommunityRulesAccepted(bool v) =>
      _prefs?.setBool(_kRulesOk, v);

  /// Engellenen kullanıcıların @kullanıcı adları (küçük harf, @ olmadan).
  static Set<String> get blockedUsers =>
      (_prefs?.getStringList(_kBlocked) ?? const <String>[]).toSet();
  static void setBlockedUsers(Set<String> v) =>
      _prefs?.setStringList(_kBlocked, v.toList());

  static Set<String> get reportedPosts =>
      (_prefs?.getStringList(_kReported) ?? const <String>[]).toSet();
  static void setReportedPosts(Set<String> v) =>
      _prefs?.setStringList(_kReported, v.toList());
  static void setLanguageCode(String code) => _prefs?.setString(_kLang, code);

  static bool? get themeDark => _prefs?.getBool(_kThemeDark);
  static void setThemeDark(bool v) => _prefs?.setBool(_kThemeDark, v);

  // ---------- plan ----------
  static Map<String, dynamic>? loadPlan() {
    final v = _readJson(_kPlan);
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }

  /// Yeni bir plan kaydedilirse, eski plana ait takvim düzenlemeleri ve
  /// günlük tamamlama kayıtları sıfırlanır.
  static void savePlan(Map<String, dynamic> plan) {
    // Planın başlangıç tarihi sabitlenir; böylece takvim her açılışta kaymaz.
    if (plan['start_date'] == null) {
      plan['start_date'] = dayKey(DateTime.now());
    }
    String? oldRaw = _prefs?.getString(_kPlan);
    String newRaw;
    try {
      newRaw = jsonEncode(plan);
    } catch (_) {
      return;
    }
    if (oldRaw == newRaw) return;
    _prefs?.setString(_kPlan, newRaw);
    _prefs?.remove(_kCalendar);
    _prefs?.remove(_kHomeDone);
  }

  // ---------- profil ----------
  static Map<String, dynamic>? loadProfile() {
    final v = _readJson(_kProfile);
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }

  static void saveProfile({
    required String username,
    required String displayName,
    required String bio,
    String? avatarBase64,
  }) {
    _writeJson(_kProfile, {
      'username': username,
      'displayName': displayName,
      'bio': bio,
      'avatar': avatarBase64,
    });
  }

  // ---------- profil hedefleri ----------
  static List<Map<String, dynamic>>? loadGoals() => _loadList(_kGoals);
  static void saveGoals(List<Map<String, dynamic>> goals) =>
      _writeJson(_kGoals, goals);

  // ---------- topluluk paylaşımları ----------
  static List<Map<String, dynamic>>? loadPosts() => _loadList(_kPosts);
  static void savePosts(List<Map<String, dynamic>> posts) =>
      _writeJson(_kPosts, posts);

  static List<Map<String, dynamic>>? _loadList(String key) {
    final v = _readJson(key);
    if (v is! List) return null;
    return v
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  // ---------- plan takvimi (yalnızca kullanıcının değiştirdiği günler) ----------
  static Map<String, List<dynamic>> loadCalendarOverrides() {
    final v = _readJson(_kCalendar);
    if (v is! Map) return {};
    final out = <String, List<dynamic>>{};
    v.forEach((k, val) {
      if (val is List) {
        out[k.toString()] = val
            .map((e) => e is Map ? Map<String, dynamic>.from(e) : e)
            .toList();
      }
    });
    return out;
  }

  static void saveCalendarDay(String key, List<dynamic> tasks) {
    final all = loadCalendarOverrides();
    all[key] = tasks;
    _writeJson(_kCalendar, all);
  }

  // ---------- Bugün ekranı: gün bazında tamamlanan görevler ----------
  static Set<int> loadHomeDone(String day) {
    final v = _readJson(_kHomeDone);
    if (v is Map && v[day] is List) {
      return (v[day] as List)
          .map((e) => int.tryParse(e.toString()) ?? -1)
          .where((e) => e >= 0)
          .toSet();
    }
    return <int>{};
  }

  static void saveHomeDone(String day, Set<int> doneIndexes) {
    // Yalnızca bugünün kaydını tut, eski günler gereksiz yer kaplamasın.
    _writeJson(_kHomeDone, {day: doneIndexes.toList()..sort()});
  }

  // ---------- seri ----------
  static Set<String> _streakDays() {
    final v = _readJson(_kStreakDays);
    if (v is List) return v.map((e) => e.toString()).toSet();
    return <String>{};
  }

  static void setDayCompleted(String day, bool completed) {
    final days = _streakDays();
    final changed = completed ? days.add(day) : days.remove(day);
    if (!changed) return;
    final sorted = days.toList()..sort();
    // Son 400 günü tutmak fazlasıyla yeterli.
    final trimmed =
        sorted.length > 400 ? sorted.sublist(sorted.length - 400) : sorted;
    _writeJson(_kStreakDays, trimmed);
  }

  /// Bugünden önceki kesintisiz tamamlanmış gün sayısı.
  static int streakBefore(DateTime today) {
    final days = _streakDays();
    int count = 0;
    var d = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 1));
    while (days.contains(dayKey(d))) {
      count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }
}
