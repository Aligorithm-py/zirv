import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// ZİRV reklamları (Google AdMob): banner + ödüllü reklam.
/// Debug derlemelerinde Google'ın test birimleri kullanılır; böylece
/// geliştirme sırasında gerçek reklamlara tıklanıp hesap riske girmez.
class AdsService {
  AdsService._();

  // ---- Gerçek AdMob reklam birimleri ----
  static const _androidBanner = 'ca-app-pub-6609689995388381/7752880706';
  static const _androidRewarded = 'ca-app-pub-6609689995388381/5374129376';
  static const _iosBanner = 'ca-app-pub-6609689995388381/7703558050';
  static const _iosRewarded = 'ca-app-pub-6609689995388381/9685230277';

  // ---- Google'ın resmi test birimleri ----
  static const _testAndroidBanner = 'ca-app-pub-3940256099942544/9214589741';
  static const _testAndroidRewarded = 'ca-app-pub-3940256099942544/5224354917';
  static const _testIosBanner = 'ca-app-pub-3940256099942544/2435281174';
  static const _testIosRewarded = 'ca-app-pub-3940256099942544/1712485313';

  /// Ödüllü reklam başına verilen ek AI mentör mesajı.
  static const int rewardMessages = 3;

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static String get bannerUnitId {
    if (Platform.isIOS) return kReleaseMode ? _iosBanner : _testIosBanner;
    return kReleaseMode ? _androidBanner : _testAndroidBanner;
  }

  static String get rewardedUnitId {
    if (Platform.isIOS) return kReleaseMode ? _iosRewarded : _testIosRewarded;
    return kReleaseMode ? _androidRewarded : _testAndroidRewarded;
  }

  static bool _initialized = false;
  static bool _canRequestAds = false;
  static Future<void>? _initFuture;

  static bool get canRequestAds => _canRequestAds;

  /// Onay formunu (GDPR / UMP, gerekiyorsa) gösterir ve SDK'yı başlatır.
  /// Uygulama açılışını bekletmemek için main içinde await edilmeden çağrılır.
  static Future<void> init() {
    if (!isSupported) return Future.value();
    return _initFuture ??= _init();
  }

  static Future<void> _init() async {
    try {
      await _gatherConsent();
    } catch (_) {
      // Onay akışı başarısız olsa bile, önceki onaya göre devam edilir.
    }
    try {
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
    } catch (_) {
      _canRequestAds = true;
    }
    if (!_canRequestAds) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
      // ignore: unawaited_futures
      preloadRewarded();
    } catch (_) {
      _initialized = false;
      _initFuture = null; // sonraki denemede yeniden başlatılabilsin
    }
  }

  static Future<void> _gatherConsent() {
    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        ConsentForm.loadAndShowConsentFormIfRequired((FormError? _) {
          if (!completer.isCompleted) completer.complete();
        });
      },
      (FormError _) {
        if (!completer.isCompleted) completer.complete();
      },
    );
    return completer.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () {},
    );
  }

  /// Önceden yüklenmiş ödüllü reklam (kullanıcı butona bastığında bekletmemek için).
  static RewardedAd? _preloaded;
  static bool _preloading = false;

  /// Son yükleme hatası (hata ayıklama için).
  static String? lastError;

  /// Arka planda bir ödüllü reklam hazırlar.
  static Future<void> preloadRewarded() async {
    if (!isSupported || _preloaded != null || _preloading) return;
    _preloading = true;
    try {
      await init();
      if (!_initialized) return;
      _preloaded = await _loadRewarded();
    } finally {
      _preloading = false;
    }
  }

  static Future<RewardedAd?> _loadRewarded() {
    final loaded = Completer<RewardedAd?>();
    RewardedAd.load(
      adUnitId: rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (!loaded.isCompleted) loaded.complete(ad);
        },
        onAdFailedToLoad: (err) {
          lastError = 'code=${err.code} ${err.message}';
          debugPrint('[ZIRV ads] rewarded failed: $lastError');
          if (!loaded.isCompleted) loaded.complete(null);
        },
      ),
    );
    return loaded.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
  }

  /// Ödüllü reklam gösterir.
  /// [RewardedResult.earned]: izlendi, ödül hak edildi.
  /// [RewardedResult.skipped]: kullanıcı reklamı yarıda kapattı.
  /// [RewardedResult.unavailable]: reklam yüklenemedi (stok yok, ağ, onay vb.).
  static Future<RewardedResult> showRewarded() async {
    if (!isSupported) return RewardedResult.unavailable;
    await init();
    if (!_initialized) {
      // İlk başlatma başarısız olduysa bir kez daha dene.
      _initFuture = null;
      await init();
      if (!_initialized) return RewardedResult.unavailable;
    }

    RewardedAd? ad = _preloaded;
    _preloaded = null;
    // Önceden yüklenmiş yoksa yükle; olmazsa bir kez daha dene.
    ad ??= await _loadRewarded();
    ad ??= await _loadRewarded();
    if (ad == null) return RewardedResult.unavailable;

    final done = Completer<RewardedResult>();
    bool earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!done.isCompleted) {
          done.complete(earned ? RewardedResult.earned : RewardedResult.skipped);
        }
        preloadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        lastError = 'show code=${err.code} ${err.message}';
        ad.dispose();
        if (!done.isCompleted) done.complete(RewardedResult.unavailable);
        preloadRewarded();
      },
    );
    await ad.show(onUserEarnedReward: (_, __) => earned = true);
    return done.future;
  }
}

enum RewardedResult { earned, skipped, unavailable }

/// Ekran genişliğine uyan, alta sabitlenen banner reklam.
/// Reklam yüklenemezse hiç yer kaplamaz.
class ZirvBannerAd extends StatefulWidget {
  const ZirvBannerAd({super.key});

  @override
  State<ZirvBannerAd> createState() => _ZirvBannerAdState();
}

class _ZirvBannerAdState extends State<ZirvBannerAd> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_requested && AdsService.isSupported) {
      _requested = true;
      _load();
    }
  }

  Future<void> _load() async {
    await AdsService.init();
    if (!mounted || !AdsService.canRequestAds) return;
    final width = MediaQuery.of(context).size.width.truncate();
    final size =
        await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
    if (!mounted || size == null) return;

    final ad = BannerAd(
      adUnitId: AdsService.bannerUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted) setState(() => _ad = null);
        },
      ),
    );
    _ad = ad;
    await ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded) return const SizedBox.shrink();
    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }
}
