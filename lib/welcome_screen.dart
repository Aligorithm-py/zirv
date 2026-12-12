import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'main.dart' show appThemeController;
import 'local_store.dart';
import 'main_navigation_screen.dart';
import 'onboarding_chat_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  AppLanguage _currentLang =
      LocalStore.languageCode == 'en' ? AppLanguage.en : AppLanguage.tr;
  late final AnimationController _intro;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _toggleLanguage() {
    setState(() {
      _currentLang =
          _currentLang == AppLanguage.tr ? AppLanguage.en : AppLanguage.tr;
    });
    LocalStore.setLanguageCode(_currentLang.name);
  }

  /// [start]-[end] aralığında (0-1) yukarı kayarak beliren içerik
  Widget _reveal(double start, double end, Widget child) {
    final anim = CurvedAnimation(
      parent: _intro,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      child: child,
      builder: (context, child) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - anim.value)),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTr = _currentLang == AppLanguage.tr;
    final isDarkMode = BecomePalette.of(context).isDark;

    final headline = isTr
        ? const ['Hedefini söyle.', 'Planı Ada kursun.', 'Sen tırman.']
        : const ['Name your goal.', 'Ada builds the plan.', 'You climb.'];

    return Scaffold(
      backgroundColor: ZirvColors.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Derin gece gradyanı
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF130F26), ZirvColors.ink, ZirvColors.ink],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),

          // 2. Işık küreleri
          const Positioned(
            top: -120,
            right: -100,
            child: _GlowOrb(size: 340, color: ZirvColors.violet, opacity: 0.45),
          ),
          const Positioned(
            bottom: 120,
            left: -140,
            child: _GlowOrb(size: 300, color: ZirvColors.volt, opacity: 0.16),
          ),

          // 3. Dağ silüeti + zirve bayrağı
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: MediaQuery.of(context).size.height * 0.52,
            child: AnimatedBuilder(
              animation: _intro,
              builder: (context, _) => CustomPaint(
                painter: _RidgePainter(
                  progress: Curves.easeInOutCubic
                      .transform((_intro.value * 1.2).clamp(0.0, 1.0)),
                ),
              ),
            ),
          ),

          // 4. Alt okunabilirlik katmanı
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 320,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x0008090C), Color(0xF208090C)],
                ),
              ),
            ),
          ),

          // 5. İçerik
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Üst bar
                  Row(
                    children: [
                      const _Wordmark(),
                      const Spacer(),
                      _GlassPill(
                        onTap: appThemeController.toggleTheme,
                        child: Icon(
                          isDarkMode
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_rounded,
                          color: Colors.white,
                          size: 17,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _GlassPill(
                        onTap: _toggleLanguage,
                        child: Text(
                          isTr ? 'TR' : 'EN',
                          style: GoogleFonts.spaceGrotesk(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 40),

                  // Etiket
                  _reveal(
                    0.0,
                    0.45,
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: ZirvColors.volt.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: ZirvColors.volt.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: ZirvColors.volt,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isTr ? 'YAPAY ZEKÂ MENTÖRÜN' : 'YOUR AI MENTOR',
                            style: GoogleFonts.spaceGrotesk(
                              color: ZirvColors.volt,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Büyük manifesto başlığı
                  for (int i = 0; i < headline.length; i++)
                    _reveal(
                      0.08 + i * 0.1,
                      0.55 + i * 0.1,
                      Text(
                        headline[i],
                        style: GoogleFonts.spaceGrotesk(
                          color: i == headline.length - 1
                              ? ZirvColors.volt
                              : Colors.white,
                          fontSize: 40,
                          height: 1.06,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.6,
                        ),
                      ),
                    ),

                  const SizedBox(height: 18),

                  _reveal(
                    0.35,
                    0.8,
                    Text(
                      isTr
                          ? 'Ada hedefini günlük görevlere böler, ilerlemeni takip eder ve seni her gün bir adım yukarı taşır.'
                          : 'Ada breaks your goal into daily tasks, tracks your progress and moves you one step higher every day.',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white.withValues(alpha: 0.66),
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                  ),

                  const Spacer(),

                  // Özellik çipleri
                  _reveal(
                    0.5,
                    0.9,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _FeatureChip(
                          icon: Icons.bolt_rounded,
                          label: isTr ? 'Günlük görevler' : 'Daily tasks',
                        ),
                        _FeatureChip(
                          icon: Icons.local_fire_department_rounded,
                          label: isTr ? 'Seri & XP' : 'Streak & XP',
                        ),
                        _FeatureChip(
                          icon: Icons.emoji_events_rounded,
                          label: 'Arena',
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // Ana aksiyon
                  _reveal(
                    0.6,
                    1.0,
                    Builder(builder: (context) {
                      // Plan zaten varsa yeniden başlatmak yerine mevcut planı düzenle.
                      final existing = LocalStore.loadPlan();
                      final hasPlan = existing != null && existing.isNotEmpty;
                      return _PrimaryCta(
                        label: hasPlan
                            ? (isTr ? 'Ada ile düzenle' : 'Edit with Ada')
                            : (isTr ? 'Ada ile başla' : 'Start with Ada'),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => OnboardingChatScreen(
                                language: _currentLang,
                                existingPlan: hasPlan ? existing : null,
                              ),
                            ),
                          );
                        },
                      );
                    }),
                  ),

                  const SizedBox(height: 10),

                  _reveal(
                    0.65,
                    1.0,
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: TextButton(
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (context) => MainNavigationScreen(
                                initialLanguage: _currentLang,
                              ),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: Text.rich(
                          TextSpan(
                            text: isTr
                                ? 'Zaten hesabın var mı?  '
                                : 'Already have an account?  ',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                            children: [
                              TextSpan(
                                text: AppStrings.get(_currentLang, 'login_btn'),
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  decoration: TextDecoration.underline,
                                  decorationColor: ZirvColors.volt,
                                  decorationThickness: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: ZirvColors.volt,
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.terrain_rounded,
            size: 19,
            color: ZirvColors.ink,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'ZİRV',
          style: GoogleFonts.spaceGrotesk(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: 3,
          ),
        ),
      ],
    );
  }
}

class _GlassPill extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const _GlassPill({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(100),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            height: 38,
            constraints: const BoxConstraints(minWidth: 38),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _FeatureChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeatureChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: ZirvColors.volt),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryCta extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PrimaryCta({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ZirvColors.volt,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 62,
          padding: const EdgeInsets.only(left: 24, right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: ZirvColors.volt.withValues(alpha: 0.35),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.spaceGrotesk(
                    color: ZirvColors.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: ZirvColors.ink,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: ZirvColors.volt,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;

  const _GlowOrb({
    required this.size,
    required this.color,
    required this.opacity,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// Katmanlı dağ silüetleri ve zirveye çizilen volt rota çizgisi
class _RidgePainter extends CustomPainter {
  final double progress;

  _RidgePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Arka sıra dağlar
    final back = Path()
      ..moveTo(0, h * 0.62)
      ..lineTo(w * 0.18, h * 0.42)
      ..lineTo(w * 0.32, h * 0.55)
      ..lineTo(w * 0.62, h * 0.18)
      ..lineTo(w * 0.8, h * 0.4)
      ..lineTo(w, h * 0.3)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      back,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ZirvColors.violet.withValues(alpha: 0.35),
            ZirvColors.violet.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Ön sıra dağlar
    final front = Path()
      ..moveTo(0, h * 0.8)
      ..lineTo(w * 0.25, h * 0.6)
      ..lineTo(w * 0.42, h * 0.72)
      ..lineTo(w * 0.7, h * 0.48)
      ..lineTo(w, h * 0.7)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()..color = const Color(0xFF0E0C1A),
    );

    // Zirveye giden rota (kesikli değil, ilerleyen volt çizgisi)
    final route = Path()
      ..moveTo(w * 0.06, h * 0.96)
      ..lineTo(w * 0.24, h * 0.74)
      ..lineTo(w * 0.36, h * 0.8)
      ..lineTo(w * 0.5, h * 0.5)
      ..lineTo(w * 0.56, h * 0.38)
      ..lineTo(w * 0.62, h * 0.18);

    for (final metric in route.computeMetrics()) {
      final drawn = metric.extractPath(0, metric.length * progress);
      canvas.drawPath(
        drawn,
        Paint()
          ..color = ZirvColors.volt.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawPath(
        drawn,
        Paint()
          ..color = ZirvColors.volt
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Zirve noktası
    if (progress > 0.98) {
      final peak = Offset(w * 0.62, h * 0.18);
      canvas.drawCircle(
        peak,
        14,
        Paint()..color = ZirvColors.volt.withValues(alpha: 0.2),
      );
      canvas.drawCircle(peak, 6, Paint()..color = ZirvColors.volt);
    }
  }

  @override
  bool shouldRepaint(covariant _RidgePainter old) => old.progress != progress;
}
