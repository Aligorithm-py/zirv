import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'local_store.dart';
import 'onboarding_chat_screen.dart';
import 'plan_engine.dart';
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
    if (plan['goals'] is List && (plan['goals'] as List).isNotEmpty) {
      return true;
    }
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

  List<PlanGoal> get _goals => PlanEngine.goalsOf(widget.generatedPlan);

  void _populateSchedule() {
    _calendarTasks.clear();
    if (!_hasActivePlan) return;

    final isTr = widget.language == AppLanguage.tr;
    final goals = _goals;
    final range = PlanEngine.rangeOf(goals);
    if (range == null) return;

    final totalDays = (range.end.difference(range.start).inDays + 1).clamp(1, 730);
    final maxMonths = (totalDays / 30).ceil().clamp(1, 24);
    for (int i = 0; i < totalDays; i++) {
      final current = range.start.add(Duration(days: i));
      final weekNum = (i ~/ 7) + 1;
      final dayList = PlanEngine.tasksForDate(
        goals,
        current,
        isTr,
        subtitle: (_) =>
            '${_getPhaseInfo(i, maxMonths, isTr)['title']} • ${isTr ? 'Hafta' : 'Week'} $weekNum',
      );
      if (dayList.isNotEmpty) _calendarTasks[_dateKey(current)] = dayList;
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

    // Hedefleri düzenlenebilir kopyaya al.
    final goals = _goals.map((g) => g.copy()).toList();
    final titleCtrls = [
      for (final g in goals) TextEditingController(text: g.title(isTr)),
    ];

    PlanPeriod newPeriod(PlanGoal g) {
      final last = g.periods.isEmpty
          ? today.subtract(const Duration(days: 1))
          : g.periods.last.end;
      final start = last.add(const Duration(days: 1));
      return PlanPeriod(
        start: start,
        end: DateTime(start.year, start.month + 1, start.day),
        days: const [1, 3, 5],
      );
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
                  return FilterChip(
                    label: Text(dayNames[i]),
                    selected: days.contains(d),
                    showCheckmark: false,
                    selectedColor: accent.withValues(alpha: 0.25),
                    onSelected: (v) => setSheet(() {
                      v ? days.add(d) : days.remove(d);
                      days.sort();
                    }),
                  );
                }),
              );

          Widget goalCard(int gi) {
            final g = goals[gi];
            final accent = g.isLong
                ? (palette.isDark ? _longAccentDark : _longAccent)
                : (palette.isDark ? _shortAccentDark : _shortAccent);
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: titleCtrls[gi],
                          style: TextStyle(
                              fontWeight: FontWeight.w800, color: accent),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isTr
                                ? '${gi + 1}. hedef'
                                : 'Goal ${gi + 1}',
                          ),
                        ),
                      ),
                      if (goals.length > 1)
                        IconButton(
                          tooltip: isTr ? 'Hedefi sil' : 'Delete goal',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => setSheet(() {
                            goals.removeAt(gi);
                            titleCtrls.removeAt(gi);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(
                      label: Text(isTr ? 'Kısa vade' : 'Short-term'),
                      selected: !g.isLong,
                      onSelected: (_) => setSheet(() => g.term = 'short'),
                    ),
                    ChoiceChip(
                      label: Text(isTr ? 'Uzun vade' : 'Long-term'),
                      selected: g.isLong,
                      onSelected: (_) => setSheet(() => g.term = 'long'),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  for (int pi = 0; pi < g.periods.length; pi++) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            icon: const Icon(Icons.date_range_rounded, size: 18),
                            label: Text(
                                '${_fmtDate(g.periods[pi].start)} – ${_fmtDate(g.periods[pi].end)}'),
                            onPressed: () async {
                              final p = g.periods[pi];
                              final r = await showDateRangePicker(
                                context: ctx,
                                firstDate: DateTime(today.year - 1),
                                lastDate: DateTime(today.year + 3),
                                initialDateRange:
                                    DateTimeRange(start: p.start, end: p.end),
                              );
                              if (r != null) {
                                setSheet(() {
                                  p.start = r.start;
                                  p.end = r.end;
                                });
                              }
                            },
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () =>
                              setSheet(() => g.periods.removeAt(pi)),
                        ),
                      ],
                    ),
                    dayChips(g.periods[pi].days, accent),
                    const SizedBox(height: 8),
                  ],
                  TextButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(isTr ? 'Dönem ekle' : 'Add period'),
                    onPressed: () => setSheet(() => g.periods.add(newPeriod(g))),
                  ),
                ],
              ),
            );
          }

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
                        ? 'Her hedef için tarih aralıklarını ve çalışacağın günleri seç. Seçili gün yoksa hedef o dönemde görünmez.'
                        : 'Pick date ranges and days for each goal. With no days selected the goal is hidden in that period.',
                    style: TextStyle(color: palette.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: goals.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, gi) => goalCard(gi),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.flag_rounded),
                    label: Text(isTr ? 'Hedef ekle' : 'Add goal'),
                    onPressed: () => setSheet(() {
                      final g = PlanGoal(
                        titleTr: '',
                        titleEn: '',
                        term: 'short',
                        periods: [],
                        tasksTr: [],
                        tasksEn: [],
                      );
                      g.periods.add(PlanPeriod(
                        start: today,
                        end: DateTime(today.year, today.month + 3, today.day),
                        days: const [1, 3, 5],
                      ));
                      goals.add(g);
                      titleCtrls.add(TextEditingController());
                    }),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: () {
                      for (int i = 0; i < goals.length; i++) {
                        final t = titleCtrls[i].text.trim();
                        if (t.isEmpty) continue;
                        if (isTr) {
                          goals[i].titleTr = t;
                          if (goals[i].titleEn.isEmpty) goals[i].titleEn = t;
                        } else {
                          goals[i].titleEn = t;
                          if (goals[i].titleTr.isEmpty) goals[i].titleTr = t;
                        }
                      }
                      goals.removeWhere(
                          (g) => g.titleTr.isEmpty && g.titleEn.isEmpty);
                      for (final g in goals) {
                        g.periods.sort((a, b) => a.start.compareTo(b.start));
                      }
                      final updated =
                          Map<String, dynamic>.from(widget.generatedPlan ?? {});
                      updated['goals'] = PlanEngine.goalsToJson(goals);
                      updated.remove('schedule_blocks');
                      Navigator.pop(ctx);
                      widget.onPlanChanged?.call(updated);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(
                            isTr ? 'Program güncellendi.' : 'Schedule updated.'),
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
                  Builder(builder: (_) {
                    final goals = _goals;
                    final cards = <Widget>[
                      for (final g in goals)
                        _GoalLegendCard(
                          bgColor: g.isLong ? longBg : shortBg,
                          accentColor: g.isLong ? longAccent : shortAccent,
                          titleColor: palette.textPrimary,
                          badge: g.isLong
                              ? (isTr ? 'Uzun Vade' : 'Long-Term')
                              : (isTr ? 'Kısa Vade' : 'Short-Term'),
                          title: g.title(isTr),
                        ),
                    ];
                    if (cards.isEmpty) {
                      cards.addAll([
                        _GoalLegendCard(
                          bgColor: shortBg,
                          accentColor: shortAccent,
                          titleColor: palette.textPrimary,
                          badge: isTr
                              ? 'Kısa Vade ($shortMonths Ay)'
                              : 'Short-Term ($shortMonths Mo)',
                          title: shortTitle.toString(),
                        ),
                        _GoalLegendCard(
                          bgColor: longBg,
                          accentColor: longAccent,
                          titleColor: palette.textPrimary,
                          badge: isTr
                              ? 'Uzun Vade ($longMonths Ay)'
                              : 'Long-Term ($longMonths Mo)',
                          title: longTitle.toString(),
                        ),
                      ]);
                    }
                    return Column(
                      children: [
                        for (int i = 0; i < cards.length; i += 2)
                          Padding(
                            padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: cards[i]),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: i + 1 < cards.length
                                        ? cards[i + 1]
                                        : const SizedBox()),
                              ],
                            ),
                          ),
                      ],
                    );
                  }),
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
