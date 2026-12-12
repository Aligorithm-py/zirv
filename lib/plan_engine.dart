// ZİRV — plan motoru.
// Plan JSON'undaki hedefleri (goals) ve dönemlerini okuyup herhangi bir gün
// için görev listesini üretir. Hem "Bugün" ekranı hem takvim bunu kullanır,
// böylece iki ekran her zaman aynı programı gösterir.
//
// Yeni plan biçimi:
// "goals": [
//   {"title_tr": "...", "title_en": "...", "term": "short" | "long",
//    "periods": [{"start": "YYYY-MM-DD", "end": "YYYY-MM-DD", "days": [1..7]}],
//    "tasks_tr": ["..."], "tasks_en": ["..."], "per_day": 2}
// ]
// Eski biçimdeki (short_term_* / long_term_* / schedule_blocks) planlar
// otomatik olarak bu biçime çevrilir.

class PlanPeriod {
  DateTime start;
  DateTime end;
  final List<int> days;

  PlanPeriod({required this.start, required this.end, required List<int> days})
      : days = [...days]..sort();

  bool covers(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

  Map<String, dynamic> toJson() => {
        'start': PlanEngine.dateKey(start),
        'end': PlanEngine.dateKey(end),
        'days': days,
      };
}

/// Hedefin bir ayına ait odak ve görevler (görevler her ay değişir).
class PlanMonth {
  final String focusTr;
  final String focusEn;
  final List<String> tasksTr;
  final List<String> tasksEn;

  const PlanMonth({
    required this.focusTr,
    required this.focusEn,
    required this.tasksTr,
    required this.tasksEn,
  });

  Map<String, dynamic> toJson() => {
        'focus_tr': focusTr,
        'focus_en': focusEn,
        'tasks_tr': tasksTr,
        'tasks_en': tasksEn,
      };
}

class PlanGoal {
  String titleTr;
  String titleEn;
  String term; // 'short' | 'long'
  final List<PlanPeriod> periods;
  final List<String> tasksTr;
  final List<String> tasksEn;
  final List<PlanMonth> months;
  int perDay;

  PlanGoal({
    required this.titleTr,
    required this.titleEn,
    required this.term,
    required this.periods,
    required this.tasksTr,
    required this.tasksEn,
    List<PlanMonth>? months,
    this.perDay = 2,
  }) : months = months ?? [];

  bool get isLong => term == 'long';
  String title(bool isTr) =>
      isTr ? (titleTr.isNotEmpty ? titleTr : titleEn) : (titleEn.isNotEmpty ? titleEn : titleTr);

  PlanPeriod? periodFor(DateTime d) {
    for (final p in periods) {
      if (p.covers(d)) return p;
    }
    return null;
  }

  bool isActiveOn(DateTime d) => periodFor(d)?.days.contains(d.weekday) ?? false;

  PlanGoal copy() => PlanGoal(
        titleTr: titleTr,
        titleEn: titleEn,
        term: term,
        periods: periods
            .map((p) => PlanPeriod(start: p.start, end: p.end, days: p.days))
            .toList(),
        tasksTr: [...tasksTr],
        tasksEn: [...tasksEn],
        months: [...months],
        perDay: perDay,
      );

  Map<String, dynamic> toJson() => {
        'title_tr': titleTr,
        'title_en': titleEn,
        'term': term,
        'periods': periods.map((p) => p.toJson()).toList(),
        'tasks_tr': tasksTr,
        'tasks_en': tasksEn,
        if (months.isNotEmpty) 'months': months.map((m) => m.toJson()).toList(),
        'per_day': perDay,
      };
}

class PlanEngine {
  PlanEngine._();

  static String dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseDate(dynamic raw) {
    if (raw == null) return null;
    final d = DateTime.tryParse(raw.toString());
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  static List<int> parseDays(dynamic raw, List<int> fallback) {
    if (raw is List) {
      final parsed = raw
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .where((d) => d >= 1 && d <= 7)
          .toSet()
          .toList()
        ..sort();
      return parsed;
    }
    return [...fallback];
  }

  static List<String> _strings(dynamic raw) => raw is List
      ? raw.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
      : <String>[];

  static int _int(dynamic raw, int fallback) =>
      raw is int ? raw : int.tryParse(raw?.toString() ?? '') ?? fallback;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime _addMonths(DateTime d, int months) =>
      DateTime(d.year, d.month + months, d.day);

  /// Plandaki hedefleri döndürür (eski biçimi de çevirir).
  static List<PlanGoal> goalsOf(Map<String, dynamic>? plan) {
    if (plan == null || plan.isEmpty) return [];
    final raw = plan['goals'];
    if (raw is List && raw.isNotEmpty) {
      final out = <PlanGoal>[];
      for (final g in raw) {
        if (g is! Map) continue;
        final periods = <PlanPeriod>[];
        final rawPeriods = g['periods'];
        if (rawPeriods is List) {
          for (final p in rawPeriods) {
            if (p is! Map) continue;
            final s = parseDate(p['start']);
            final e = parseDate(p['end']);
            if (s == null || e == null || e.isBefore(s)) continue;
            periods.add(PlanPeriod(start: s, end: e, days: parseDays(p['days'], const [])));
          }
        }
        periods.sort((a, b) => a.start.compareTo(b.start));
        final tr = (g['title_tr'] ?? g['title'] ?? '').toString().trim();
        final en = (g['title_en'] ?? g['title'] ?? '').toString().trim();
        if (tr.isEmpty && en.isEmpty) continue;
        out.add(PlanGoal(
          titleTr: tr,
          titleEn: en,
          term: g['term'] == 'long' ? 'long' : 'short',
          periods: periods,
          tasksTr: _strings(g['tasks_tr'] ?? g['tasks']),
          tasksEn: _strings(g['tasks_en'] ?? g['tasks']),
          months: _parseMonths(g['months']),
          perDay: _int(g['per_day'], 2).clamp(1, 5),
        ));
      }
      if (out.isNotEmpty) return out;
    }
    return _legacyGoals(plan);
  }

  static List<PlanMonth> _parseMonths(dynamic raw) {
    if (raw is! List) return [];
    final out = <PlanMonth>[];
    for (final m in raw) {
      if (m is! Map) continue;
      out.add(PlanMonth(
        focusTr: (m['focus_tr'] ?? m['focus'] ?? '').toString(),
        focusEn: (m['focus_en'] ?? m['focus'] ?? '').toString(),
        tasksTr: _strings(m['tasks_tr'] ?? m['tasks']),
        tasksEn: _strings(m['tasks_en'] ?? m['tasks']),
      ));
    }
    return out;
  }

  /// Eski iki hedefli (kısa/uzun vade) planı hedef listesine çevirir.
  static List<PlanGoal> _legacyGoals(Map<String, dynamic> plan) {
    final start = parseDate(plan['start_date']) ?? _today();
    final shortMonths = _int(plan['short_term_months'], 3);
    final longMonths = _int(plan['long_term_months'], 8);
    final activeDays = parseDays(plan['active_days'], const [1, 2, 4, 5]);
    final longDays = parseDays(plan['long_term_days'], const [2, 5]);

    // Görev havuzları: tüm aşamaların rotasyonlarından derlenir.
    final sTr = <String>[], sEn = <String>[], lTr = <String>[], lEn = <String>[];
    // Aşama bazlı havuzlar (1-3): aylara yayılarak görevler zamanla değişir.
    final byStage = <int, List<List<String>>>{};
    final rot = plan['stage_rotations'];
    if (rot is Map) {
      for (final e in rot.entries) {
        final stageNo = int.tryParse(e.key.toString()) ?? 1;
        final stage = e.value;
        if (stage is! List) continue;
        final lists = byStage.putIfAbsent(stageNo, () => [[], [], [], []]);
        for (final b in stage) {
          if (b is! Map) continue;
          lists[0].addAll(_strings(b['short_tr']));
          lists[1].addAll(_strings(b['short_en']));
          lists[2].addAll(_strings(b['long_tr']));
          lists[3].addAll(_strings(b['long_en']));
          sTr.addAll(_strings(b['short_tr']));
          sEn.addAll(_strings(b['short_en']));
          lTr.addAll(_strings(b['long_tr']));
          lEn.addAll(_strings(b['long_en']));
        }
      }
    }
    final phases = plan['progression_phases'] is List
        ? plan['progression_phases'] as List
        : const [];
    List<PlanMonth> legacyMonths(bool long, int totalMonths) {
      if (byStage.isEmpty) return [];
      final out = <PlanMonth>[];
      final n = totalMonths.clamp(1, 24);
      for (int i = 0; i < n; i++) {
        final stageNo = (1 + (i * 3) ~/ n).clamp(1, 3);
        final lists = byStage[stageNo] ?? byStage.values.first;
        final ph = stageNo - 1 < phases.length && phases[stageNo - 1] is Map
            ? phases[stageNo - 1] as Map
            : const {};
        out.add(PlanMonth(
          focusTr: (ph['title_tr'] ?? '').toString(),
          focusEn: (ph['title_en'] ?? '').toString(),
          tasksTr: lists[long ? 2 : 0],
          tasksEn: lists[long ? 3 : 1],
        ));
      }
      return out;
    }
    final daily = plan['daily_tasks'];
    if (sTr.isEmpty && daily is List) {
      for (final t in daily) {
        if (t is Map) {
          sTr.add((t['title_tr'] ?? t['title'] ?? '').toString());
          sEn.add((t['title_en'] ?? t['title'] ?? '').toString());
        } else if (t is String) {
          sTr.add(t);
          sEn.add(t);
        }
      }
    }

    // Dönemler: schedule_blocks varsa onlardan, yoksa süre + günlerden.
    final blocks = <Map>[];
    if (plan['schedule_blocks'] is List) {
      for (final b in plan['schedule_blocks'] as List) {
        if (b is Map && parseDate(b['start']) != null && parseDate(b['end']) != null) {
          blocks.add(b);
        }
      }
      blocks.sort((a, b) => parseDate(a['start'])!.compareTo(parseDate(b['start'])!));
    }

    List<PlanPeriod> periodsFor(bool long) {
      final out = <PlanPeriod>[];
      final defEnd = _addMonths(start, long ? longMonths : shortMonths);
      final defDays = long ? longDays : activeDays;
      if (blocks.isEmpty) {
        out.add(PlanPeriod(start: start, end: defEnd, days: defDays));
        return out;
      }
      final firstStart = parseDate(blocks.first['start'])!;
      if (start.isBefore(firstStart)) {
        final e = firstStart.subtract(const Duration(days: 1));
        out.add(PlanPeriod(start: start, end: e.isBefore(defEnd) ? e : defEnd, days: defDays));
      }
      for (final b in blocks) {
        final days = parseDays(b[long ? 'long_days' : 'short_days'], const []);
        out.add(PlanPeriod(start: parseDate(b['start'])!, end: parseDate(b['end'])!, days: days));
      }
      return out;
    }

    final goals = <PlanGoal>[];
    final shortTr = (plan['short_term_title_tr'] ?? plan['short_term_title'] ?? '').toString().trim();
    final shortEn = (plan['short_term_title_en'] ?? plan['short_term_title'] ?? '').toString().trim();
    final longTr = (plan['long_term_title_tr'] ?? plan['long_term_title'] ?? '').toString().trim();
    final longEn = (plan['long_term_title_en'] ?? plan['long_term_title'] ?? '').toString().trim();
    if (shortTr.isNotEmpty || shortEn.isNotEmpty || sTr.isNotEmpty) {
      goals.add(PlanGoal(
        titleTr: shortTr.isNotEmpty ? shortTr : 'Kısa vade hedefi',
        titleEn: shortEn.isNotEmpty ? shortEn : 'Short-term goal',
        term: 'short',
        periods: periodsFor(false),
        tasksTr: sTr,
        tasksEn: sEn,
        months: legacyMonths(false, shortMonths),
      ));
    }
    if (longTr.isNotEmpty || longEn.isNotEmpty || lTr.isNotEmpty) {
      goals.add(PlanGoal(
        titleTr: longTr.isNotEmpty ? longTr : 'Uzun vade hedefi',
        titleEn: longEn.isNotEmpty ? longEn : 'Long-term goal',
        term: 'long',
        periods: periodsFor(true),
        tasksTr: lTr,
        tasksEn: lEn,
        months: legacyMonths(true, longMonths),
      ));
    }
    return goals;
  }

  /// Planın kapsadığı ilk ve son gün.
  static DateTimeRangeLite? rangeOf(List<PlanGoal> goals) {
    DateTime? first, last;
    for (final g in goals) {
      for (final p in g.periods) {
        if (first == null || p.start.isBefore(first)) first = p.start;
        if (last == null || p.end.isAfter(last)) last = p.end;
      }
    }
    if (first == null || last == null) return null;
    return DateTimeRangeLite(first, last);
  }

  /// Belirli bir gün için plandan üretilen görevler (kullanıcı değişiklikleri hariç).
  static List<Map<String, dynamic>> tasksForDate(
    List<PlanGoal> goals,
    DateTime date,
    bool isTr, {
    String Function(DateTime day)? subtitle,
  }) {
    final day = DateTime(date.year, date.month, date.day);
    final out = <Map<String, dynamic>>[];
    for (int gi = 0; gi < goals.length; gi++) {
      final g = goals[gi];
      if (!g.isActiveOn(day)) continue;
      final title = g.title(isTr);
      // Ay ay değişen görevler: hedefin başladığı aydan itibaren kaçıncı ay.
      String focus = '';
      List<String> pool = const [];
      if (g.months.isNotEmpty) {
        final first = g.periods.first.start;
        var mi = (day.year - first.year) * 12 + day.month - first.month;
        if (day.day < first.day) mi--;
        final m = g.months[mi.clamp(0, g.months.length - 1)];
        pool = isTr ? m.tasksTr : m.tasksEn;
        if (pool.isEmpty) pool = isTr ? m.tasksEn : m.tasksTr;
        focus = isTr
            ? (m.focusTr.isNotEmpty ? m.focusTr : m.focusEn)
            : (m.focusEn.isNotEmpty ? m.focusEn : m.focusTr);
        if (focus.isNotEmpty) {
          focus = '${isTr ? 'Ay' : 'Month'} ${mi.clamp(0, g.months.length - 1) + 1}: $focus';
        }
      }
      if (pool.isEmpty) pool = isTr ? g.tasksTr : g.tasksEn;
      if (pool.isEmpty) pool = isTr ? g.tasksEn : g.tasksTr;
      if (pool.isEmpty) {
        pool = [isTr ? '$title çalışması (30 dk)' : '$title session (30 min)'];
      }
      // Hedefin aktif olduğu gün sayısına göre görevleri sırayla döndür.
      final p = g.periodFor(day)!;
      final span = DateTime.utc(day.year, day.month, day.day)
          .difference(DateTime.utc(p.start.year, p.start.month, p.start.day))
          .inDays;
      int nth = (span ~/ 7) * p.days.length;
      for (int r = 0; r < span % 7; r++) {
        final wd = (p.start.weekday - 1 + (span ~/ 7) * 7 + r) % 7 + 1;
        if (p.days.contains(wd)) nth++;
      }
      final count = g.perDay.clamp(1, pool.length);
      for (int k = 0; k < count; k++) {
        final t = pool[(nth * count + k) % pool.length];
        out.add({
          'title': t,
          'subtitle': focus.isNotEmpty
              ? '$title • $focus'
              : (subtitle != null ? '$title • ${subtitle(day)}' : title),
          'goal': gi,
          'type': g.isLong ? 'long_term' : 'short_term',
          'xp': (g.isLong ? 70 : 50) + k * 10,
          'completed': false,
        });
      }
    }
    return out;
  }

  static List<Map<String, dynamic>> goalsToJson(List<PlanGoal> goals) =>
      goals.map((g) => g.toJson()).toList();
}

class DateTimeRangeLite {
  final DateTime start;
  final DateTime end;
  const DateTimeRangeLite(this.start, this.end);
}
