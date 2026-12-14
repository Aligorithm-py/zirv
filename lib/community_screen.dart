import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'community_api.dart';
import 'local_store.dart';
import 'sample_banner.dart';

class CommunityPost {
  final String id;
  final String author;
  final String handle;
  final String goalTagTr;
  final String goalTagEn;
  final String contentTr;
  final String contentEn;
  final String timeAgoTr;
  final String timeAgoEn;
  final int streak;
  final int xp;
  int cheers;
  bool isCheered;
  final List<CommunityComment> comments;
  final bool isCurrentUser;
  final int? createdAtMs;
  final String? avatarUrl;
  final String? authorId;

  CommunityPost({
    required this.id,
    required this.author,
    required this.handle,
    required this.goalTagTr,
    required this.goalTagEn,
    required this.contentTr,
    required this.contentEn,
    required this.timeAgoTr,
    required this.timeAgoEn,
    required this.streak,
    required this.xp,
    this.cheers = 0,
    this.isCheered = false,
    List<CommunityComment>? comments,
    this.isCurrentUser = false,
    this.createdAtMs,
    this.avatarUrl,
    this.authorId,
  }) : comments = comments ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'author': author,
        'handle': handle,
        'goalTagTr': goalTagTr,
        'goalTagEn': goalTagEn,
        'contentTr': contentTr,
        'contentEn': contentEn,
        'timeAgoTr': timeAgoTr,
        'timeAgoEn': timeAgoEn,
        'streak': streak,
        'xp': xp,
        'cheers': cheers,
        'isCheered': isCheered,
        'comments': comments.map((c) => c.toJson()).toList(),
        'isCurrentUser': isCurrentUser,
        'createdAtMs': createdAtMs,
        'avatarUrl': avatarUrl,
        'authorId': authorId,
      };

  factory CommunityPost.fromJson(Map<String, dynamic> j) {
    int asInt(dynamic v) => v is int ? v : int.tryParse('$v') ?? 0;
    final created = j['createdAtMs'] is int ? j['createdAtMs'] as int : null;
    String tr = (j['timeAgoTr'] ?? '').toString();
    String en = (j['timeAgoEn'] ?? '').toString();
    if (created != null) {
      final diff = DateTime.now()
          .difference(DateTime.fromMillisecondsSinceEpoch(created));
      if (diff.inMinutes < 1) {
        tr = 'Şimdi';
        en = 'Just now';
      } else if (diff.inHours < 1) {
        tr = '${diff.inMinutes} dk önce';
        en = '${diff.inMinutes}m ago';
      } else if (diff.inDays < 1) {
        tr = '${diff.inHours} sa önce';
        en = '${diff.inHours}h ago';
      } else {
        tr = '${diff.inDays} gün önce';
        en = '${diff.inDays}d ago';
      }
    }
    final rawComments = j['comments'];
    return CommunityPost(
      id: (j['id'] ?? '').toString(),
      author: (j['author'] ?? '').toString(),
      handle: (j['handle'] ?? '').toString(),
      goalTagTr: (j['goalTagTr'] ?? '').toString(),
      goalTagEn: (j['goalTagEn'] ?? '').toString(),
      contentTr: (j['contentTr'] ?? '').toString(),
      contentEn: (j['contentEn'] ?? '').toString(),
      timeAgoTr: tr,
      timeAgoEn: en,
      streak: asInt(j['streak']),
      xp: asInt(j['xp']),
      cheers: asInt(j['cheers']),
      isCheered: j['isCheered'] == true,
      comments: rawComments is List
          ? rawComments
              .whereType<Map>()
              .map((c) =>
                  CommunityComment.fromJson(Map<String, dynamic>.from(c)))
              .toList()
          : [],
      isCurrentUser: j['isCurrentUser'] == true,
      createdAtMs: created,
      avatarUrl: (j['avatarUrl'] is String && (j['avatarUrl'] as String).isNotEmpty)
          ? j['avatarUrl'] as String
          : null,
      authorId: j['authorId']?.toString(),
    );
  }
}

class CommunityComment {
  final String author;
  final String text;
  final String timeAgo;

  const CommunityComment({
    required this.author,
    required this.text,
    required this.timeAgo,
  });

  Map<String, dynamic> toJson() =>
      {'author': author, 'text': text, 'timeAgo': timeAgo};

  factory CommunityComment.fromJson(Map<String, dynamic> j) => CommunityComment(
        author: (j['author'] ?? '').toString(),
        text: (j['text'] ?? '').toString(),
        timeAgo: (j['timeAgo'] ?? '').toString(),
      );
}

class CommunityScreen extends StatefulWidget {
  final AppLanguage language;
  final VoidCallback? onToggleLanguage;
  final int? currentUserXp;
  final int? currentUserStreak;
  final String? currentUserName;

  const CommunityScreen({
    super.key,
    required this.language,
    this.onToggleLanguage,
    this.currentUserXp = 0,
    this.currentUserStreak = 0,
    this.currentUserName = 'Sen',
  });

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  int _selectedFilterIndex = 0;

  late List<CommunityPost> _posts;

  bool _isPosting = false;

  Set<String> _blockedUsers = LocalStore.blockedUsers;
  Set<String> _reportedPosts = LocalStore.reportedPosts;

  static String _handleKey(CommunityPost p) =>
      p.handle.replaceFirst('@', '').toLowerCase();

  /// Basit uygunsuz içerik filtresi (TR/EN). Sunucu tarafında şikayet ve
  /// moderasyon ayrıca çalışır.
  static const _bannedWords = [
    'amk', 'aq', 'orospu', 'piç', 'sik', 'yarrak', 'göt', 'ibne', 'kahpe',
    'pezevenk', 'gavat', 'şerefsiz', 'oç', 'fuck', 'shit', 'bitch', 'cunt',
    'dick', 'pussy', 'whore', 'slut', 'nigger', 'nigga', 'faggot', 'retard',
  ];

  static bool _isObjectionable(String text) {
    final words = text
        .toLowerCase()
        .split(RegExp(r'[^a-zA-Z0-9çğıöşüâîû]+'))
        .where((w) => w.isNotEmpty);
    return words.any(_bannedWords.contains);
  }

  /// İlk paylaşım/yorumdan önce topluluk kurallarını gösterir ve onay alır.
  Future<bool> _ensureRulesAccepted(bool isTr) async {
    if (LocalStore.communityRulesAccepted) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isTr ? 'Topluluk Kuralları' : 'Community Rules'),
        content: SingleChildScrollView(
          child: Text(isTr
              ? 'ZİRV topluluğunda uygunsuz, saldırgan, nefret içeren, cinsel, şiddet içeren veya taciz edici içeriklere ve kötü niyetli kullanıcılara kesinlikle tolerans gösterilmez.\n\n• Uygunsuz içerikleri paylaşımın ⋮ menüsünden şikayet edebilir, kullanıcıları engelleyebilirsin.\n• Şikayetler 24 saat içinde incelenir; kuralları ihlal eden içerik kaldırılır ve hesabı kapatılır.\n\nDevam ederek bu kuralları ve Kullanım Koşulları\'nı (Apple Standart EULA) kabul etmiş olursun.'
              : 'ZIRV has zero tolerance for objectionable, offensive, hateful, sexual, violent or harassing content and for abusive users.\n\n• You can report any post and block any user from the ⋮ menu on a post.\n• Reports are reviewed within 24 hours; violating content is removed and the user is banned.\n\nBy continuing you agree to these rules and the Terms of Use (Apple Standard EULA).'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isTr ? 'Vazgeç' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isTr ? 'Kabul ediyorum' : 'I agree'),
          ),
        ],
      ),
    );
    if (ok == true) {
      LocalStore.setCommunityRulesAccepted(true);
      return true;
    }
    return false;
  }

  Future<void> _reportPost(CommunityPost post, bool isTr) async {
    final reasons = isTr
        ? {'spam': 'Spam', 'abuse': 'Taciz / nefret söylemi', 'sexual': 'Cinsel içerik', 'other': 'Diğer'}
        : {'spam': 'Spam', 'abuse': 'Harassment / hate speech', 'sexual': 'Sexual content', 'other': 'Other'};
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                isTr ? 'Neden şikayet ediyorsun?' : 'Why are you reporting this?',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final e in reasons.entries)
              ListTile(
                title: Text(e.value),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    setState(() => _reportedPosts = {..._reportedPosts, post.id});
    LocalStore.setReportedPosts(_reportedPosts);
    if (_isRemote(post.id)) CommunityApi.reportPost(post.id, reason);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(isTr
          ? 'Şikayetin alındı. Paylaşım akışından kaldırıldı; 24 saat içinde incelenecek.'
          : 'Thanks for reporting. The post was removed from your feed and will be reviewed within 24 hours.'),
    ));
  }

  Future<void> _blockUser(CommunityPost post, bool isTr) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isTr ? 'Kullanıcıyı engelle' : 'Block user'),
        content: Text(isTr
            ? '${post.author} (${post.handle}) adlı kullanıcının paylaşımlarını ve yorumlarını artık görmeyeceksin.'
            : 'You will no longer see posts or comments from ${post.author} (${post.handle}).'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isTr ? 'Vazgeç' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isTr ? 'Engelle' : 'Block'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final key = _handleKey(post);
    setState(() {
      _blockedUsers = {..._blockedUsers, key};
      for (final p in _posts) {
        p.comments.removeWhere(
            (c) => c.author == post.author);
      }
    });
    LocalStore.setBlockedUsers(_blockedUsers);
    if (post.authorId != null) CommunityApi.blockUser(post.authorId!);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(isTr
          ? '${post.author} engellendi.'
          : '${post.author} has been blocked.'),
    ));
  }

  Future<void> _unblockAll(bool isTr) async {
    setState(() => _blockedUsers = {});
    LocalStore.setBlockedUsers(_blockedUsers);
    await CommunityApi.unblockAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(isTr
          ? 'Tüm engellemeler kaldırıldı.'
          : 'All blocked users have been unblocked.'),
    ));
    await _refreshFeed();
  }

  @override
  void initState() {
    super.initState();
    // Cihazda yalnızca örnek (bot) paylaşımlar saklanır; gerçek paylaşımlar
    // her açılışta sunucudan gelir. Eski test paylaşımları böylece temizlenir.
    final saved = (LocalStore.loadPosts() ?? [])
        .map(CommunityPost.fromJson)
        .where((p) => _sampleIds.contains(p.id))
        .toList();
    if (saved.isNotEmpty) {
      _posts = saved;
    } else {
      _initPosts();
    }
    _refreshFeed();
  }

  static bool _isRemote(String id) => id.length == 36 && id.contains('-');
  static const _sampleIds = {'p1', 'p2', 'p3'};

  /// Sunucudaki ortak akışı çeker. Sunucu boşsa örnek paylaşımlar kalır.
  Future<void> _refreshFeed() async {
    final rows = await CommunityApi.fetchFeed();
    if (!mounted || rows == null) return;
    final remote = rows.map((r) {
      final created = DateTime.tryParse('${r['created_at']}');
      final comments = (r['comments'] is List ? r['comments'] as List : [])
          .whereType<Map>()
          .where((c) => !_blockedUsers
              .contains('${c['username'] ?? ''}'.toLowerCase()))
          .map((c) {
        final t = DateTime.tryParse('${c['created_at']}');
        return {
          'author': (c['author'] ?? c['username'] ?? '').toString(),
          'text': (c['text'] ?? '').toString(),
          'timeAgo': t == null ? '' : _shortAgo(t),
        };
      }).toList();
      return CommunityPost.fromJson({
        'id': r['id'],
        'author': r['display_name'] ?? r['username'],
        'handle': '@${r['username']}',
        'goalTagTr': r['tag_tr'],
        'goalTagEn': r['tag_en'],
        'contentTr': r['content'],
        'contentEn': r['content'],
        'streak': r['streak'],
        'xp': r['xp'],
        'cheers': r['cheers'],
        'isCheered': r['cheered_by_me'] == true,
        'comments': comments,
        'isCurrentUser': r['author_id'] == CommunityApi.userId,
        'createdAtMs': created?.millisecondsSinceEpoch,
        'avatarUrl': r['avatar_url'],
        'authorId': r['author_id'],
      });
    }).toList();
    remote.sort((a, b) => (b.createdAtMs ?? 0).compareTo(a.createdAtMs ?? 0));
    // Gerçek kullanıcıların paylaşımları en üstte, örnek paylaşımlar altta.
    setState(() => _posts = [
          ...remote,
          ..._posts.where((p) => _sampleIds.contains(p.id)),
        ]);
    _savePosts();
  }

  String _shortAgo(DateTime t) {
    final d = DateTime.now().difference(t.toLocal());
    final isTr = widget.language == AppLanguage.tr;
    if (d.inMinutes < 1) return isTr ? 'Şimdi' : 'Now';
    if (d.inHours < 1) return '${d.inMinutes}${isTr ? ' dk' : 'm'}';
    if (d.inDays < 1) return '${d.inHours}${isTr ? ' sa' : 'h'}';
    return '${d.inDays}${isTr ? ' g' : 'd'}';
  }

  /// Paylaşım öncesi bu cihazın sunucuda profili olduğundan emin olur.
  /// Hata varsa kullanıcıya gösterilecek mesajı döndürür.
  Future<String?> _ensureProfile(bool isTr) async {
    if (await CommunityApi.hasProfile()) return null;
    final profile = LocalStore.loadProfile();
    final username = (profile?['username'] ?? '').toString().trim();
    if (username.isEmpty || username == 'zirvuser') {
      return isTr
          ? 'Paylaşım yapmadan önce Profil sekmesinden kendine bir kullanıcı adı seç.'
          : 'Pick a username in the Profile tab before posting.';
    }
    final res = await CommunityApi.claimProfile(
      username: username,
      displayName: (profile?['displayName'] ?? username).toString(),
      xp: widget.currentUserXp,
      streak: widget.currentUserStreak,
    );
    switch (res) {
      case ClaimResult.ok:
        return null;
      case ClaimResult.taken:
        return isTr
            ? '"@$username" kullanıcı adı başkası tarafından alınmış. Profil sekmesinden yenisini seç.'
            : '"@$username" is already taken. Pick another one in the Profile tab.';
      case ClaimResult.offline:
        return isTr
            ? 'Bağlantı kurulamadı, biraz sonra tekrar dene.'
            : 'Could not connect, please try again shortly.';
    }
  }

  void _savePosts() {
    LocalStore.savePosts(_posts
        .where((p) => _sampleIds.contains(p.id))
        .map((p) => p.toJson())
        .toList());
  }

  void _initPosts() {
    _posts = [
      CommunityPost(
        id: 'p1',
        author: 'Zeynep Kaya',
        handle: '@zeynep_focus',
        goalTagTr: 'Hedefim',
        goalTagEn: 'My Goal',
        contentTr:
            '3 aylık İngilizce ve teknik okuma hedefimin ilk ayını bitirdim. Bugün de 45 dk kesintisiz odak seansımı tamamladım, ritim oturmaya başladı.',
        contentEn:
            'Finished the first month of my 3-month English & technical reading goal. Completed today\'s 45-min focus block and the rhythm is locking in.',
        timeAgoTr: '14 dk önce',
        timeAgoEn: '14m ago',
        streak: 12,
        xp: 840,
        cheers: 24,
        comments: [
          const CommunityComment(
            author: 'Emre Y.',
            text: '12 gün seri harika, bu tempoyu bozmadan devam!',
            timeAgo: '9m',
          ),
        ],
      ),
      CommunityPost(
        id: 'p2',
        author: 'Emre Yılmaz',
        handle: '@emrey_dev',
        goalTagTr: 'Seri & XP',
        goalTagEn: 'Streak & XP',
        contentTr:
            'Erken kalkıp sabah rutinini aksatmamak zor ama görevler tamamlandıkça seri sayacını görmek acayip motive ediyor. Hedef: 30 gün seri.',
        contentEn:
            'Keeping up the morning routine isn\'t easy, but seeing the streak climb as tasks get done is super motivating. Target: 30-day streak.',
        timeAgoTr: '42 dk önce',
        timeAgoEn: '42m ago',
        streak: 9,
        xp: 620,
        cheers: 18,
        comments: [],
      ),
      CommunityPost(
        id: 'p3',
        author: 'Defne Arslan',
        handle: '@defne_reads',
        goalTagTr: 'Odak',
        goalTagEn: 'Focus',
        contentTr:
            'Telefonu başka odaya bırakıp 20 sayfa kitap + 1 saat proje çalışması yaptım. Küçük adımlarla büyük hedeflere yaklaşmak çok net hissediliyor.',
        contentEn:
            'Left my phone in another room and did 20 pages of reading + 1 hour of project work. Getting closer to big goals with small steps feels real.',
        timeAgoTr: '2 sa önce',
        timeAgoEn: '2h ago',
        streak: 6,
        xp: 410,
        cheers: 31,
        comments: [
          const CommunityComment(
            author: 'Zeynep K.',
            text: 'Telefonu uzaklaştırmak odaklanmada en etkili hamle.',
            timeAgo: '1h',
          ),
        ],
      ),
    ];
  }

  List<CommunityPost> get _filteredPosts {
    final visible = _posts
        .where((p) =>
            p.isCurrentUser ||
            (!_blockedUsers.contains(_handleKey(p)) &&
                !_reportedPosts.contains(p.id)))
        .toList();
    if (_selectedFilterIndex == 0) return visible;
    final tagFilter = _selectedFilterIndex == 1
        ? 'Hedefim'
        : (_selectedFilterIndex == 2 ? 'Seri & XP' : 'Odak');
    return visible.where((p) => p.goalTagTr == tagFilter).toList();
  }

  void _openCreatePostSheet(bool isTr, BecomePalette palette) {
    final controller = TextEditingController();
    int selectedTagIdx = 0;
    final tagsTr = ['Hedefim', 'Seri & XP', 'Odak'];
    final tagsEn = ['My Goal', 'Streak & XP', 'Focus'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final sheetPalette = BecomePalette.of(context);
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isTr ? 'Hedef Paylaşımı Yap' : 'Share Your Goal Update',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: sheetPalette.textPrimary,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(
                          Icons.close_rounded,
                          color: sheetPalette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: List.generate(tagsTr.length, (i) {
                      final active = selectedTagIdx == i;
                      return ChoiceChip(
                        label: Text(isTr ? tagsTr[i] : tagsEn[i]),
                        selected: active,
                        selectedColor: sheetPalette.slateBlue,
                        backgroundColor: sheetPalette.surfaceAlt,
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color:
                              active ? Colors.white : sheetPalette.textPrimary,
                        ),
                        onSelected: (_) {
                          setModalState(() => selectedTagIdx = i);
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    maxLines: 4,
                    autofocus: true,
                    style: TextStyle(color: sheetPalette.textPrimary),
                    decoration: InputDecoration(
                      hintText: isTr
                          ? 'Bugün hedefin için hangi adımı attın? Diğerleriyle paylaş...'
                          : 'What step did you take toward your goal today? Share it...',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        color: sheetPalette.textSecondary,
                      ),
                      filled: true,
                      fillColor: sheetPalette.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: sheetPalette.slateBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        final text = controller.text.trim();
                        if (text.isEmpty || _isPosting) return;
                        final messenger = ScaffoldMessenger.of(context);
                        if (_isObjectionable(text)) {
                          messenger.showSnackBar(SnackBar(
                            content: Text(isTr
                                ? 'Paylaşımın topluluk kurallarına aykırı ifadeler içeriyor.'
                                : 'Your post contains language that violates the community rules.'),
                          ));
                          return;
                        }
                        if (!await _ensureRulesAccepted(isTr)) return;
                        _isPosting = true;
                        final err = await _ensureProfile(isTr);
                        bool ok = false;
                        if (err == null) {
                          ok = await CommunityApi.createPost(
                            content: text,
                            tagTr: tagsTr[selectedTagIdx],
                            tagEn: tagsEn[selectedTagIdx],
                          );
                        }
                        _isPosting = false;
                        if (!mounted) return;
                        if (err != null || !ok) {
                          messenger.showSnackBar(SnackBar(
                            content: Text(err ??
                                (isTr
                                    ? 'Paylaşım gönderilemedi, tekrar dene.'
                                    : 'Could not post, please try again.')),
                          ));
                          return;
                        }
                        setState(() => _selectedFilterIndex = 0);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        await _refreshFeed();
                      },
                      child: Text(
                        isTr ? 'Akışta Paylaş' : 'Post to Feed',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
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

  void _openCommentsSheet(
      CommunityPost post, bool isTr, BecomePalette palette) {
    final commentController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final sheetPalette = BecomePalette.of(context);
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isTr ? 'Destek Yorumları' : 'Encouragement Notes',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: sheetPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (post.comments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        isTr
                            ? 'İlk motivasyon notunu sen bırak!'
                            : 'Leave the first encouraging note!',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          color: sheetPalette.textSecondary,
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: post.comments.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final c = post.comments[idx];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: sheetPalette.surfaceAlt,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: sheetPalette.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      c.author,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: sheetPalette.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      c.timeAgo,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: sheetPalette.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  c.text,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: sheetPalette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: commentController,
                          style: TextStyle(color: sheetPalette.textPrimary),
                          decoration: InputDecoration(
                            hintText: isTr
                                ? 'Motive edici bir yorum yaz...'
                                : 'Write an encouraging note...',
                            hintStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              color: sheetPalette.textSecondary,
                            ),
                            filled: true,
                            fillColor: sheetPalette.surfaceAlt,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: sheetPalette.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: sheetPalette.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        style: IconButton.styleFrom(
                          backgroundColor: sheetPalette.slateBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 18),
                        onPressed: () async {
                          final txt = commentController.text.trim();
                          if (txt.isEmpty) return;
                          if (_isObjectionable(txt)) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(isTr
                                  ? 'Yorumun topluluk kurallarına aykırı ifadeler içeriyor.'
                                  : 'Your note contains language that violates the community rules.'),
                            ));
                            return;
                          }
                          if (!await _ensureRulesAccepted(isTr)) return;
                          if (!mounted) return;
                          final safeName = widget.currentUserName ?? 'Sen';
                          final displayName = safeName == 'Sen'
                              ? (isTr ? 'Sen' : 'You')
                              : safeName;

                          setState(() {
                            post.comments.add(
                              CommunityComment(
                                author: displayName,
                                text: txt,
                                timeAgo: isTr ? 'Şimdi' : 'Now',
                              ),
                            );
                          });
                          setModalState(() {});
                          _savePosts();
                          commentController.clear();
                          if (_isRemote(post.id)) {
                            _ensureProfile(isTr).then((err) {
                              if (err != null) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err)));
                                }
                                return;
                              }
                              CommunityApi.addComment(post.id, txt);
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTr = widget.language == AppLanguage.tr;
    final palette = BecomePalette.of(context);
    final filters = isTr
        ? ['Tümü', 'Hedefim', 'Seri & XP', 'Odak']
        : ['All', 'My Goal', 'Streak & XP', 'Focus'];
    final visiblePosts = _filteredPosts;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          isTr ? 'Topluluk' : 'Community',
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: palette.heroCard,
        foregroundColor: Colors.white,
        onPressed: () => _openCreatePostSheet(isTr, palette),
        icon: const Icon(Icons.edit_note_rounded),
        label: Text(
          isTr ? 'Hedef Paylaş' : 'Share Goal',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          SampleDataBanner(
            isTr: isTr,
            trText:
                'Gerçek kullanıcı paylaşımları üstte, ÖRNEK paylaşımlar altta. Uygunsuz içeriği ⋮ menüsünden şikayet edebilir, kullanıcıları engelleyebilirsin.',
            enText:
                'Real member posts are on top, SAMPLE posts below. Use the ⋮ menu to report a post or block a user.',
          ),
          if (_blockedUsers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _unblockAll(isTr),
                  icon: const Icon(Icons.block_rounded, size: 16),
                  label: Text(isTr
                      ? '${_blockedUsers.length} engellenen kullanıcı • Engeli kaldır'
                      : '${_blockedUsers.length} blocked • Unblock all'),
                ),
              ),
            ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final selected = _selectedFilterIndex == idx;
                return GestureDetector(
                  onTap: () => setState(() => _selectedFilterIndex = idx),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? palette.slateBlue : palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? palette.slateBlue : palette.border,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      filters[idx],
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : palette.textPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshFeed,
              child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 90),
              itemCount: visiblePosts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final post = visiblePosts[index];
                final tagText = isTr ? post.goalTagTr : post.goalTagEn;
                final bodyText = isTr ? post.contentTr : post.contentEn;
                final timeText = isTr ? post.timeAgoTr : post.timeAgoEn;

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: post.isCurrentUser
                        ? palette.successSurface
                        : palette.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: post.isCurrentUser
                          ? palette.sageGreen.withOpacity(0.45)
                          : palette.border,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: palette.shadow,
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 19,
                            backgroundColor: palette.slateBlue.withOpacity(0.14),
                            foregroundImage: post.avatarUrl != null
                                ? NetworkImage(post.avatarUrl!)
                                : null,
                            child: Text(
                              post.author.isNotEmpty
                                  ? post.author[0].toUpperCase()
                                  : '?',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w800,
                                color: palette.slateBlue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  post.author,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${post.handle} • $timeText',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceAlt,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                            ),
                            child: Text(
                              tagText,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: palette.slateBlue,
                              ),
                            ),
                          ),
                          if (!post.isCurrentUser)
                            PopupMenuButton<String>(
                              tooltip: isTr ? 'Seçenekler' : 'Options',
                              icon: Icon(
                                Icons.more_vert_rounded,
                                size: 20,
                                color: palette.textSecondary,
                              ),
                              onSelected: (v) {
                                if (v == 'report') _reportPost(post, isTr);
                                if (v == 'block') _blockUser(post, isTr);
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'report',
                                  child: Text(isTr
                                      ? 'Paylaşımı şikayet et'
                                      : 'Report post'),
                                ),
                                PopupMenuItem(
                                  value: 'block',
                                  child: Text(isTr
                                      ? 'Kullanıcıyı engelle'
                                      : 'Block user'),
                                ),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _MiniStatChip(
                            palette: palette,
                            icon: Icons.local_fire_department_rounded,
                            iconColor: const Color(0xFFFB923C),
                            text: isTr
                                ? '${post.streak} Gün Seri'
                                : '${post.streak}d Streak',
                          ),
                          const SizedBox(width: 8),
                          _MiniStatChip(
                            palette: palette,
                            icon: Icons.star_rounded,
                            iconColor: const Color(0xFFEAB308),
                            text: '${post.xp} XP',
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        bodyText,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          height: 1.45,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: palette.border),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() {
                                post.isCheered = !post.isCheered;
                                post.cheers += post.isCheered ? 1 : -1;
                              });
                              _savePosts();
                              if (_isRemote(post.id)) {
                                final want = post.isCheered;
                                _ensureProfile(isTr).then((err) {
                                  if (err == null) {
                                    CommunityApi.setCheer(post.id, want);
                                  }
                                });
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    post.isCheered
                                        ? Icons.volunteer_activism_rounded
                                        : Icons.volunteer_activism_outlined,
                                    size: 18,
                                    color: post.isCheered
                                        ? palette.sageGreen
                                        : palette.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${post.cheers} ${isTr ? 'Destek' : 'Cheer'}',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: post.isCheered
                                          ? palette.sageGreen
                                          : palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                _openCommentsSheet(post, isTr, palette),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 17,
                                    color: palette.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${post.comments.length} ${isTr ? 'Yorum' : 'Notes'}',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  final BecomePalette palette;
  final IconData icon;
  final Color iconColor;
  final String text;

  const _MiniStatChip({
    required this.palette,
    required this.icon,
    required this.iconColor,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: iconColor),
          const SizedBox(width: 4),
          Text(
            text,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}