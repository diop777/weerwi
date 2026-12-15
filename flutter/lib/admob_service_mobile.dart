import 'package:flutter/foundation.dart' show defaultTargetPlatform, kDebugMode, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Service Google AdMob natif (Android & iOS) — multi-emplacements rentables, respectueux et anti-spam.
/// Emplacements actifs :
///   1. Bannière adaptative permanente au-dessus de la barre de navigation (WeerWiAdBanner)
///   2. Encarts AdMob Large Banner (320x100, fort eCPM) intégrés dans Ce soir, Calendrier, Ramadan & Régions (WeerWiInlineAdCard)
///   3. Interstitiel avant ouverture d'un village/ville recherché (Entrée ou clic) + téléchargement PDF + navigation espacée
class AdMobService {
  static bool _initialized = false;
  static bool adsDisabled = false; // Passe à true automatiquement pour les abonnés WeerWi Pro
  static InterstitialAd? _interstitial;
  static DateTime? _lastInterstitialShownAt;
  static int _searchCounter = 0;
  static int _searchInterstitialEvery = 2;
  static int _searchCooldownSec = 60;
  static int _tabCooldownSec = 120;
  static bool _privacyOptionsRequired = false;

  static bool get privacyOptionsRequired => _privacyOptionsRequired;

  static void configureCadence({int? searchEvery, int? searchCooldownSec, int? tabCooldownSec}) {
    if (searchEvery != null && searchEvery >= 1) _searchInterstitialEvery = searchEvery;
    if (searchCooldownSec != null && searchCooldownSec >= 15) _searchCooldownSec = searchCooldownSec;
    if (tabCooldownSec != null && tabCooldownSec >= 45) _tabCooldownSec = tabCooldownSec;
  }

  // IDs officiels de production WeerWi (remplaçables via --dart-define ; en kDebugMode, bascule auto sur les IDs test Google)
  static const String _androidBannerId = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_ID',
    defaultValue: 'ca-app-pub-8768455653648803/7684807379',
  );
  static const String _iosBannerId = String.fromEnvironment(
    'ADMOB_IOS_BANNER_ID',
    defaultValue: 'ca-app-pub-8768455653648803/1446702088',
  );
  static const String _androidInlineBannerId = String.fromEnvironment(
    'ADMOB_ANDROID_INLINE_ID',
    defaultValue: 'ca-app-pub-8768455653648803/3102710321',
  );
  static const String _iosInlineBannerId = String.fromEnvironment(
    'ADMOB_IOS_INLINE_ID',
    defaultValue: 'ca-app-pub-8768455653648803/4950832822',
  );
  static const String _androidInterstitialId = String.fromEnvironment(
    'ADMOB_ANDROID_INTERSTITIAL_ID',
    defaultValue: 'ca-app-pub-8768455653648803/8806317353',
  );
  static const String _iosInterstitialId = String.fromEnvironment(
    'ADMOB_IOS_INTERSTITIAL_ID',
    defaultValue: 'ca-app-pub-8768455653648803/4224220300',
  );

  static bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;
  static String get bannerUnitId {
    if (kDebugMode) {
      return _isIos ? 'ca-app-pub-3940256099942544/2934735716' : 'ca-app-pub-3940256099942544/6300978111';
    }
    return _isIos ? _iosBannerId : _androidBannerId;
  }

  static String get inlineBannerUnitId {
    if (kDebugMode) {
      return _isIos ? 'ca-app-pub-3940256099942544/2934735716' : 'ca-app-pub-3940256099942544/6300978111';
    }
    return _isIos ? _iosInlineBannerId : _androidInlineBannerId;
  }

  static String get interstitialUnitId {
    if (kDebugMode) {
      return _isIos ? 'ca-app-pub-3940256099942544/4411468910' : 'ca-app-pub-3940256099942544/1033173712';
    }
    return _isIos ? _iosInterstitialId : _androidInterstitialId;
  }

  static Future<void> init() async {
    if (_initialized || adsDisabled) return;
    try {
      // 1. Demande officielle de consentement RGPD / EEE / UK (Google UMP intégré à google_mobile_ads)
      final params = ConsentRequestParameters();
      ConsentInformation.instance.requestConsentInfoUpdate(
        params,
        () async {
          try {
            ConsentForm.loadAndShowConsentFormIfRequired((FormError? formError) async {
              final status = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
              _privacyOptionsRequired = status == PrivacyOptionsRequirementStatus.required;
              if (await ConsentInformation.instance.canRequestAds()) {
                await _startMobileAdsSdk();
              }
            });
          } catch (_) {
            await _startMobileAdsSdk();
          }
        },
        (FormError error) async {
          // Hors EEE ou hors-ligne : initialisation standard sécurisée
          await _startMobileAdsSdk();
        },
      );
      if (await ConsentInformation.instance.canRequestAds()) {
        await _startMobileAdsSdk();
      }
    } catch (_) {
      await _startMobileAdsSdk();
    }
  }

  static Future<void> _startMobileAdsSdk() async {
    if (_initialized || adsDisabled) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
      _preloadInterstitial();
    } catch (_) {}
  }

  /// Permet à l'utilisateur de modifier ses préférences publicitaires RGPD depuis Profil.
  static Future<bool> showPrivacyOptionsForm(BuildContext context, {String lang = 'fr'}) async {
    try {
      ConsentForm.showPrivacyOptionsForm((FormError? formError) {});
      return true;
    } catch (_) {
      return false;
    }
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

  static bool _canShow({required bool bypassCooldown}) {
    if (adsDisabled) return false;
    final now = DateTime.now();
    if (bypassCooldown) {
      _searchCounter++;
      if (_searchCounter > 1 && (_searchCounter % _searchInterstitialEvery) != 1) {
        return false;
      }
    }
    final minSeconds = bypassCooldown ? _searchCooldownSec : _tabCooldownSec;
    if (_lastInterstitialShownAt != null &&
        now.difference(_lastInterstitialShownAt!).inSeconds < minSeconds) {
      return false;
    }
    return true;
  }

  /// Affiche un interstitiel AdMob AVANT d'exécuter [onContinue] (ex: ouverture d'un village recherché).
  /// Si aucune pub n'est prête ou si le délai anti-spam est actif, exécute [onContinue] immédiatement.
  static Future<void> showInterstitialThen(
    BuildContext context, {
    required VoidCallback onContinue,
    String lang = 'fr',
    String? nextLabel,
    bool bypassCooldown = false,
  }) async {
    if (!_canShow(bypassCooldown: bypassCooldown)) {
      onContinue();
      return;
    }
    final ad = _interstitial;
    if (ad == null) {
      _preloadInterstitial();
      onContinue();
      return;
    }
    _interstitial = null;
    _lastInterstitialShownAt = DateTime.now();
    bool continued = false;
    void finish() {
      if (continued) return;
      continued = true;
      onContinue();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _preloadInterstitial();
        finish();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _preloadInterstitial();
        finish();
      },
    );
    try {
      ad.show();
    } catch (_) {
      ad.dispose();
      finish();
    }
  }

  /// Affiche un interstitiel respectueux sur action naturelle (téléchargement PDF, changement d'onglet espacé).
  static void maybeShowInterstitial() {
    if (!_canShow(bypassCooldown: false)) return;
    final ad = _interstitial;
    if (ad == null) {
      _preloadInterstitial();
      return;
    }
    _interstitial = null;
    _lastInterstitialShownAt = DateTime.now();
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

/// Encart publicitaire AdMob intégré proprement dans le flux (320x100 Large Banner à fort eCPM).
class WeerWiInlineAdCard extends StatefulWidget {
  final String lang;
  final String placementTag;
  const WeerWiInlineAdCard({super.key, this.lang = 'fr', this.placementTag = 'feed'});

  @override
  State<WeerWiInlineAdCard> createState() => _WeerWiInlineAdCardState();
}

class _WeerWiInlineAdCardState extends State<WeerWiInlineAdCard> {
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
        adUnitId: AdMobService.inlineBannerUnitId,
        size: AdSize.largeBanner,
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
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF101638).withOpacity(0.85),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD56B).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'AD',
                  style: TextStyle(color: Color(0xFFFFD56B), fontSize: 8.5, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'Sponsorisé',
                style: TextStyle(color: Colors.white38, fontSize: 9.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: _banner!.size.width.toDouble(),
            height: _banner!.size.height.toDouble(),
            child: AdWidget(ad: _banner!),
          ),
        ],
      ),
    );
  }
}
