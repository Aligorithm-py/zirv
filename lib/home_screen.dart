import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'local_store.dart';
import 'notification_service.dart';
import 'onboarding_chat_screen.dart';
import 'plan_engine.dart';
import 'welcome_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppLanguage language;
  final VoidCallback onToggleLanguage;
  final Map<String, dynamic>? generatedPlan;
  final VoidCallback? onSeeAllPlans;
  final VoidCallback? onBackToWelcome;
  final void Function(int xp, int streak)? onStatsChanged;

  const HomeScreen({
    super.key,
    required this.language,
    required this.onToggleLanguage,
    this.generatedPlan,
    this.onSeeAllPlans,
    this.onBackToWelcome,
    this.onStatsChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<dynamic> _tasks = [];
  int _baseStreak = 0;

  bool get _hasActivePlan {
    final plan = widget.generatedPlan;
    if (plan == null || plan.isEmpty) return false;

    final rawTasks = plan['daily_tasks'];
    if (rawTasks is List && rawTasks.isNotEmpty) return true;
    if (plan['goals'] is List && (plan['goals'] as List).isNotEmpty) {
      return true;
    }

    final hasGoalTitle = (plan['short_term_title_tr'] ??
                plan['short_term_title_en'] ??
                plan['short_term_title'] ??
                plan['long_term_title_tr'] ??
                plan['long_term_title_en'] ??
                plan['long_term_title'])
            ?.toString()
            .trim()
            .isNotEmpty ??
        false;

    return hasGoalTitle;
  }

  @override
  void initState() {
    super.initState();
    _baseStreak = LocalStore.streakBefore(DateTime.now());
    _initTasks();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onStatsChanged?.call(_earnedXp, _currentStreak);
    });
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language ||
        oldWidget.generatedPlan != widget.generatedPlan) {
      final completedStates =
          _tasks.map((t) => t['completed'] == true).toList();
      _initTasks();
      if (oldWidget.generatedPlan == widget.generatedPlan) {
        for (int i = 0;
            i < _tasks.length && i < completedStates.length;
            i++) {
          _tasks[i]['completed'] = completedStates[i];
        }
        _syncTaskNotifications();
      }
    }
  }

  void _initTasks() {
    _tasks.clear();
    if (!_hasActivePlan) {
      _syncTaskNotifications();
      return;
    }

    final isTr = widget.language == AppLanguage.tr;
    final now = DateTime.now();
    final todayKey = LocalStore.dayKey(now);

    // Bugünün görevleri takvimle aynı kaynaktan gelir: önce kullanıcının
    // takvimde yaptığı değişiklikler, yoksa planın o güne düşen görevleri.
    final override = LocalStore.loadCalendarOverrides()[todayKey];
    final goals = PlanEngine.goalsOf(widget.generatedPlan);
    final List<dynamic>? scheduled = override ??
        (goals.isNotEmpty ? PlanEngine.tasksForDate(goals, now, isTr) : null);
    final rawTasks = scheduled == null
        ? (widget.generatedPlan?['daily_tasks'] as List<dynamic>?)
        : null;

    if (scheduled != null) {
      for (final t in scheduled) {
        if (t is! Map) continue;
        final title = (t['title'] ?? '').toString().trim();
        if (title.isEmpty) continue;
        _tasks.add({
          'title': title,
          'xp': (t['xp'] is int) ? t['xp'] as int : 50,
          'completed': t['completed'] == true,
        });
      }
    } else if (rawTasks != null && rawTasks.isNotEmpty) {
      for (final t in rawTasks) {
        if (t is Map) {
          final map = Map<String, dynamic>.from(t);
          final localizedTitle = isTr
              ? (map['title_tr'] ??
                  map['title'] ??
                  map['title_en'] ??
                  '')
              : (map['title_en'] ??
                  map['title'] ??
                  map['title_tr'] ??
                  '');
          final cleanTitle = localizedTitle.toString().trim();
          if (cleanTitle.isEmpty) continue;

          _tasks.add({
            'title': cleanTitle,
            'xp': (map['xp'] is int)
                ? map['xp'] as int
                : (int.tryParse(map['xp']?.toString() ?? '') ?? 50),
            'completed': map['completed'] == true,
          });
        } else if (t is String && t.trim().isNotEmpty) {
          _tasks.add({
            'title': t.trim(),
            'xp': 50,
            'completed': false,
          });
        }
      }
    }

    // Bugün tamamlanan görevleri geri yükle.
    final done = LocalStore.loadHomeDone(LocalStore.dayKey(DateTime.now()));
    for (final i in done) {
      if (i < _tasks.length) _tasks[i]['completed'] = true;
    }

    _syncTaskNotifications();
  }

  void _persistTodayProgress() {
    final today = LocalStore.dayKey(DateTime.now());
    final doneIdx = <int>{
      for (int i = 0; i < _tasks.length; i++)
        if (_tasks[i]['completed'] == true) i,
    };
    LocalStore.saveHomeDone(today, doneIdx);
    LocalStore.setDayCompleted(today, _isAllCompleted);
  }

  void _syncTaskNotifications() {
    NotificationService.syncDailyMotivation(
      language: widget.language,
      plan: widget.generatedPlan,
      todayTotal: _tasks.length,
      todayDone: _tasks.where((t) => t['completed'] == true).length,
    );
  }

  void _handleBack() {
    if (widget.onBackToWelcome != null) {
      widget.onBackToWelcome!();
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (route) => false,
      );
    }
  }

  void _showNotificationsSheet(bool isTr, BecomePalette palette) {
    final items = NotificationService.buildInAppNotifications(
      isTr: isTr,
      tasks: _tasks,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        final sheetPalette = BecomePalette.of(context);
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isTr ? 'Bildirimler' : 'Notifications',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: sheetPalette.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              ...items.map(
                (item) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: sheetPalette.surfaceAlt,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: sheetPalette.border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        item.isMorning
                            ? Icons.wb_sunny_rounded
                            : Icons.nights_stay_rounded,
                        color: item.isMorning
                            ? const Color(0xFFF59E0B)
                            : sheetPalette.slateBlue,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: sheetPalette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.body,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                height: 1.4,
                                color: sheetPalette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.notifications_active_rounded),
                  label: Text(isTr ? 'Test bildirimi gönder' : 'Send test notification'),
                  onPressed: () async {
                    final ok = await NotificationService.showTestNotification(
                        widget.language);
                    if (!context.mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(isTr
                            ? 'Bildirim gösterilemedi. Ayarlar > ZİRV > Bildirimler\'den izin ver.'
                            : 'Could not show a notification. Allow it in Settings > ZİRV > Notifications.'),
                      ));
                    }
                  },
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isTr
                    ? 'Test bildirimi gelmezse telefonunun Ayarlar > ZİRV > Bildirimler bölümünden izni aç.'
                    : 'If no test notification appears, enable it in Settings > ZİRV > Notifications.',
                style: TextStyle(fontSize: 12, color: sheetPalette.textSecondary),
              ),
            ],
          ),
        );
      },
    );
  }

  int get _completedCount => _tasks.where((t) => t['completed'] == true).length;

  int get _totalTasks => _tasks.length;

  bool get _isAllCompleted => _totalTasks > 0 && _completedCount == _totalTasks;

  double get _progress => _totalTasks == 0 ? 0.0 : _completedCount / _totalTasks;

  int get _earnedXp {
    int total = 0;
    for (final task in _tasks) {
      if (task['completed'] == true) {
        total += (task['xp'] as int);
      }
    }
    return total;
  }

  int get _currentStreak => _isAllCompleted ? _baseStreak + 1 : _baseStreak;

  String _getStatusBannerText(bool isTr) {
    final remaining = _totalTasks - _completedCount;
    if (_isAllCompleted) {
      return isTr
          ? 'Tebrikler! Bugünün tüm görevlerini tamamladın ve +1 Gün Seri kazandın!'
          : 'Congrats! You completed all tasks today and earned +1 Day Streak!';
    } else if (_completedCount == 0) {
      return isTr
          ? 'Bugünkü görevlerini tamamlayarak günlük serini başlat!'
          : 'Complete today\'s tasks to start your daily streak!';
    } else {
      return isTr
          ? 'Harika gidiyorsun! Gün serisi kazanmak için kalan $remaining görevi tamamla.'
          : 'Great job! Complete the remaining $remaining task(s) to earn your day streak.';
    }
  }

  void _openMentor() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OnboardingChatScreen(language: widget.language),
      ),
    );
  }

  String _greeting(bool isTr) {
    final h = DateTime.now().hour;
    if (h < 12) return isTr ? 'Günaydın' : 'Good morning';
    if (h < 18) return isTr ? 'İyi günler' : 'Good afternoon';
    return isTr ? 'İyi akşamlar' : 'Good evening';
  }

  void _toggleTask(int index) {
    final isDone = _tasks[index]['completed'] == true;
    setState(() {
      _tasks[index]['completed'] = !isDone;
    });
    _persistTodayProgress();
    widget.onStatsChanged?.call(_earnedXp, _currentStreak);
    _syncTaskNotifications();
  }

  @override
  Widget build(BuildContext context) {
    final isTr = widget.language == AppLanguage.tr;
    final palette = BecomePalette.of(context);
    final progressPercent = (_progress * 100).round();

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            // ÜST BAŞLIK
            Row(
              children: [
                _RoundIconButton(
                  icon: Icons.terrain_rounded,
                  onTap: _handleBack,
                  filled: true,
                ),
                const Spacer(),
                _RoundIconButton(
                  icon: Icons.notifications_none_rounded,
                  onTap: () => _showNotificationsSheet(isTr, palette),
                  showDot: true,
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: widget.onToggleLanguage,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      isTr ? 'EN' : 'TR',
                      style: GoogleFonts.spaceGrotesk(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        letterSpacing: 1,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            Text(
              _greeting(isTr),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: isTr ? 'Bugün zirveye\n' : 'One step closer\n'),
                  TextSpan(
                    text: isTr ? 'bir adım daha.' : 'to the summit.',
                    style: TextStyle(color: palette.voltText),
                  ),
                ],
              ),
              style: GoogleFonts.spaceGrotesk(
                fontSize: 34,
                height: 1.05,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.4,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 22),

            // KAHRAMAN KARTI
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: palette.heroGradient,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                boxShadow: [
                  BoxShadow(
                    color: ZirvColors.violet.withValues(alpha: 0.25),
                    blurRadius: 40,
                    offset: const Offset(0, 16),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 124,
                        height: 124,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 116,
                              height: 116,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: _progress),
                                duration: const Duration(milliseconds: 700),
                                curve: Curves.easeOutCubic,
                                builder: (context, value, _) =>
                                    CircularProgressIndicator(
                                  value: value,
                                  strokeWidth: 11,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.1),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    ZirvColors.volt,
                                  ),
                                  strokeCap: StrokeCap.round,
                                ),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '%$progressPercent',
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 32,
                                    height: 1,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -1,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  isTr ? 'BUGÜN' : 'TODAY',
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2,
                                    color: Colors.white.withValues(alpha: 0.55),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          children: [
                            _StatTile(
                              icon: Icons.local_fire_department_rounded,
                              iconColor: _isAllCompleted || _currentStreak > 0
                                  ? ZirvColors.ember
                                  : Colors.white38,
                              value: '$_currentStreak',
                              label: isTr ? 'Gün seri' : 'Day streak',
                            ),
                            const SizedBox(height: 10),
                            _StatTile(
                              icon: Icons.bolt_rounded,
                              iconColor: ZirvColors.gold,
                              value: '$_earnedXp',
                              label: isTr ? 'XP kazanıldı' : 'XP earned',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_totalTasks > 0) ...[
                    const SizedBox(height: 18),
                    Row(
                      children: List.generate(_totalTasks, (i) {
                        final done = _tasks[i]['completed'] == true;
                        return Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            height: 6,
                            margin: EdgeInsets.only(
                              right: i == _totalTasks - 1 ? 0 : 5,
                            ),
                            decoration: BoxDecoration(
                              color: done
                                  ? ZirvColors.volt
                                  : Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          isTr
                              ? '$_completedCount / $_totalTasks görev tamamlandı'
                              : '$_completedCount / $_totalTasks tasks done',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),

            if (_tasks.isEmpty && _hasActivePlan)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: palette.border),
                ),
                child: Text(
                  isTr
                      ? 'Bugün programında görev yok. Dinlen, yarın devam!'
                      : 'No tasks scheduled today. Rest up and continue tomorrow!',
                  style: TextStyle(color: palette.textSecondary, fontSize: 15),
                ),
              )
            else if (_tasks.isEmpty)
              _EmptyMentorCard(isTr: isTr, onTap: _openMentor)
            else ...[
              Row(
                children: [
                  Text(
                    isTr ? 'Bugünün görevleri' : "Today's tasks",
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: palette.slateBlue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '$_completedCount/$_totalTasks',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.slateBlue,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (widget.onSeeAllPlans != null)
                    GestureDetector(
                      onTap: widget.onSeeAllPlans,
                      child: Row(
                        children: [
                          Text(
                            isTr ? 'Plan' : 'Plan',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                          Icon(
                            Icons.arrow_outward_rounded,
                            size: 16,
                            color: palette.textSecondary,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              for (int index = 0; index < _tasks.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TaskTile(
                    title: _tasks[index]['title'].toString(),
                    xp: _tasks[index]['xp'] as int,
                    done: _tasks[index]['completed'] == true,
                    onTap: () => _toggleTask(index),
                  ),
                ),
              const SizedBox(height: 6),
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: _isAllCompleted
                      ? ZirvColors.volt
                      : palette.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _isAllCompleted
                        ? Colors.transparent
                        : palette.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isAllCompleted
                          ? Icons.celebration_rounded
                          : Icons.auto_awesome_rounded,
                      size: 20,
                      color: _isAllCompleted
                          ? ZirvColors.ink
                          : palette.slateBlue,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _getStatusBannerText(isTr),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: _isAllCompleted
                              ? ZirvColors.ink
                              : palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;
  final bool showDot;

  const _RoundIconButton({
    required this.icon,
    required this.onTap,
    this.filled = false,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BecomePalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: filled ? ZirvColors.volt : palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: filled ? null : Border.all(color: palette.border),
            ),
            child: Icon(
              icon,
              size: 22,
              color: filled ? ZirvColors.ink : palette.textPrimary,
            ),
          ),
          if (showDot)
            Positioned(
              top: 10,
              right: 11,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: ZirvColors.ember,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.surface, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  final String title;
  final int xp;
  final bool done;
  final VoidCallback onTap;

  const _TaskTile({
    required this.title,
    required this.xp,
    required this.done,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BecomePalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: done
                ? palette.sageGreen.withValues(alpha: 0.45)
                : palette.border,
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: done ? ZirvColors.volt : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: done ? ZirvColors.volt : palette.textSecondary,
                  width: 2,
                ),
              ),
              child: done
                  ? const Icon(Icons.check_rounded,
                      size: 19, color: ZirvColors.ink)
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14.5,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: done ? palette.textSecondary : palette.textPrimary,
                  decoration:
                      done ? TextDecoration.lineThrough : TextDecoration.none,
                  decorationColor: palette.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: (done ? palette.sageGreen : ZirvColors.gold)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 13,
                    color: done ? palette.sageGreen : ZirvColors.gold,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '$xp',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: done ? palette.sageGreen : ZirvColors.gold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyMentorCard extends StatelessWidget {
  final bool isTr;
  final VoidCallback onTap;

  const _EmptyMentorCard({required this.isTr, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ZirvColors.violet, ZirvColors.violetDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  isTr ? 'ADIM 1' : 'STEP 1',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            isTr ? 'İlk zirveni\nbelirle.' : 'Pick your\nfirst summit.',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 28,
              height: 1.05,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isTr
                ? 'Henüz bir planın yok. Ada ile 2 dakikalık bir sohbette hedefini konuş, sana özel günlük görevlerin hazır olsun.'
                : "You don't have a plan yet. Talk to Ada for 2 minutes and get daily tasks built just for you.",
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.5,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
          const SizedBox(height: 20),
          Material(
            color: ZirvColors.volt,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 54,
                width: double.infinity,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      isTr ? 'Ada ile planla' : 'Plan with Ada',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ZirvColors.ink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: ZirvColors.ink,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _StatTile({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 20,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
