import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Service Google AdMob natif (Android & iOS) — respectueux, anti-spam et prêt pour la production.
/// Pour injecter vos vrais IDs AdMob au build release :
///   flutter build appbundle --release \
///     --dart-define=ADMOB_ANDROID_BANNER_ID=ca-app-pub-XXXX/YYYY \
///     --dart-define=ADMOB_ANDROID_INTERSTITIAL_ID=ca-app-pub-XXXX/ZZZZ
class AdMobService {
  static bool _initialized = false;
  static bool adsDisabled = false; // Passe à true automatiquement pour les abonnés WeerWi Pro
  static InterstitialAd? _interstitial;
  static DateTime? _lastInterstitialShownAt;

  // IDs de test officiels Google par défaut (remplacés par --dart-define en production)
  static const String _androidBannerId = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_ID',
    defaultValue: 'ca-app-pub-3940256099942544/6300978111',
  );
  static const String _iosBannerId = String.fromEnvironment(
    'ADMOB_IOS_BANNER_ID',
    defaultValue: 'ca-app-pub-3940256099942544/2934735716',
  );
  static const String _androidInterstitialId = String.fromEnvironment(
    'ADMOB_ANDROID_INTERSTITIAL_ID',
    defaultValue: 'ca-app-pub-3940256099942544/1033173712',
  );
  static const String _iosInterstitialId = String.fromEnvironment(
    'ADMOB_IOS_INTERSTITIAL_ID',
    defaultValue: 'ca-app-pub-3940256099942544/4411468910',
  );

  static bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;
  static String get bannerUnitId => _isIos ? _iosBannerId : _androidBannerId;
  static String get interstitialUnitId => _isIos ? _iosInterstitialId : _androidInterstitialId;

  static Future<void> init() async {
    if (_initialized || adsDisabled) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
      _preloadInterstitial();
    } catch (_) {}
  }

  static void _preloadInterstitial() {
    if (adsDisabled || _interstitial != null) return;
    try {
      InterstitialAd.load(
        adUnitId: interstitialUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _interstitial = ad;
          },
          onAdFailedToLoad: (_) {
            _interstitial = null;
          },
        ),
      );
    } catch (_) {}
  }

  /// Affiche un interstitiel respectueux (au maximum 1 fois toutes les 5 minutes, uniquement sur action naturelle).
  static void maybeShowInterstitial() {
    if (adsDisabled) return;
    final now = DateTime.now();
    if (_lastInterstitialShownAt != null &&
        now.difference(_lastInterstitialShownAt!).inMinutes < 5) {
      return;
    }
    final ad = _interstitial;
    if (ad == null) {
      _preloadInterstitial();
      return;
    }
    _interstitial = null;
    _lastInterstitialShownAt = now;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _preloadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _preloadInterstitial();
      },
    );
    try {
      ad.show();
    } catch (_) {
      ad.dispose();
    }
  }
}

/// Bannière adaptative Google AdMob discrète, ancrée au-dessus de la barre de navigation.
class WeerWiAdBanner extends StatefulWidget {
  final String lang;
  const WeerWiAdBanner({super.key, this.lang = 'fr'});

  @override
  State<WeerWiAdBanner> createState() => _WeerWiAdBannerState();
}

class _WeerWiAdBannerState extends State<WeerWiAdBanner> {
  BannerAd? _banner;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (AdMobService.adsDisabled) return;
    try {
      final ad = BannerAd(
        adUnitId: AdMobService.bannerUnitId,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (a, _) {
            a.dispose();
            if (mounted) setState(() => _loaded = false);
          },
        ),
      );
      _banner = ad;
      ad.load();
    } catch (_) {}
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AdMobService.adsDisabled || !_loaded || _banner == null) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F28),
        border: Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
      ),
      child: SizedBox(
        width: _banner!.size.width.toDouble(),
        height: _banner!.size.height.toDouble(),
        child: AdWidget(ad: _banner!),
      ),
    );
  }
}
