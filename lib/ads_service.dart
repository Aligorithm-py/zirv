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
    } catch (_) {
      _initialized = false;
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

  /// Ödüllü reklam yükleyip gösterir. Kullanıcı ödülü hak ederse true döner.
  static Future<bool> showRewarded() async {
    if (!isSupported) return false;
    await init();
    if (!_initialized) return false;

    final loaded = Completer<RewardedAd?>();
    RewardedAd.load(
      adUnitId: rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => loaded.complete(ad),
        onAdFailedToLoad: (_) => loaded.complete(null),
      ),
    );
    final ad = await loaded.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
    if (ad == null) return false;

    final done = Completer<bool>();
    bool earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!done.isCompleted) done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        if (!done.isCompleted) done.complete(false);
      },
    );
    await ad.show(onUserEarnedReward: (_, __) => earned = true);
    return done.future;
  }
}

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
