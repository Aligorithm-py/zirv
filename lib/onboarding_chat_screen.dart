import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ads_service.dart';
import 'app_theme.dart';
import 'app_strings.dart';
import 'ai_mentor_service.dart';
import 'main_navigation_screen.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final Map<String, dynamic>? generatedPlan;

  ChatMessage({
    required this.text,
    required this.isUser,
    this.generatedPlan,
  });
}

class OnboardingChatScreen extends StatefulWidget {
  final AppLanguage language;

  /// Doluysa sohbet "mevcut planı düzenleme" modunda açılır.
  final Map<String, dynamic>? existingPlan;

  const OnboardingChatScreen({
    super.key,
    required this.language,
    this.existingPlan,
  });

  @override
  State<OnboardingChatScreen> createState() => _OnboardingChatScreenState();
}

class _OnboardingChatScreenState extends State<OnboardingChatScreen> {
  static const int _dailyMessageLimit = 6;
  static const String _prefDateKey = 'zirv_ai_quota_date';
  static const String _prefCountKey = 'zirv_ai_quota_count';
  static const String _prefBonusKey = 'zirv_ai_quota_bonus';
  // Günde en fazla 3 ödüllü reklam (3 x 3 = 9 ek mesaj).
  static const int _maxBonusPerDay = AdsService.rewardMessages * 3;

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  final List<dynamic> _apiHistory = [];
  final Random _random = Random();

  bool _isTyping = false;
  bool _hasAskedHorizonPriority = false;
  int _usedMessagesToday = 0;
  int _bonusMessagesToday = 0;
  bool _isLoadingRewarded = false;

  // Sıra / bekleme durumu değişkenleri
  bool _isInQueue = false;
  int _queuePosition = 0;
  int _queueSecondsLeft = 0;
  Timer? _queueTimer;

  int get _totalDailyMessages => _dailyMessageLimit + _bonusMessagesToday;

  int get _remainingMessages =>
      (_totalDailyMessages - _usedMessagesToday).clamp(0, _totalDailyMessages);

  bool get _canWatchRewarded =>
      AdsService.isSupported && _bonusMessagesToday < _maxBonusPerDay;

  /// Ödüllü reklam izletir; tamamlanırsa bugünkü mesaj hakkını artırır.
  Future<void> _watchRewardedForMessages() async {
    if (_isLoadingRewarded) return;
    final isTr = widget.language == AppLanguage.tr;
    setState(() => _isLoadingRewarded = true);
    final result = await AdsService.showRewarded();
    if (!mounted) return;
    setState(() => _isLoadingRewarded = false);
    if (result == RewardedResult.skipped) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isTr
                ? 'Ek mesaj için reklamı sonuna kadar izlemelisin.'
                : 'Watch the ad to the end to get extra messages.',
          ),
        ),
      );
      return;
    }
    // Reklam izlendiyse ödül verilir. Reklam hiç yüklenemediyse (stok yok,
    // ağ sorunu vb.) kullanıcı cezalandırılmaz: ödül yine verilir.
    // Günlük üst sınır (_maxBonusPerDay) her iki durumda da geçerlidir.
    final nextBonus = (_bonusMessagesToday + AdsService.rewardMessages)
        .clamp(0, _maxBonusPerDay);
    setState(() => _bonusMessagesToday = nextBonus);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefDateKey, _todayKey());
      await prefs.setInt(_prefBonusKey, nextBonus);
    } catch (_) {}
    if (result == RewardedResult.unavailable && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isTr
                ? 'Şu an reklam bulunamadı, +${AdsService.rewardMessages} mesaj hediye!'
                : 'No ad available right now, +${AdsService.rewardMessages} messages on us!',
          ),
        ),
      );
    }
  }

  bool get _isQuotaExhausted => _remainingMessages <= 0;

  bool get _isInputLocked => _isTyping || _isInQueue || _isQuotaExhausted;

  @override
  void initState() {
    super.initState();
    final isTrInit = widget.language == AppLanguage.tr;
    final greeting = widget.existingPlan != null
        ? (isTrInit
            ? 'Planını birlikte düzenleyelim. Neyi değiştirmek istersin? Örneğin: "26 Aralık–1 Ocak arası sadece kısa vade, 1 Ocak–1 Mart arası sadece uzun vade, sonra haftada 3 gün kısa 3 gün uzun vade olsun."'
            : 'Let\'s adjust your plan. What would you like to change? For example: "Only short-term goals Dec 26–Jan 1, only long-term Jan 1–Mar 1, then 3 days short-term and 3 days long-term each week."')
        : AppStrings.get(widget.language, 'ada_greeting');
    _messages.add(ChatMessage(text: greeting, isUser: false));
    _apiHistory.add({'role': 'model', 'text': greeting});
    _loadDailyQuota();
    _loadAiConsent();
  }

  // ─── Yapay zekâ veri paylaşımı onayı (App Store 5.1.2(i)) ───
  static const String _prefAiConsentKey = 'zirv_ai_consent_v1';
  bool _hasAiConsent = false;

  Future<void> _loadAiConsent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = prefs.getBool(_prefAiConsentKey) ?? false;
      if (mounted) setState(() => _hasAiConsent = ok);
    } catch (_) {}
  }

  Future<bool> _ensureAiConsent() async {
    if (_hasAiConsent) return true;
    final isTr = widget.language == AppLanguage.tr;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (context) => AiConsentSheet(isTr: isTr),
    );
    if (accepted == true) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefAiConsentKey, true);
      } catch (_) {}
      if (mounted) setState(() => _hasAiConsent = true);
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _queueTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _startQueueCheck({
    required int minSeconds,
    required int maxSeconds,
    int? startPosition,
  }) {
    _queueTimer?.cancel();
    final totalSeconds =
        minSeconds + _random.nextInt((maxSeconds - minSeconds + 1).clamp(1, 10));
    int currentPos = startPosition ?? (1 + _random.nextInt(3));

    setState(() {
      _isInQueue = true;
      _queueSecondsLeft = totalSeconds;
      _queuePosition = currentPos;
    });

    _queueTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_queueSecondsLeft <= 1) {
        timer.cancel();
        setState(() {
          _isInQueue = false;
          _queueSecondsLeft = 0;
          _queuePosition = 0;
        });
      } else {
        setState(() {
          _queueSecondsLeft--;
          if (_queuePosition > 1 && _queueSecondsLeft % 2 == 0) {
            _queuePosition--;
          }
        });
      }
    });
  }

  Future<void> _waitForMessageQueue() async {
    // Yapay bekleme sırası kaldırıldı: mesajlar anında gönderilir.
    return;
    // ignore: dead_code
    if (_isInQueue) {
      while (_isInQueue && mounted) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
      return;
    }

    final completer = Completer<void>();
    final waitSec = 2 + _random.nextInt(2); // 2-3 saniyelik hafif sıra
    int pos = 1 + _random.nextInt(2);

    setState(() {
      _isInQueue = true;
      _queueSecondsLeft = waitSec;
      _queuePosition = pos;
    });

    _queueTimer?.cancel();
    _queueTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        if (!completer.isCompleted) completer.complete();
        return;
      }

      if (_queueSecondsLeft <= 1) {
        timer.cancel();
        setState(() {
          _isInQueue = false;
          _queueSecondsLeft = 0;
          _queuePosition = 0;
        });
        if (!completer.isCompleted) completer.complete();
      } else {
        setState(() {
          _queueSecondsLeft--;
          if (_queuePosition > 1) _queuePosition--;
        });
      }
    });

    await completer.future;
  }

  String _todayKey() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  Future<void> _loadDailyQuota() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = _todayKey();
      final savedDate = prefs.getString(_prefDateKey);

      if (savedDate != today) {
        await prefs.setString(_prefDateKey, today);
        await prefs.setInt(_prefCountKey, 0);
        await prefs.setInt(_prefBonusKey, 0);
        if (mounted) {
          setState(() {
            _usedMessagesToday = 0;
            _bonusMessagesToday = 0;
          });
        }
      } else {
        final count = prefs.getInt(_prefCountKey) ?? 0;
        final bonus = prefs.getInt(_prefBonusKey) ?? 0;
        if (mounted) {
          setState(() {
            _usedMessagesToday = count;
            _bonusMessagesToday = bonus.clamp(0, _maxBonusPerDay);
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _incrementDailyQuota() async {
    final nextCount = (_usedMessagesToday + 1).clamp(0, _totalDailyMessages);
    setState(() {
      _usedMessagesToday = nextCount;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefDateKey, _todayKey());
      await prefs.setInt(_prefCountKey, nextCount);
    } catch (_) {}
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 140), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  bool _mentionsMultipleGoals(String text) {
    final lower = text.toLowerCase();
    int hits = 0;
    const keywords = [
      'yks',
      'tyt',
      'ayt',
      'spor',
      'fitness',
      'gym',
      'ingilizce',
      'yazılım',
      'kodlama',
      'sınav',
      'okul',
      'üniversite',
      'proje',
      'kitap',
    ];
    for (final k in keywords) {
      if (lower.contains(k)) hits++;
    }
    final hasConjunction = lower.contains(' ve ') ||
        lower.contains(' hem ') ||
        lower.contains(' ayrıca ');
    return hits >= 2 || (hits >= 1 && hasConjunction);
  }

  Future<void> _sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isTyping || _isInQueue) return;

    final isTr = widget.language == AppLanguage.tr;

    if (!await _ensureAiConsent()) return;
    if (!mounted) return;

    if (_isQuotaExhausted) {
      setState(() {
        _messages.add(
          ChatMessage(
            text: isTr
                ? 'Bugünkü $_totalDailyMessages AI koçluk mesaj hakkın doldu. Hakların yarın otomatik olarak yenilenecek.'
                : 'You have used all $_totalDailyMessages AI coaching messages for today. Your quota will reset tomorrow.',
            isUser: false,
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    await _waitForMessageQueue();
    if (!mounted) return;

    await _incrementDailyQuota();

    final bool shouldPromptShortLong =
        widget.existingPlan == null &&
            !_hasAskedHorizonPriority &&
            _mentionsMultipleGoals(trimmed);

    if (shouldPromptShortLong) {
      _hasAskedHorizonPriority = true;
    }

    final String apiPromptText = shouldPromptShortLong
        ? '$trimmed\n\n[Sistem Notu: Kullanıcı birden fazla hedeften bahsetti. Planı kurmadan önce saydığı HER hedefin kısa vade mi uzun vade mi olduğunu, hangi günlerde ve hangi tarih aralıklarında çalışılacağını netleştiren kısa sorular sor. Hiçbir hedefi atlama.]'
        : trimmed;

    setState(() {
      _messages.add(ChatMessage(text: trimmed, isUser: true));
      _apiHistory.add({'role': 'user', 'text': apiPromptText});
      _controller.clear();
      _isTyping = true;
    });
    _scrollToBottom();

    try {
      final result = await AiMentorService.sendMessage(
        chatHistory: _apiHistory,
        language: widget.language,
        currentPlan: widget.existingPlan,
      );

      if (!mounted) return;

      String finalReply = result.replyText;
      if (shouldPromptShortLong &&
          result.generatedPlan == null &&
          !finalReply.toLowerCase().contains('kısa vade') &&
          !finalReply.toLowerCase().contains('uzun vade')) {
        final extra = isTr
            ? '\n\nPlanı tam sana göre kurabilmem için her hedefin için şunları netleştirelim:\n• Kısa vade mi, uzun vade mi?\n• Hangi günlerde ve hangi tarih aralıklarında çalışmak istersin?'
            : '\n\nTo tailor your plan, let\'s clarify for each of your goals:\n• Short-term or long-term?\n• Which days and date ranges do you want to work on it?';
        finalReply = '$finalReply$extra';
      }

      if (_isQuotaExhausted && result.generatedPlan == null) {
        final limitNote = isTr
            ? '\n\n(Not: Bugünkü $_dailyMessageLimit/$_dailyMessageLimit mesaj hakkını tamamladın. Yarın kaldığımız yerden devam edebiliriz.)'
            : '\n\n(Note: You have reached your $_dailyMessageLimit/$_dailyMessageLimit daily message limit. We can continue tomorrow.)';
        finalReply = '$finalReply$limitNote';
      }

      setState(() {
        _isTyping = false;
        _messages.add(
          ChatMessage(
            text: finalReply,
            isUser: false,
            generatedPlan: result.generatedPlan,
          ),
        );
        _apiHistory.add({'role': 'model', 'text': finalReply});
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTyping = false;
        _messages.add(
          ChatMessage(
            text: isTr
                ? 'Bağlantıda bir sorun oluştu. API anahtarını kontrol edip tekrar dener misin?'
                : 'Connection issue. Please check your API key and try again.',
            isUser: false,
          ),
        );
      });
      _scrollToBottom();
    }
  }

  /// Düzenleme sohbetinde Ada'nın planını mevcut planla birleştirir:
  /// başlangıç tarihi ve Ada'nın göndermediği alanlar korunur.
  Map<String, dynamic> _mergeWithExisting(Map<String, dynamic> plan) {
    final old = widget.existingPlan;
    if (old == null || old.isEmpty) return plan;
    final merged = <String, dynamic>{...old, ...plan};
    if (plan['goals'] is List && !plan.containsKey('schedule_blocks')) {
      merged.remove('schedule_blocks');
    }
    return merged;
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.language;
    final isTr = lang == AppLanguage.tr;
    final palette = BecomePalette.of(context);

    final Color quotaBadgeColor = _isQuotaExhausted
        ? const Color(0xFFEF4444)
        : (_remainingMessages <= 2
            ? const Color(0xFFF59E0B)
            : palette.accentSage);

    return Scaffold(
      backgroundColor: palette.backgroundCream,
      appBar: AppBar(
        backgroundColor: palette.surfaceWhite,
        elevation: 0.5,
        shadowColor: palette.shadow,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: palette.textDark,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Stack(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: palette.accentGradient,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Text(
                    'A',
                    style: TextStyle(
                      color: ZirvColors.volt,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: palette.surfaceWhite, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.get(lang, 'ada_name'),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textDark,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    AppStrings.get(lang, 'ada_status'),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.accentSage,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: quotaBadgeColor.withOpacity(0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: quotaBadgeColor.withOpacity(0.45)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 14,
                    color: quotaBadgeColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$_remainingMessages/$_dailyMessageLimit',
                    style: TextStyle(
                      color: quotaBadgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_isInQueue)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: palette.softSky.withOpacity(0.14),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.softSky,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isTr
                          ? 'Sıradasınız • Sıra #$_queuePosition • Tahmini $_queueSecondsLeft sn'
                          : 'You are in line • Queue #$_queuePosition • ~${_queueSecondsLeft}s left',
                      style: TextStyle(
                        color: palette.textDark,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_isQuotaExhausted)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFFEF4444).withOpacity(0.12),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Color(0xFFEF4444),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isTr
                          ? 'Bugünkü $_totalDailyMessages mesaj hakkın doldu. Hakların yarın yenilenecek.'
                          : 'Daily limit of $_totalDailyMessages messages reached. Resets tomorrow.',
                      style: TextStyle(
                        color: palette.textDark,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_canWatchRewarded) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed:
                          _isLoadingRewarded ? null : _watchRewardedForMessages,
                      icon: _isLoadingRewarded
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.play_circle_fill_rounded,
                              size: 18),
                      label: Text(
                        isTr
                            ? 'Reklam izle +${AdsService.rewardMessages}'
                            : 'Watch ad +${AdsService.rewardMessages}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              itemCount: _messages.length + (_isTyping ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isTyping && index == _messages.length) {
                  return _buildTypingIndicator(palette);
                }
                return _buildMessageBubble(_messages[index], lang, palette);
              },
            ),
          ),
          if (!_isInputLocked)
            Container(
              height: 42,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: _messages.length == 1
                    ? [
                        _buildQuickChip(
                            AppStrings.get(lang, 'chip_1'), palette),
                        const SizedBox(width: 8),
                        _buildQuickChip(
                            AppStrings.get(lang, 'chip_2'), palette),
                      ]
                    : [
                        _buildQuickChip(
                          isTr
                              ? 'Kısa vade önceliğimi belirle'
                              : 'Set my short-term priority',
                          palette,
                        ),
                        const SizedBox(width: 8),
                        _buildQuickChip(
                          isTr
                              ? 'Uzun vade ve hedef tarih seç'
                              : 'Choose long-term & target date',
                          palette,
                        ),
                      ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            decoration: BoxDecoration(
              color: palette.surfaceWhite,
              border: Border(top: BorderSide(color: palette.border)),
              boxShadow: [
                BoxShadow(
                  color: palette.shadow,
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: palette.backgroundCream,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: palette.border),
                    ),
                    child: TextField(
                      controller: _controller,
                      enabled: !_isInputLocked,
                      maxLines: 3,
                      minLines: 1,
                      onSubmitted: _sendMessage,
                      style: TextStyle(color: palette.textDark),
                      decoration: InputDecoration(
                        hintText: _isQuotaExhausted
                            ? (isTr
                                ? 'Bugünkü mesaj hakkın doldu'
                                : 'Daily message limit reached')
                            : (_isInQueue
                                ? (isTr
                                    ? 'Sıranız bekleniyor...'
                                    : 'Waiting in queue...')
                                : AppStrings.get(lang, 'input_hint')),
                        hintStyle: TextStyle(
                          color: palette.textMuted,
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap:
                      _isInputLocked ? null : () => _sendMessage(_controller.text),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: _isInputLocked
                          ? palette.textMuted.withOpacity(0.4)
                          : palette.softSky,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChip(String text, BecomePalette palette) {
    final isDark = palette.isDark;
    final chipBg = palette.surface;
    final chipTextColor = palette.textPrimary;
    final borderColor = isDark
        ? ZirvColors.volt.withValues(alpha: 0.35)
        : palette.slateBlue.withValues(alpha: 0.35);

    return GestureDetector(
      onTap: () => _sendMessage(text),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: chipBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: chipTextColor,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessage msg,
    AppLanguage lang,
    BecomePalette palette,
  ) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: msg.isUser ? palette.softSky : palette.surfaceWhite,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(msg.isUser ? 20 : 4),
            bottomRight: Radius.circular(msg.isUser ? 4 : 20),
          ),
          border: msg.isUser ? null : Border.all(color: palette.border),
          boxShadow: [
            BoxShadow(
              color: palette.shadow,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              msg.text,
              softWrap: true,
              style: TextStyle(
                color: msg.isUser ? Colors.white : palette.textDark,
                fontSize: 15,
                height: 1.45,
              ),
            ),
            if (msg.generatedPlan != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MainNavigationScreen(
                          initialLanguage: lang,
                          generatedPlan: _mergeWithExisting(msg.generatedPlan!),
                        ),
                      ),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.accentSage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    AppStrings.get(lang, 'view_plan_btn'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(BecomePalette palette) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: palette.surfaceWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        child: Text(
          '•••',
          style: TextStyle(
            color: palette.textMuted,
            fontSize: 18,
            letterSpacing: 3,
          ),
        ),
      ),
    );
  }
}

/// Ada'ya ilk mesajdan önce gösterilen açık rıza ekranı.
class AiConsentSheet extends StatelessWidget {
  final bool isTr;

  const AiConsentSheet({super.key, required this.isTr});

  @override
  Widget build(BuildContext context) {
    final palette = BecomePalette.of(context);
    Widget point(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: palette.slateBlue),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isTr ? 'Ada ile konuşmadan önce' : 'Before you talk to Ada',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            point(
              Icons.send_rounded,
              isTr
                  ? 'Ada\'ya yazdığın mesajlar ve son konuşma geçmişin, yanıt üretmek için üçüncü taraf yapay zekâ hizmetlerine gönderilir: Google Gemini ve yedek olarak Groq.'
                  : 'Your messages to Ada and your recent chat history are sent to third-party AI services to generate replies: Google Gemini, with Groq as a backup.',
            ),
            point(
              Icons.person_off_rounded,
              isTr
                  ? 'Adın, e-postan veya konumun gönderilmez. Mesajlarına kişisel ya da hassas bilgi yazmamanı öneririz.'
                  : 'Your name, email or location are not sent. We recommend not writing personal or sensitive information in your messages.',
            ),
            point(
              Icons.lock_outline_rounded,
              isTr
                  ? 'Veriler yalnızca hedef planını oluşturmak için kullanılır; reklam veya satış amacıyla kullanılmaz.'
                  : 'Data is used only to build your goal plan, never for advertising or sale.',
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ZirvColors.volt,
                  foregroundColor: ZirvColors.ink,
                ),
                child: Text(isTr ? 'Kabul ediyorum, devam et' : 'I agree, continue'),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  isTr ? 'Şimdi değil' : 'Not now',
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
