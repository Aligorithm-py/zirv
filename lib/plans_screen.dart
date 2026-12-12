import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'local_store.dart';
import 'onboarding_chat_screen.dart';
import 'welcome_screen.dart';

class PlansScreen extends StatefulWidget {
  final AppLanguage language;
  final VoidCallback onToggleLanguage;
  final Map<String, dynamic>? generatedPlan;
  final VoidCallback? onBack;

  /// Plan elle düzenlendiğinde çağrılır (kaydetme üst ekranda yapılır).
  final ValueChanged<Map<String, dynamic>>? onPlanChanged;

  const PlansScreen({
    super.key,
    required this.language,
    required this.onToggleLanguage,
    this.generatedPlan,
    this.onBack,
    this.onPlanChanged,
  });

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  static const Color _shortBg = Color(0xFFDDF3E4);
  static const Color _shortBgDark = Color(0xFF153424);
  static const Color _shortAccent = Color(0xFF1E6B3B);
  static const Color _shortAccentDark = Color(0xFF6EE7B7);

  static const Color _longBg = Color(0xFFDBEAFE);
  static const Color _longBgDark = Color(0xFF172B4D);
  static const Color _longAccent = Color(0xFF1D4ED8);
  static const Color _longAccentDark = Color(0xFF93C5FD);

  late DateTime _focusedMonth;
  late DateTime _selectedDate;

  final Map<String, List<dynamic>> _calendarTasks = {};

  bool get _hasActivePlan {
    final plan = widget.generatedPlan;
    if (plan == null || plan.isEmpty) return false;

    final hasTitles = (plan['short_term_title_tr'] ??
                plan['short_term_title_en'] ??
                plan['short_term_title'] ??
                plan['long_term_title_tr'] ??
                plan['long_term_title_en'] ??
                plan['long_term_title'])
            ?.toString()
            .trim()
            .isNotEmpty ??
        false;
    final hasRotations = plan['stage_rotations'] is Map &&
        (plan['stage_rotations'] as Map).isNotEmpty;
    final hasPhases = plan['progression_phases'] is List &&
        (plan['progression_phases'] as List).isNotEmpty;

    return hasTitles || hasRotations || hasPhases;
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDate = DateTime(now.year, now.month, now.day);
    _populateSchedule();
    _applyCalendarOverrides();
  }

  @override
  void didUpdateWidget(covariant PlansScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language ||
        oldWidget.generatedPlan != widget.generatedPlan) {
      _populateSchedule();
      _applyCalendarOverrides();
    }
  }

  /// Kullanıcının takvimde yaptığı ekleme/düzenleme/silme/tamamlama
  /// değişikliklerini kayıtlı halinden geri yükler.
  void _applyCalendarOverrides() {
    _calendarTasks.addAll(LocalStore.loadCalendarOverrides());
  }

  void _persistDay(String key) {
    LocalStore.saveCalendarDay(key, _calendarTasks[key] ?? []);
  }

  String _dateKey(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  int _stageForDay(int dayOffset, int totalMonths) {
    final third = ((totalMonths * 30) / 3).ceil().clamp(25, 120);
    if (dayOffset < third) return 1;
    if (dayOffset < third * 2) return 2;
    return 3;
  }

  Map<String, String> _getPhaseInfo(int dayOffset, int totalMonths, bool isTr) {
    final stage = _stageForDay(dayOffset, totalMonths);
    final phases =
        widget.generatedPlan?['progression_phases'] as List<dynamic>?;

    if (phases != null && phases.length >= stage) {
      final p = phases[stage - 1] as Map<String, dynamic>;
      final title = isTr
          ? (p['title_tr'] ?? p['month_range'] ?? 'Aşama $stage')
          : (p['title_en'] ?? p['month_range'] ?? 'Stage $stage');
      final theme = isTr
          ? (p['theme_tr'] ?? p['focus_theme'] ?? '')
          : (p['theme_en'] ?? p['focus_theme'] ?? '');
      return {
        'title': title.toString(),
        'theme': theme.toString(),
      };
    }

    if (stage == 1) {
      return {
        'title': isTr
            ? '1. Aşama • Temel & Altyapı'
            : 'Stage 1 • Foundations & Core',
        'theme': isTr
            ? 'Temel kavramlar, kelime dağarcığı ve düzenli çalışma ritmi'
            : 'Core vocabulary, fundamentals, and consistent daily rhythm',
      };
    } else if (stage == 2) {
      return {
        'title': isTr
            ? '2. Aşama • Aktif Uygulama & Gelişim'
            : 'Stage 2 • Active Practice & Fluency',
        'theme': isTr
            ? 'Dinleme, konuşma pratiği ve orta-ileri seviye uygulama'
            : 'Listening comprehension, speaking drills, and intermediate-plus practice',
      };
    } else {
      return {
        'title': isTr
            ? '3. Aşama • İleri Seviye (C1+) & Ustalık'
            : 'Stage 3 • Advanced (C1+) & Mastery',
        'theme': isTr
            ? 'İleri düzey kaynak analizi, derin üretim ve ustalık projeleri'
            : 'Advanced source analysis, deep output, and capstone projects',
      };
    }
  }

  List<int> _parseDaysList(dynamic raw, List<int> fallback) {
    if (raw is List && raw.isNotEmpty) {
      final parsed = raw
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .where((d) => d >= 1 && d <= 7)
          .toList();
      if (parsed.isNotEmpty) return parsed;
    }
    return fallback;
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    final d = DateTime.tryParse(raw.toString());
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  /// Plandaki tarih aralıklı dönemler (schedule_blocks), tarihe göre sıralı.
  List<_ScheduleBlock> _scheduleBlocks([Map<String, dynamic>? plan]) {
    final raw = (plan ?? widget.generatedPlan)?['schedule_blocks'];
    if (raw is! List) return [];
    final out = <_ScheduleBlock>[];
    for (final b in raw) {
      if (b is! Map) continue;
      final start = _parseDate(b['start']);
      final end = _parseDate(b['end']);
      if (start == null || end == null || end.isBefore(start)) continue;
      out.add(_ScheduleBlock(
        start: start,
        end: end,
        shortDays: _parseDaysList(b['short_days'], const []),
        longDays: _parseDaysList(b['long_days'], const []),
      ));
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  _ScheduleBlock? _blockFor(List<_ScheduleBlock> blocks, DateTime day) {
    for (final b in blocks) {
      if (!day.isBefore(b.start) && !day.isAfter(b.end)) return b;
    }
    return null;
  }

  void _populateSchedule() {
    _calendarTasks.clear();
    if (!_hasActivePlan) return;

    final now = DateTime.now();
    final startDate = _parseDate(widget.generatedPlan?['start_date']) ??
        DateTime(now.year, now.month, now.day);
    final isTr = widget.language == AppLanguage.tr;
    final blocks = _scheduleBlocks();

    final int shortMonths =
        (widget.generatedPlan?['short_term_months'] is int)
            ? widget.generatedPlan!['short_term_months'] as int
            : 3;
    final int longMonths =
        (widget.generatedPlan?['long_term_months'] is int)
            ? widget.generatedPlan!['long_term_months'] as int
            : 8;

    final int maxMonths = shortMonths > longMonths ? shortMonths : longMonths;
    int totalDays = (maxMonths * 30).clamp(30, 365);
    if (blocks.isNotEmpty) {
      final lastEnd = blocks.last.end;
      final blockDays = lastEnd.difference(startDate).inDays + 1;
      if (blockDays > totalDays) totalDays = blockDays.clamp(30, 730);
    }

    final shortEndDate =
        DateTime(startDate.year, startDate.month + shortMonths, startDate.day);
    final longEndDate =
        DateTime(startDate.year, startDate.month + longMonths, startDate.day);

    final activeDays = _parseDaysList(
      widget.generatedPlan?['active_days'],
      [1, 2, 4, 5],
    );

    final defaultLongDays = activeDays.length >= 2
        ? [activeDays[activeDays.length ~/ 2], activeDays.last]
        : activeDays;
    final longDays = _parseDaysList(
      widget.generatedPlan?['long_term_days'],
      defaultLongDays,
    );

    final stageRotations =
        widget.generatedPlan?['stage_rotations'] as Map<String, dynamic>?;

    for (int i = 0; i < totalDays; i++) {
      final current = startDate.add(Duration(days: i));
      final key = _dateKey(current);
      final weekday = current.weekday;
      final weekNum = (i ~/ 7) + 1;
      final stage = _stageForDay(i, maxMonths);
      final phase = _getPhaseInfo(i, maxMonths, isTr);

      final block = _blockFor(blocks, current);
      final bool isShortActive = block != null
          ? block.shortDays.contains(weekday)
          : (blocks.isEmpty || current.isBefore(blocks.first.start)
                  ? !current.isAfter(shortEndDate)
                  : true) &&
              activeDays.contains(weekday);
      final bool isLongActive = block != null
          ? block.longDays.contains(weekday)
          : (blocks.isEmpty || current.isBefore(blocks.first.start)
                  ? !current.isAfter(longEndDate)
                  : true) &&
              longDays.contains(weekday);
      // Bloklar tanımlıysa son bloktan sonrası boş kalır.
      if (blocks.isNotEmpty && current.isAfter(blocks.last.end)) continue;

      if (!isShortActive && !isLongActive) continue;

      final List<dynamic> dayList = [];
      final stageKey = stage.toString();
      final List<dynamic>? pool = (stageRotations != null &&
              stageRotations[stageKey] is List &&
              (stageRotations[stageKey] as List).isNotEmpty)
          ? stageRotations[stageKey] as List<dynamic>
          : null;

      final int rotationIdx = (weekNum + weekday) % (pool?.length ?? 4);

      if (isShortActive) {
        List<String> shortTitles = [];
        if (pool != null) {
          final block = pool[rotationIdx] as Map<String, dynamic>;
          final listRaw = isTr ? block['short_tr'] : block['short_en'];
          if (listRaw is List) {
            shortTitles = listRaw.map((e) => e.toString()).toList();
          }
        }
        if (shortTitles.isEmpty) {
          shortTitles = _fallbackShortTasks(stage, weekNum, weekday, isTr);
        }

        for (int idx = 0; idx < shortTitles.length; idx++) {
          dayList.add({
            'title': shortTitles[idx],
            'subtitle':
                '${phase['title']} • ${isTr ? 'Hafta' : 'Week'} $weekNum',
            'type': 'short_term',
            'xp': 45 + (idx * 10) + ((stage - 1) * 10),
            'completed': false,
          });
        }
      }

      if (isLongActive) {
        List<String> longTitles = [];
        if (pool != null) {
          final block = pool[rotationIdx] as Map<String, dynamic>;
          final listRaw = isTr ? block['long_tr'] : block['long_en'];
          if (listRaw is List) {
            longTitles = listRaw.map((e) => e.toString()).toList();
          }
        }
        if (longTitles.isEmpty) {
          longTitles = _fallbackLongTasks(stage, weekNum, weekday, isTr);
        }

        for (int idx = 0; idx < longTitles.length; idx++) {
          dayList.add({
            'title': longTitles[idx],
            'subtitle':
                '${phase['title']} • ${isTr ? 'Hafta' : 'Week'} $weekNum',
            'type': 'long_term',
            'xp': 70 + (idx * 15) + ((stage - 1) * 10),
            'completed': false,
          });
        }
      }

      if (dayList.isNotEmpty) {
        _calendarTasks[key] = dayList;
      }
    }
  }

  List<String> _fallbackShortTasks(
      int stage, int weekNum, int weekday, bool isTr) {
    final variant = (weekNum + weekday) % 4;
    if (isTr) {
      if (stage == 1) {
        final list = [
          [
            'Temel Kelime Kartları & Örnek Cümleler (20 dk)',
            'Yapı & Kavram Alıştırması (20 dk)'
          ],
          [
            'B2 Seviye Kısa Makale Okuma (25 dk)',
            'Yeni Kalıplarla Mini Yazma Pratiği (15 dk)'
          ],
          [
            'Sesli Dinleme & Telaffuz Tekrarı (20 dk)',
            'Gün Sonu 10 Soruluk Hızlı Test (10 dk)'
          ],
          [
            'Günlük Konuşma Kalıpları & Sesli Özet (20 dk)',
            'Hafta İçi Hata Defteri Kontrolü (15 dk)'
          ],
        ];
        return list[variant];
      } else if (stage == 2) {
        final list = [
          [
            'B2+ Köşe Yazısı & Deyim Analizi (25 dk)',
            '5 Dakikalık Hazırlıksız Konuşma (15 dk)'
          ],
          [
            'Doğal Hızda Podcast Bölümü Dinleme (25 dk)',
            'Ana Fikir & Argüman Çıkarma (15 dk)'
          ],
          [
            'Bağlaçlar ve İleri Gramer Pratiği (20 dk)',
            'Kısa Fikir Yazısı Üretimi (20 dk)'
          ],
          [
            'Karşılıklı Diyalog & Tonlama Çalışması (20 dk)',
            'Haftalık Kelime Pekiştirme Quizi (15 dk)'
          ],
        ];
        return list[variant];
      } else {
        final list = [
          [
            'C1 Akademik Makale Okuma & Nüans Analizi (30 dk)',
            'Eleştirel Özet Yazımı (20 dk)'
          ],
          [
            'C1 Tartışma Videosu & Karşıt Görüş Üretme (25 dk)',
            'İleri Eşdizimlilik (Collocation) Pratiği (20 dk)'
          ],
          [
            'Soyut Konularda Akıcı Konuşma Provası (25 dk)',
            'Üslup ve İfade Zenginleştirme (20 dk)'
          ],
          [
            'C1 Okuma-Anlama Zamanlı Denemesi (30 dk)',
            'Zorlu Kelimeler Tekrarı (15 dk)'
          ],
        ];
        return list[variant];
      }
    } else {
      if (stage == 1) {
        final list = [
          [
            'Core Vocabulary Flashcards & Context (20 min)',
            'Structure & Concept Drills (20 min)'
          ],
          [
            'B2 Short Article Reading (25 min)',
            'Mini Writing with Target Patterns (15 min)'
          ],
          [
            'Audio Listening & Pronunciation Shadowing (20 min)',
            '10-Question Quick Recall Quiz (10 min)'
          ],
          [
            'Everyday Speaking Patterns & Voice Summary (20 min)',
            'Mistake Log Review (15 min)'
          ],
        ];
        return list[variant];
      } else if (stage == 2) {
        final list = [
          [
            'B2+ Op-Ed & Idioms Breakdown (25 min)',
            '5-Minute Impromptu Speaking (15 min)'
          ],
          [
            'Native-Speed Podcast Listening (25 min)',
            'Main Argument & Thesis Extraction (15 min)'
          ],
          [
            'Advanced Connectors & Grammar Drills (20 min)',
            'Opinion Paragraph Writing (20 min)'
          ],
          [
            'Dialogue Flow & Intonation Practice (20 min)',
            'Weekly Vocabulary Quiz (15 min)'
          ],
        ];
        return list[variant];
      } else {
        final list = [
          [
            'C1 Academic Article Reading & Nuance Analysis (30 min)',
            'Critical Summary Writing (20 min)'
          ],
          [
            'C1 Debate Video & Counter-Argument Drill (25 min)',
            'Advanced Collocations Practice (20 min)'
          ],
          [
            'Fluent Speaking on Abstract Topics (25 min)',
            'Style & Tone Refinement (20 min)'
          ],
          [
            'Timed C1 Reading Comprehension Set (30 min)',
            'High-Level Vocabulary Review (15 min)'
          ],
        ];
        return list[variant];
      }
    }
  }

  List<String> _fallbackLongTasks(
      int stage, int weekNum, int weekday, bool isTr) {
    final variant = (weekNum + weekday) % 4;
    if (isTr) {
      if (stage == 1) {
        final list = [
          [
            'Uzun Vadeli Altyapı: Konu Haritası Çıkarma (35 dk)',
            'Hafta $weekNum Öğrenme Notları (15 dk)'
          ],
          [
            'B2 Uzun Metin Okuma & Kelime Havuzu (35 dk)',
            'Sesli Özet Kaydı ve Dinleme (15 dk)'
          ],
          [
            'Kapsamlı Dil Bilgisi Uygulama Seti (35 dk)',
            'Eksik Konu Belirleme Analizi (15 dk)'
          ],
          [
            'Hafta $weekNum Mini Proje: Kendi Hikayeni Yaz (40 dk)',
            'Gelişim Puanı Değerlendirmesi (15 dk)'
          ],
        ];
        return list[variant];
      } else if (stage == 2) {
        final list = [
          [
            'Belgesel / Konferans Konuşması Analizi (40 dk)',
            'Kritik Kavramlarla Kompozisyon (20 dk)'
          ],
          [
            'Gerçek Hayat Senaryosu: Sunum Provası (40 dk)',
            'Akıcılık ve Hız Öz Değerlendirmesi (15 dk)'
          ],
          [
            'B2+ Çok Kaynaklı Okuma Karşılaştırması (40 dk)',
            'Hafta $weekNum Strateji Güncellemesi (15 dk)'
          ],
          [
            'Uzun Soluklu Dinleme & Not Tutma Pratiği (40 dk)',
            'Öğrenilen İfadelerle Diyalog Yazımı (20 dk)'
          ],
        ];
        return list[variant];
      } else {
        final list = [
          [
            'C1+ Ustalık: Akademik Makale Sentezi (45 dk)',
            'İleri Düzey Argüman Sunumu (20 dk)'
          ],
          [
            'Kapsamlı Vaka Analizi & Rapor Yazımı (45 dk)',
            'Dil Doğallığı ve Nüans Kontrolü (15 dk)'
          ],
          [
            'C1 Tam Kapsamlı Simülasyon & Zaman Yönetimi (50 dk)',
            'Hata Analizi ve İnce Ayar (15 dk)'
          ],
          [
            'Uzun Vadeli Bitirme Çıktısı: Özgün Proje (45 dk)',
            'Hafta $weekNum Ustalık Değerlendirmesi (15 dk)'
          ],
        ];
        return list[variant];
      }
    } else {
      if (stage == 1) {
        final list = [
          [
            'Long-Term Foundation: Topic Mind-Mapping (35 min)',
            'Week $weekNum Study Notes (15 min)'
          ],
          [
            'B2 Long Passage Reading & Word Bank (35 min)',
            'Voice Summary Recording & Playback (15 min)'
          ],
          [
            'Comprehensive Grammar Application Set (35 min)',
            'Weak-Spot Identification Check (15 min)'
          ],
          [
            'Week $weekNum Mini Project: Write Your Story (40 min)',
            'Progress Score Evaluation (15 min)'
          ],
        ];
        return list[variant];
      } else if (stage == 2) {
        final list = [
          [
            'Documentary / Keynote Talk Breakdown (40 min)',
            'Essay Writing with Key Concepts (20 min)'
          ],
          [
            'Real-World Scenario: Presentation Rehearsal (40 min)',
            'Fluency & Pacing Self-Review (15 min)'
          ],
          [
            'B2+ Multi-Source Reading Comparison (40 min)',
            'Week $weekNum Strategy Update (15 min)'
          ],
          [
            'Extended Listening & Note-Taking Drill (40 min)',
            'Dialogue Writing with New Idioms (20 min)'
          ],
        ];
        return list[variant];
      } else {
        final list = [
          [
            'C1+ Mastery: Academic Paper Synthesis (45 min)',
            'Advanced Argument Pitch (20 min)'
          ],
          [
            'In-Depth Case Analysis & Report Writing (45 min)',
            'Naturalness & Nuance Audit (15 min)'
          ],
          [
            'C1 Full Simulation & Time Management (50 min)',
            'Error Analysis & Fine-Tuning (15 min)'
          ],
          [
            'Long-Term Capstone Output: Original Project (45 min)',
            'Week $weekNum Mastery Review (15 min)'
          ],
        ];
        return list[variant];
      }
    }
  }

  List<dynamic> _tasksForDate(DateTime date) {
    return _calendarTasks[_dateKey(date)] ?? [];
  }


  // ─────────── Plan düzenleme ───────────

  void _openEditMenu() {
    final isTr = widget.language == AppLanguage.tr;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.auto_awesome_rounded),
              title: Text(isTr ? 'Ada ile düzenle' : 'Edit with Ada'),
              subtitle: Text(isTr
                  ? 'Değişikliği yazarak anlat, Ada planı günceller'
                  : 'Describe the change, Ada updates your plan'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => OnboardingChatScreen(
                    language: widget.language,
                    existingPlan: widget.generatedPlan,
                  ),
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(isTr ? 'Elle düzenle' : 'Edit manually'),
              subtitle: Text(isTr
                  ? 'Tarih aralıklarını ve günleri kendin ayarla'
                  : 'Set date ranges and days yourself'),
              onTap: () {
                Navigator.pop(ctx);
                _openScheduleEditor();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  void _openScheduleEditor() {
    final isTr = widget.language == AppLanguage.tr;
    final dayNames = isTr
        ? const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz']
        : const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Mevcut blokları düzenlenebilir kopyaya al; yoksa mevcut düzenden tek blok oluştur.
    final blocks = _scheduleBlocks()
        .map((b) => _ScheduleBlock(
              start: b.start,
              end: b.end,
              shortDays: [...b.shortDays],
              longDays: [...b.longDays],
            ))
        .toList();
    if (blocks.isEmpty) {
      blocks.add(_ScheduleBlock(
        start: today,
        end: DateTime(today.year, today.month + 3, today.day),
        shortDays: _parseDaysList(widget.generatedPlan?['active_days'], [1, 2, 4, 5]),
        longDays: _parseDaysList(widget.generatedPlan?['long_term_days'], [2, 5]),
      ));
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final palette = BecomePalette.of(ctx);
        return StatefulBuilder(builder: (ctx, setSheet) {
          Widget dayChips(List<int> days, Color accent) => Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(7, (i) {
                  final d = i + 1;
                  final on = days.contains(d);
                  return FilterChip(
                    label: Text(dayNames[i]),
                    selected: on,
                    showCheckmark: false,
                    selectedColor: accent.withValues(alpha: 0.25),
                    onSelected: (v) => setSheet(() {
                      v ? days.add(d) : days.remove(d);
                      days.sort();
                    }),
                  );
                }),
              );

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isTr ? 'Programı düzenle' : 'Edit schedule',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isTr
                        ? 'Her dönem için kısa ve uzun vade günlerini seç. Boş bırakılan tür o dönemde gösterilmez.'
                        : 'Pick short- and long-term days for each period. An empty row means none in that period.',
                    style: TextStyle(color: palette.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: blocks.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final b = blocks[i];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextButton.icon(
                                      icon: const Icon(Icons.date_range_rounded, size: 18),
                                      label: Text('${_fmtDate(b.start)} – ${_fmtDate(b.end)}'),
                                      onPressed: () async {
                                        final r = await showDateRangePicker(
                                          context: ctx,
                                          firstDate: DateTime(today.year - 1),
                                          lastDate: DateTime(today.year + 3),
                                          initialDateRange:
                                              DateTimeRange(start: b.start, end: b.end),
                                        );
                                        if (r != null) {
                                          setSheet(() {
                                            b.start = r.start;
                                            b.end = r.end;
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                  if (blocks.length > 1)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded),
                                      onPressed: () => setSheet(() => blocks.removeAt(i)),
                                    ),
                                ],
                              ),
                              Text(isTr ? 'Kısa vade günleri' : 'Short-term days',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: palette.isDark ? _shortAccentDark : _shortAccent)),
                              const SizedBox(height: 4),
                              dayChips(b.shortDays,
                                  palette.isDark ? _shortAccentDark : _shortAccent),
                              const SizedBox(height: 8),
                              Text(isTr ? 'Uzun vade günleri' : 'Long-term days',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: palette.isDark ? _longAccentDark : _longAccent)),
                              const SizedBox(height: 4),
                              dayChips(b.longDays,
                                  palette.isDark ? _longAccentDark : _longAccent),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: Text(isTr ? 'Dönem ekle' : 'Add period'),
                    onPressed: () => setSheet(() {
                      final last = blocks.isEmpty ? today.subtract(const Duration(days: 1)) : blocks.last.end;
                      final start = last.add(const Duration(days: 1));
                      blocks.add(_ScheduleBlock(
                        start: start,
                        end: DateTime(start.year, start.month + 1, start.day),
                        shortDays: [1, 3, 5],
                        longDays: [2, 4, 6],
                      ));
                    }),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: () {
                      blocks.sort((a, b) => a.start.compareTo(b.start));
                      final updated = Map<String, dynamic>.from(widget.generatedPlan ?? {});
                      updated['schedule_blocks'] = blocks
                          .map((b) => {
                                'start': _dateKey(b.start),
                                'end': _dateKey(b.end),
                                'short_days': b.shortDays,
                                'long_days': b.longDays,
                              })
                          .toList();
                      Navigator.pop(ctx);
                      widget.onPlanChanged?.call(updated);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(isTr ? 'Program güncellendi.' : 'Schedule updated.'),
                      ));
                    },
                    child: Text(isTr ? 'Kaydet' : 'Save'),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (route) => false,
      );
    }
  }

  void _openTaskEditor({Map<String, dynamic>? existingTask, int? index}) {
    final isTr = widget.language == AppLanguage.tr;
    final palette = BecomePalette.of(context);
    final titleController =
        TextEditingController(text: existingTask?['title'] ?? '');
    String selectedType = existingTask?['type'] ?? 'short_term';
    int selectedXp = existingTask?['xp'] ?? 50;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final modalPalette = BecomePalette.of(ctx);
            final shortChipBg = modalPalette.isDark
                ? (selectedType == 'short_term' ? _shortAccentDark : _shortBgDark)
                : (selectedType == 'short_term' ? _shortAccent : _shortBg);
            final shortChipFg = modalPalette.isDark
                ? (selectedType == 'short_term'
                    ? const Color(0xFF062818)
                    : _shortAccentDark)
                : (selectedType == 'short_term' ? Colors.white : _shortAccent);

            final longChipBg = modalPalette.isDark
                ? (selectedType == 'long_term' ? _longAccentDark : _longBgDark)
                : (selectedType == 'long_term' ? _longAccent : _longBg);
            final longChipFg = modalPalette.isDark
                ? (selectedType == 'long_term'
                    ? const Color(0xFF0A1D3D)
                    : _longAccentDark)
                : (selectedType == 'long_term' ? Colors.white : _longAccent);

            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existingTask == null
                        ? (isTr ? 'Bu Güne Görev Ekle' : 'Add Task to Date')
                        : (isTr ? 'Görevi Düzenle' : 'Edit Task'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: modalPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: titleController,
                    style: GoogleFonts.plusJakartaSans(
                      color: modalPalette.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: isTr
                          ? 'Örn: 30 dk C1 seviye makale analizi'
                          : 'e.g., 30 min C1 article analysis',
                      hintStyle: TextStyle(color: modalPalette.textSecondary),
                      filled: true,
                      fillColor: modalPalette.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isTr ? 'Plan Türü (Takvim Rengi)' : 'Plan Type (Color)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: modalPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              setModalState(() => selectedType = 'short_term'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: shortChipBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              isTr ? 'Kısa Vade (Yeşil)' : 'Short-Term (Green)',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: shortChipFg,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              setModalState(() => selectedType = 'long_term'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: longChipBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              isTr ? 'Uzun Vade (Mavi)' : 'Long-Term (Blue)',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: longChipFg,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: modalPalette.slateBlue,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        final text = titleController.text.trim();
                        if (text.isEmpty) return;
                        final key = _dateKey(_selectedDate);
                        setState(() {
                          _calendarTasks.putIfAbsent(key, () => []);
                          if (existingTask != null && index != null) {
                            _calendarTasks[key]![index] = {
                              'title': text,
                              'subtitle': existingTask['subtitle'] ??
                                  (isTr ? 'Manuel Düzenlendi' : 'Edited'),
                              'type': selectedType,
                              'xp': selectedXp,
                              'completed': existingTask['completed'] ?? false,
                            };
                          } else {
                            _calendarTasks[key]!.add({
                              'title': text,
                              'subtitle':
                                  isTr ? 'Manuel Eklendi' : 'Added Manually',
                              'type': selectedType,
                              'xp': selectedXp,
                              'completed': false,
                            });
                          }
                        });
                        _persistDay(key);
                        Navigator.pop(ctx);
                      },
                      child: Text(
                        isTr ? 'Kaydet' : 'Save',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _moveTaskToTomorrow(int index) {
    final currentKey = _dateKey(_selectedDate);
    final tomorrow = _selectedDate.add(const Duration(days: 1));
    final tomorrowKey = _dateKey(tomorrow);
    final isTr = widget.language == AppLanguage.tr;

    setState(() {
      final task = _calendarTasks[currentKey]!.removeAt(index);
      _calendarTasks.putIfAbsent(tomorrowKey, () => []);
      _calendarTasks[tomorrowKey]!.add(task);
    });
    _persistDay(currentKey);
    _persistDay(tomorrowKey);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isTr
              ? 'Görev ertesi güne (${tomorrow.day}.${tomorrow.month}) kaydırıldı.'
              : 'Task moved to next day (${tomorrow.month}/${tomorrow.day}).',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTr = widget.language == AppLanguage.tr;
    final palette = BecomePalette.of(context);
    final hasPlan = _hasActivePlan;

    final shortBg = palette.isDark ? _shortBgDark : _shortBg;
    final shortAccent = palette.isDark ? _shortAccentDark : _shortAccent;
    final longBg = palette.isDark ? _longBgDark : _longBg;
    final longAccent = palette.isDark ? _longAccentDark : _longAccent;

    final shortTitle = isTr
        ? (widget.generatedPlan?['short_term_title_tr'] ??
            widget.generatedPlan?['short_term_title'] ??
            'Henüz Hedef Girilmedi')
        : (widget.generatedPlan?['short_term_title_en'] ??
            widget.generatedPlan?['short_term_title'] ??
            'No Goal Entered Yet');

    final longTitle = isTr
        ? (widget.generatedPlan?['long_term_title_tr'] ??
            widget.generatedPlan?['long_term_title'] ??
            'Henüz Vizyon Girilmedi')
        : (widget.generatedPlan?['long_term_title_en'] ??
            widget.generatedPlan?['long_term_title'] ??
            'No Vision Entered Yet');

    final int shortMonths =
        (widget.generatedPlan?['short_term_months'] is int)
            ? widget.generatedPlan!['short_term_months'] as int
            : 3;
    final int longMonths =
        (widget.generatedPlan?['long_term_months'] is int)
            ? widget.generatedPlan!['long_term_months'] as int
            : 8;
    final int maxMonths = shortMonths > longMonths ? shortMonths : longMonths;

    final selectedTasks = _tasksForDate(_selectedDate);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayDiff =
        _selectedDate.difference(today).inDays.clamp(0, maxMonths * 30);
    final activePhase = _getPhaseInfo(dayDiff, maxMonths, isTr);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          isTr ? 'Planlarım & Takvim' : 'My Plans & Calendar',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: palette.textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          if (hasPlan)
            IconButton(
              tooltip: isTr ? 'Planı düzenle' : 'Edit plan',
              icon: Icon(Icons.edit_calendar_rounded, color: palette.slateBlue),
              onPressed: _openEditMenu,
            ),
          TextButton(
            onPressed: widget.onToggleLanguage,
            child: Text(
              isTr ? 'EN' : 'TR',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: palette.slateBlue,
              ),
            ),
          ),
        ],
      ),
      body: !hasPlan
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: palette.border),
                    boxShadow: [
                      BoxShadow(
                        color: palette.shadow,
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 40,
                        color: palette.slateBlue,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isTr
                            ? 'Henüz Hedef ve Takvim Planı Yok'
                            : 'No Goal or Calendar Plan Yet',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isTr
                            ? 'Girişte AI mentöre hedef yazmadığın için otomatik görev veya takvim planı üretilmedi. Sana özel planı oluşturmak için AI mentöre geç.'
                            : 'No automatic tasks or calendar plan were generated because no goal was entered. Go to the AI mentor to create your plan.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          height: 1.45,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _handleBack,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.slateBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.smart_toy_outlined, size: 18),
                          label: Text(
                            isTr ? 'AI Mentöre Git' : 'Go to AI Mentor',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _GoalLegendCard(
                          bgColor: shortBg,
                          accentColor: shortAccent,
                          titleColor: palette.textPrimary,
                          badge: isTr
                              ? 'Kısa Vade ($shortMonths Ay)'
                              : 'Short-Term ($shortMonths Mo)',
                          title: shortTitle.toString(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _GoalLegendCard(
                          bgColor: longBg,
                          accentColor: longAccent,
                          titleColor: palette.textPrimary,
                          badge: isTr
                              ? 'Uzun Vade ($longMonths Ay)'
                              : 'Long-Term ($longMonths Mo)',
                          title: longTitle.toString(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: palette.heroCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.trending_up_rounded,
                            color: Color(0xFF5EEAD4), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activePhase['title'] ?? '',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF5EEAD4),
                                ),
                              ),
                              if ((activePhase['theme'] ?? '').isNotEmpty)
                                Text(
                                  activePhase['theme']!,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    color: Colors.white.withOpacity(0.85),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: palette.border),
                      boxShadow: [
                        BoxShadow(
                          color: palette.shadow,
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              icon: Icon(Icons.chevron_left_rounded,
                                  color: palette.textPrimary),
                              onPressed: () {
                                setState(() {
                                  _focusedMonth = DateTime(_focusedMonth.year,
                                      _focusedMonth.month - 1, 1);
                                });
                              },
                            ),
                            Text(
                              _formatMonthYear(_focusedMonth, isTr),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.chevron_right_rounded,
                                  color: palette.textPrimary),
                              onPressed: () {
                                setState(() {
                                  _focusedMonth = DateTime(_focusedMonth.year,
                                      _focusedMonth.month + 1, 1);
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: (isTr
                                  ? [
                                      'Pzt',
                                      'Sal',
                                      'Çar',
                                      'Per',
                                      'Cum',
                                      'Cmt',
                                      'Paz'
                                    ]
                                  : [
                                      'Mon',
                                      'Tue',
                                      'Wed',
                                      'Thu',
                                      'Fri',
                                      'Sat',
                                      'Sun'
                                    ])
                              .map((d) => SizedBox(
                                    width: 38,
                                    child: Center(
                                      child: Text(
                                        d,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 8),
                        _buildCalendarGrid(palette),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_selectedDate.day} ${_formatMonthOnly(_selectedDate, isTr)} ${isTr ? 'Programı' : 'Schedule'}',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              isTr
                                  ? '${selectedTasks.length} mikro görev listeleniyor'
                                  : '${selectedTasks.length} micro-tasks listed',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () => _openTaskEditor(),
                        icon: const Icon(Icons.add_rounded,
                            size: 18, color: Colors.white),
                        label: Text(
                          isTr ? 'Görev Ekle' : 'Add Task',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.slateBlue,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (selectedTasks.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.event_available_rounded,
                              size: 32, color: palette.slateBlue),
                          const SizedBox(height: 8),
                          Text(
                            isTr
                                ? 'Bu gün dinlenme günü. İstersen manuel görev ekleyebilirsin.'
                                : 'Rest day. Feel free to add a custom task manually.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: selectedTasks.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final task = selectedTasks[index];
                        final isShort = task['type'] == 'short_term';
                        final bgColor = isShort ? shortBg : longBg;
                        final accentColor = isShort ? shortAccent : longAccent;
                        final isDone = task['completed'] == true;

                        return Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: accentColor.withOpacity(0.45),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: palette.shadow,
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    selectedTasks[index]['completed'] = !isDone;
                                  });
                                  _persistDay(_dateKey(_selectedDate));
                                },
                                child: Icon(
                                  isDone
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: accentColor,
                                  size: 25,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: bgColor,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            isShort
                                                ? (isTr
                                                    ? 'Kısa Vade'
                                                    : 'Short-Term')
                                                : (isTr
                                                    ? 'Uzun Vade'
                                                    : 'Long-Term'),
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: accentColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '+${task['xp']} XP',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      task['title'],
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: isDone
                                            ? palette.textSecondary
                                            : palette.textPrimary,
                                        decoration: isDone
                                            ? TextDecoration.lineThrough
                                            : TextDecoration.none,
                                      ),
                                    ),
                                    if (task['subtitle'] != null) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        task['subtitle'],
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                icon: Icon(Icons.more_vert_rounded,
                                    color: palette.textSecondary),
                                onSelected: (value) {
                                  if (value == 'edit') {
                                    _openTaskEditor(
                                        existingTask: task, index: index);
                                  } else if (value == 'move') {
                                    _moveTaskToTomorrow(index);
                                  } else if (value == 'delete') {
                                    setState(() {
                                      selectedTasks.removeAt(index);
                                    });
                                    _persistDay(_dateKey(_selectedDate));
                                  }
                                },
                                itemBuilder: (ctx) => [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text(isTr ? 'Düzenle' : 'Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'move',
                                    child: Text(isTr
                                        ? 'Ertesi Güne Kaydır'
                                        : 'Move to Next Day'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      isTr ? 'Sil' : 'Delete',
                                      style: const TextStyle(
                                          color: Colors.redAccent),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildCalendarGrid(BecomePalette palette) {
    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final firstWeekday = _focusedMonth.weekday;
    final totalCells = daysInMonth + (firstWeekday - 1);

    final shortBg = palette.isDark ? _shortBgDark : _shortBg;
    final shortAccent = palette.isDark ? _shortAccentDark : _shortAccent;
    final longBg = palette.isDark ? _longBgDark : _longBg;
    final longAccent = palette.isDark ? _longAccentDark : _longAccent;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 0.80,
      ),
      itemBuilder: (context, index) {
        if (index < firstWeekday - 1) {
          return const SizedBox.shrink();
        }
        final day = index - (firstWeekday - 1) + 1;
        final date = DateTime(_focusedMonth.year, _focusedMonth.month, day);
        final tasks = _tasksForDate(date);

        final hasShort = tasks.any((t) => t['type'] == 'short_term');
        final hasLong = tasks.any((t) => t['type'] == 'long_term');

        final isSelected = date.year == _selectedDate.year &&
            date.month == _selectedDate.month &&
            date.day == _selectedDate.day;

        Color cellBg = Colors.transparent;
        Color textColor = palette.textPrimary;
        Color borderColor = Colors.transparent;

        if (hasShort && hasLong) {
          cellBg = shortBg;
          textColor = shortAccent;
          borderColor = longAccent;
        } else if (hasShort) {
          cellBg = shortBg;
          textColor = shortAccent;
          borderColor = shortAccent.withOpacity(0.45);
        } else if (hasLong) {
          cellBg = longBg;
          textColor = longAccent;
          borderColor = longAccent.withOpacity(0.45);
        }

        if (isSelected) {
          borderColor = palette.isDark ? const Color(0xFF5EEAD4) : const Color(0xFF2C3E50);
          if (!hasShort && !hasLong) {
            cellBg = palette.slateBlue;
            textColor = Colors.white;
          }
        }

        return GestureDetector(
          onTap: () {
            setState(() {
              _selectedDate = date;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: cellBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: borderColor,
                width: isSelected ? 2.4 : 1.2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                if (tasks.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    '${tasks.length}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: textColor.withOpacity(0.85),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatMonthYear(DateTime d, bool isTr) {
    final monthsTr = [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık'
    ];
    final monthsEn = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December'
    ];
    return '${isTr ? monthsTr[d.month - 1] : monthsEn[d.month - 1]} ${d.year}';
  }

  String _formatMonthOnly(DateTime d, bool isTr) {
    final monthsTr = [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık'
    ];
    final monthsEn = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return isTr ? monthsTr[d.month - 1] : monthsEn[d.month - 1];
  }
}

class _GoalLegendCard extends StatelessWidget {
  final Color bgColor;
  final Color accentColor;
  final Color titleColor;
  final String badge;
  final String title;

  const _GoalLegendCard({
    required this.bgColor,
    required this.accentColor,
    required this.titleColor,
    required this.badge,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withOpacity(0.45), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration:
                    BoxDecoration(color: accentColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  badge,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: titleColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarih aralıklı program dönemi.
class _ScheduleBlock {
  DateTime start;
  DateTime end;
  final List<int> shortDays;
  final List<int> longDays;

  _ScheduleBlock({
    required this.start,
    required this.end,
    required List<int> shortDays,
    required List<int> longDays,
  })  : shortDays = [...shortDays],
        longDays = [...longDays];
}
