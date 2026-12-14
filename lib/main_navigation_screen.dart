import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'ads_service.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'arena_screen.dart';
import 'community_screen.dart';
import 'home_screen.dart';
import 'community_api.dart';
import 'local_store.dart';
import 'notification_service.dart';
import 'plans_screen.dart';
import 'profile_screen.dart';
import 'welcome_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final AppLanguage initialLanguage;
  final Map<String, dynamic>? generatedPlan;

  const MainNavigationScreen({
    super.key,
    this.initialLanguage = AppLanguage.tr,
    this.generatedPlan,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  late AppLanguage _language;

  int _userXp = 0;
  int _userStreak = 0;

  String _username = 'zirvuser';
  String _displayName = 'Sen';
  String _bio = '';
  Uint8List? _avatarBytes;
  Map<String, dynamic>? _plan;

  @override
  void initState() {
    super.initState();
    _language = widget.initialLanguage;

    // Yeni plan geldiyse kaydet, gelmediyse kayıtlı planı yükle.
    final incoming = widget.generatedPlan;
    if (incoming != null && incoming.isNotEmpty) {
      LocalStore.savePlan(incoming);
      _plan = incoming;
    } else {
      _plan = LocalStore.loadPlan();
    }

    final profile = LocalStore.loadProfile();
    if (profile != null) {
      _username = (profile['username'] ?? _username).toString();
      _displayName = (profile['displayName'] ?? _displayName).toString();
      _bio = (profile['bio'] ?? '').toString();
      final avatar = profile['avatar'];
      if (avatar is String && avatar.isNotEmpty) {
        try {
          _avatarBytes = base64Decode(avatar);
        } catch (_) {}
      }
    }

    LocalStore.setStarted(true);
    NotificationService.scheduleComebackReminder(_language);
  }

  void _toggleLanguage() {
    setState(() {
      _language =
          _language == AppLanguage.tr ? AppLanguage.en : AppLanguage.tr;
    });
    LocalStore.setLanguageCode(_language.name);
    // Planlanmış bildirimleri yeni dilde yeniden kur.
    NotificationService.scheduleComebackReminder(_language);
  }

  void _goToPlansTab() {
    setState(() {
      _currentIndex = 1;
    });
  }

  void _updateUserStats(int xp, int streak) {
    if (_userXp != xp || _userStreak != streak) {
      setState(() {
        _userXp = xp;
        _userStreak = streak;
      });
      CommunityApi.syncStats(xp, streak);
    }
  }

  void _handleProfileUpdated({
    required String username,
    required String displayName,
    required String bio,
    Uint8List? avatarBytes,
  }) {
    setState(() {
      _username = username;
      _displayName = displayName;
      _bio = bio;
      _avatarBytes = avatarBytes;
    });
    LocalStore.saveProfile(
      username: username,
      displayName: displayName,
      bio: bio,
      avatarBase64: avatarBytes == null ? null : base64Encode(avatarBytes),
    );
  }

  void _goBackToWelcome() {
    LocalStore.setStarted(false);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTr = _language == AppLanguage.tr;
    final palette = BecomePalette.of(context);

    final String safeUsername =
        _username.trim().isEmpty ? 'zirvuser' : _username.trim();
    final String safeDisplayName =
        _displayName.trim().isEmpty ? (isTr ? 'Sen' : 'You') : _displayName;
    final String safeBio = _bio;

    final List<Widget> screens = [
      HomeScreen(
        language: _language,
        onToggleLanguage: _toggleLanguage,
        generatedPlan: _plan,
        onSeeAllPlans: _goToPlansTab,
        onBackToWelcome: _goBackToWelcome,
        onStatsChanged: _updateUserStats,
      ),
      PlansScreen(
        language: _language,
        onToggleLanguage: _toggleLanguage,
        generatedPlan: _plan,
        onPlanChanged: (updated) {
          LocalStore.savePlan(updated);
          setState(() => _plan = updated);
        },
        onBack: _goBackToWelcome,
      ),
      ArenaScreen(
        language: _language,
        onToggleLanguage: _toggleLanguage,
        currentUserXp: _userXp,
        currentUserStreak: _userStreak,
        currentUserName: safeDisplayName,
      ),
      CommunityScreen(
        language: _language,
        onToggleLanguage: _toggleLanguage,
        currentUserXp: _userXp,
        currentUserStreak: _userStreak,
        currentUserName: safeDisplayName,
      ),
      ProfileScreen(
        language: _language,
        onToggleLanguage: _toggleLanguage,
        currentUserXp: _userXp,
        currentUserStreak: _userStreak,
        currentUsername: safeUsername,
        currentDisplayName: safeDisplayName,
        currentBio: safeBio,
        avatarBytes: _avatarBytes,
        onProfileUpdated: _handleProfileUpdated,
      ),
    ];

    return Scaffold(
      backgroundColor: palette.background,
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Banner reklam yalnızca Bugün ve Topluluk sekmelerinde görünür.
          Offstage(
            offstage: !(_currentIndex == 0 || _currentIndex == 3),
            child: Container(
              color: palette.background,
              alignment: Alignment.center,
              child: const ZirvBannerAd(),
            ),
          ),
          _ZirvNavBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            items: [
              _NavItem(Icons.home_rounded, isTr ? 'Bugün' : 'Today'),
              _NavItem(Icons.calendar_month_rounded, isTr ? 'Plan' : 'Plan'),
              const _NavItem(Icons.emoji_events_rounded, 'Arena'),
              _NavItem(Icons.forum_rounded, isTr ? 'Topluluk' : 'Social'),
              _NavItem(Icons.person_rounded, isTr ? 'Profil' : 'Profile'),
            ],
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;

  const _NavItem(this.icon, this.label);
}

/// Yüzen, hap şeklinde alt menü. Seçili sekme volt kapsülle vurgulanır.
class _ZirvNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;

  const _ZirvNavBar({
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BecomePalette.of(context);
    final barColor = palette.isDark ? const Color(0xFF15171E) : ZirvColors.ink;

    return Container(
      color: palette.background,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
          child: Container(
            height: 66,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              children: List.generate(items.length, (i) {
                final selected = i == currentIndex;
                final item = items[i];
                return Expanded(
                  flex: selected ? 5 : 3,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: selected ? ZirvColors.volt : Colors.transparent,
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.icon,
                            size: 22,
                            color: selected
                                ? ZirvColors.ink
                                : Colors.white.withValues(alpha: 0.5),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                softWrap: false,
                                style: GoogleFonts.spaceGrotesk(
                                  color: ZirvColors.ink,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
