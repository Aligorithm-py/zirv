import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'community_api.dart';
import 'sample_banner.dart';

class ArenaUser {
  final String id;
  final String name;
  final int xp;
  final int streak;
  final String badgeTr;
  final String badgeEn;
  final bool isCurrentUser;
  final String? avatarUrl;

  const ArenaUser({
    required this.id,
    required this.name,
    required this.xp,
    required this.streak,
    required this.badgeTr,
    required this.badgeEn,
    this.avatarUrl,
    this.isCurrentUser = false,
  });
}

class ArenaScreen extends StatefulWidget {
  final AppLanguage language;
  final VoidCallback? onToggleLanguage;
  final int? currentUserXp;
  final int? currentUserStreak;
  final String? currentUserName;

  const ArenaScreen({
    super.key,
    required this.language,
    this.onToggleLanguage,
    this.currentUserXp = 0,
    this.currentUserStreak = 0,
    this.currentUserName = 'Sen',
  });

  @override
  State<ArenaScreen> createState() => _ArenaScreenState();
}

class _ArenaScreenState extends State<ArenaScreen> {
  bool _isWeekly = true;
  late List<ArenaUser> _allUsers;
  List<Map<String, dynamic>> _realUsers = [];

  @override
  void initState() {
    super.initState();
    _buildLeaderboard();
    _loadRealUsers();
  }

  /// Sunucudaki gerçek kullanıcıları (XP sıralı) çeker.
  Future<void> _loadRealUsers() async {
    final rows = await CommunityApi.fetchLeaderboard();
    if (!mounted || rows == null) return;
    setState(() {
      _realUsers = rows;
      _buildLeaderboard();
    });
  }

  @override
  void didUpdateWidget(covariant ArenaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserXp != widget.currentUserXp ||
        oldWidget.currentUserStreak != widget.currentUserStreak ||
        oldWidget.language != widget.language) {
      _buildLeaderboard();
    }
  }

  int _calculateSampleXp(int index) {
    if (index < 10) {
      return 1450 - (index * 45);
    } else if (index < 40) {
      return 1000 - ((index - 10) * 15);
    } else if (index < 100) {
      return 550 - ((index - 40) * 6) + 1;
    } else {
      return (190 - ((index - 100) * 6)).clamp(15, 190);
    }
  }

  void _buildLeaderboard() {
    final sampleNames = [
      'Zeynep K.', 'Emre Y.', 'Defne A.', 'Kerem T.', 'Elif S.',
      'Mert D.', 'Selin B.', 'Can Ö.', 'İrem Ç.', 'Burak G.',
      'Deniz M.', 'Ece V.', 'Kaan R.', 'Melis H.', 'Arda P.',
      'Buse N.', 'Onur Ş.', 'Ceren L.', 'Yusuf F.', 'Aslı E.',
    ];

    final generated = <ArenaUser>[];
    final multiplier = _isWeekly ? 1 : 3;

    for (int i = 0; i < 130; i++) {
      final baseName = sampleNames[i % sampleNames.length];
      final suffix =
          i >= sampleNames.length ? ' #${(i ~/ sampleNames.length) + 1}' : '';
      final xp = _calculateSampleXp(i) * multiplier;
      final streak = i < 10
          ? (14 - i)
          : (i < 50 ? 6 - (i ~/ 12) : (i < 100 ? 2 : 1));

      generated.add(
        ArenaUser(
          id: 'user_$i',
          name: '$baseName$suffix',
          xp: xp,
          streak: streak,
          badgeTr: i < 3
              ? 'Efsanevi Odak'
              : (i < 25 ? 'İstikrarlı' : 'Gelişim Yolcusu'),
          badgeEn: i < 3
              ? 'Legendary Focus'
              : (i < 25 ? 'Consistent' : 'Growth Seeker'),
        ),
      );
    }

    // Gerçek kullanıcılar (kendimiz hariç; kendimiz aşağıda yerel verilerle eklenir).
    for (final r in _realUsers) {
      final id = (r['id'] ?? '').toString();
      if (id.isEmpty || id == CommunityApi.userId) continue;
      final xp = (r['xp'] as num?)?.toInt() ?? 0;
      generated.add(ArenaUser(
        id: id,
        name: (r['display_name'] ?? r['username'] ?? '').toString(),
        xp: xp * multiplier,
        streak: (r['streak'] as num?)?.toInt() ?? 0,
        badgeTr: 'ZİRV Üyesi',
        badgeEn: 'ZİRV Member',
        avatarUrl: (r['avatar_url'] is String &&
                (r['avatar_url'] as String).isNotEmpty)
            ? r['avatar_url'] as String
            : null,
      ));
    }

    final isTr = widget.language == AppLanguage.tr;
    final safeName = widget.currentUserName ?? 'Sen';
    final displayName =
        safeName == 'Sen' ? (isTr ? 'Sen' : 'You') : safeName;
    final safeXp = widget.currentUserXp ?? 0;
    final safeStreak = widget.currentUserStreak ?? 0;

    generated.add(
      ArenaUser(
        id: 'current_user',
        name: displayName,
        xp: safeXp * multiplier,
        streak: safeStreak,
        badgeTr: 'Aktif Üye',
        badgeEn: 'Active Member',
        isCurrentUser: true,
      ),
    );

    generated.sort((a, b) => b.xp.compareTo(a.xp));
    _allUsers = generated;
  }

  @override
  Widget build(BuildContext context) {
    final isTr = widget.language == AppLanguage.tr;
    final palette = BecomePalette.of(context);

    final int userIndex = _allUsers.indexWhere((u) => u.isCurrentUser);
    final int userRank = userIndex + 1;
    final ArenaUser currentUser = _allUsers[userIndex];
    final bool isInTop100 = userRank <= 100;

    final List<ArenaUser> top100 = _allUsers.take(100).toList();
    final List<ArenaUser> top3 = top100.take(3).toList();
    final List<ArenaUser> rank4To100 = top100.skip(3).toList();

    final int hundredthXp = top100.isNotEmpty ? top100.last.xp : 0;
    final int xpNeededForTop100 =
        (hundredthXp - currentUser.xp + 1).clamp(1, 999999);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Arena',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: 19,
            color: palette.textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          if (widget.onToggleLanguage != null)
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
      body: Column(
        children: [
          SampleDataBanner(isTr: isTr),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _FilterTab(
                      palette: palette,
                      label: isTr ? 'Bu Hafta' : 'This Week',
                      selected: _isWeekly,
                      onTap: () {
                        if (!_isWeekly) {
                          setState(() {
                            _isWeekly = true;
                            _buildLeaderboard();
                          });
                        }
                      },
                    ),
                  ),
                  Expanded(
                    child: _FilterTab(
                      palette: palette,
                      label: isTr ? 'Tüm Zamanlar' : 'All Time',
                      selected: !_isWeekly,
                      onTap: () {
                        if (_isWeekly) {
                          setState(() {
                            _isWeekly = false;
                            _buildLeaderboard();
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              children: [
                if (top3.length == 3) _buildPodiumCard(top3, isTr, palette),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isTr ? 'İlk 100 Sıralaması' : 'Top 100 Leaderboard',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      isTr ? 'İlk 100 Listelenir' : 'Top 100 Shown',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: rank4To100.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final rank = idx + 4;
                    final user = rank4To100[idx];
                    return _RankRowTile(
                      palette: palette,
                      rank: rank,
                      user: user,
                      isTr: isTr,
                    );
                  },
                ),
              ],
            ),
          ),
          if (!isInTop100)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: BoxDecoration(
                color: palette.heroCard,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
                border: Border(top: BorderSide(color: palette.border)),
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 12,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '#$userRank',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF5EEAD4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isTr
                                ? 'Senin Sıralaman (İlk 100 Dışı)'
                                : 'Your Rank (Outside Top 100)',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isTr
                                ? 'İlk 100\'e girmek için +$xpNeededForTop100 XP daha kazan'
                                : 'Earn +$xpNeededForTop100 XP more to enter Top 100',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${currentUser.xp} XP',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFFFACC15),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.local_fire_department_rounded,
                              size: 13,
                              color: Color(0xFFFB923C),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${currentUser.streak}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPodiumCard(
    List<ArenaUser> top3,
    bool isTr,
    BecomePalette palette,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
      decoration: BoxDecoration(
        color: palette.heroCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: _PodiumColumn(
              rank: 2,
              user: top3[1],
              medalColor: const Color(0xFFCBD5E1),
              barHeight: 62,
              isTr: isTr,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _PodiumColumn(
              rank: 1,
              user: top3[0],
              medalColor: const Color(0xFFFACC15),
              barHeight: 82,
              isTr: isTr,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _PodiumColumn(
              rank: 3,
              user: top3[2],
              medalColor: const Color(0xFFD97706),
              barHeight: 48,
              isTr: isTr,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  final BecomePalette palette;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterTab({
    required this.palette,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.slateBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PodiumColumn extends StatelessWidget {
  final int rank;
  final ArenaUser user;
  final Color medalColor;
  final double barHeight;
  final bool isTr;

  const _PodiumColumn({
    required this.rank,
    required this.user,
    required this.medalColor,
    required this.barHeight,
    required this.isTr,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rank == 1)
          Icon(Icons.workspace_premium_rounded, color: medalColor, size: 24),
        const SizedBox(height: 4),
        CircleAvatar(
          radius: rank == 1 ? 24 : 20,
          backgroundColor: medalColor.withOpacity(0.22),
          foregroundImage:
              user.avatarUrl != null ? NetworkImage(user.avatarUrl!) : null,
          child: Text(
            user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: rank == 1 ? 16 : 14,
              color: medalColor,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          user.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: user.isCurrentUser ? const Color(0xFF5EEAD4) : Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${user.xp} XP',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: medalColor,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: barHeight,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(rank == 1 ? 0.14 : 0.08),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            border: Border.all(color: medalColor.withOpacity(0.45)),
          ),
          alignment: Alignment.center,
          child: Text(
            '#$rank',
            style: GoogleFonts.plusJakartaSans(
              fontSize: rank == 1 ? 18 : 15,
              fontWeight: FontWeight.w800,
              color: medalColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _RankRowTile extends StatelessWidget {
  final BecomePalette palette;
  final int rank;
  final ArenaUser user;
  final bool isTr;

  const _RankRowTile({
    required this.palette,
    required this.rank,
    required this.user,
    required this.isTr,
  });

  @override
  Widget build(BuildContext context) {
    final isMe = user.isCurrentUser;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isMe ? palette.successSurface : palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe ? palette.sageGreen : palette.border,
          width: isMe ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '#$rank',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isMe ? palette.sageGreen : palette.textSecondary,
              ),
            ),
          ),
          CircleAvatar(
            radius: 18,
            backgroundColor: isMe
                ? palette.sageGreen.withOpacity(0.18)
                : palette.slateBlue.withOpacity(0.12),
            foregroundImage:
                user.avatarUrl != null ? NetworkImage(user.avatarUrl!) : null,
            child: Text(
              user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isMe ? palette.sageGreen : palette.slateBlue,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isTr ? user.badgeTr : user.badgeEn,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 15,
                color: Color(0xFFFB923C),
              ),
              const SizedBox(width: 2),
              Text(
                '${user.streak}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: palette.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              '${user.xp} XP',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isMe ? palette.sageGreen : palette.slateBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}