import 'package:flutter/material.dart';

/// Implémentation Web (prévisualisation fidèle de l'interstitiel AdMob et des emplacements inline,
/// tandis que le vrai SDK natif google_mobile_ads tourne sur Android & iOS).
class AdMobService {
  static bool adsDisabled = false;
  static DateTime? _lastInterstitialShownAt;
  static int _searchCounter = 0;
  static int _searchInterstitialEvery = 2;
  static int _searchCooldownSec = 60;
  static int _tabCooldownSec = 120;

  static bool get privacyOptionsRequired => true;

  static void configureCadence({int? searchEvery, int? searchCooldownSec, int? tabCooldownSec}) {
    if (searchEvery != null && searchEvery >= 1) _searchInterstitialEvery = searchEvery;
    if (searchCooldownSec != null && searchCooldownSec >= 15) _searchCooldownSec = searchCooldownSec;
    if (tabCooldownSec != null && tabCooldownSec >= 45) _tabCooldownSec = tabCooldownSec;
  }

  static Future<void> init() async {}
  static void maybeShowInterstitial() {}

  static Future<bool> showPrivacyOptionsForm(BuildContext context, {String lang = 'fr'}) async {
    final isFr = lang == 'fr';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0E1434),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isFr ? 'Préférences publicitaires (RGPD / UMP)' : 'Ad Privacy Preferences (GDPR / UMP)',
          style: const TextStyle(color: Color(0xFFFFD56B), fontSize: 15, fontWeight: FontWeight.w800),
        ),
        content: Text(
          isFr
              ? 'Sur Android et iOS, ce bouton ouvre le formulaire officiel Google UMP permettant de choisir entre publicités personnalisées ou non personnalisées.'
              : 'On Android and iOS, this opens the official Google UMP consent form to manage personalized or non-personalized ads.',
          style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isFr ? 'Compris' : 'Got it', style: const TextStyle(color: Color(0xFF5CE1E6))),
          ),
        ],
      ),
    );
    return true;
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

  /// Affiche l'interstitiel AdMob AVANT l'ouverture du village/ville recherché, puis appelle [onContinue].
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
    _lastInterstitialShownAt = DateTime.now();

    final isFr = lang == 'fr';
    final title = isFr ? 'Annonce Google AdMob' : 'Google AdMob Ad';
    final subtitle = isFr
        ? 'Cette publicité soutient WeerWi gratuitement (NASA JPL DE421 • 195 pays • Qibla).'
        : 'This ad keeps WeerWi free worldwide (NASA JPL DE421 • 195 countries • Qibla).';
    final btnLabel = nextLabel != null && nextLabel.isNotEmpty
        ? (isFr ? 'Fermer & Ouvrir $nextLabel' : 'Close & Open $nextLabel')
        : (isFr ? 'Fermer la publicité' : 'Close Ad');

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withOpacity(0.82),
      builder: (ctx) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 318,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF141B42), Color(0xFF0A0F28)],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.75), width: 1.5),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.75), blurRadius: 28)],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD56B),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'AD • AdMob',
                        style: TextStyle(color: Color(0xFF07091C), fontSize: 10, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.of(ctx).pop(),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.campaign_rounded, color: Color(0xFFFFD56B), size: 38),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2BE39B),
                      foregroundColor: const Color(0xFF07091C),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                    label: Text(
                      btnLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    onContinue();
  }
}

class WeerWiAdBanner extends StatelessWidget {
  final String lang;
  const WeerWiAdBanner({super.key, this.lang = 'fr'});

  @override
  Widget build(BuildContext context) {
    if (AdMobService.adsDisabled) return const SizedBox.shrink();
    final label = switch (lang) {
      'fr' => 'Espace publicitaire AdMob • Actif sur Android & iOS',
      'ar' => 'مساحة إعلانات AdMob • نشطة على Android و iOS',
      'es' => 'Espacio publicitario AdMob • Activo en Android e iOS',
      'pt' => 'Espaço publicitário AdMob • Ativo no Android e iOS',
      'de' => 'AdMob-Werbefläche • Aktiv auf Android & iOS',
      'it' => 'Spazio pubblicitario AdMob • Attivo su Android e iOS',
      'tr' => 'AdMob Reklam Alanı • Android ve iOS’ta aktif',
      'id' => 'Ruang Iklan AdMob • Aktif di Android & iOS',
      'ru' => 'Рекламный блок AdMob • Активен на Android и iOS',
      'zh' => 'AdMob 广告位 • Android 与 iOS 原生已激活',
      'ja' => 'AdMob 広告枠 • Android / iOS で稼働',
      'ko' => 'AdMob 광고 영역 • Android 및 iOS 활성화',
      _ => 'AdMob Ad Slot • Live on Android & iOS',
    };
    return Container(
      width: double.infinity,
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F28),
        border: Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: const Color(0xFFFFD56B).withOpacity(0.18),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.65), width: 0.8),
            ),
            child: const Text(
              'AD',
              style: TextStyle(color: Color(0xFFFFD56B), fontSize: 8.5, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Encart publicitaire AdMob intégré dans le flux des écrans (Ce soir, Calendrier, Ramadan, Régions).
class WeerWiInlineAdCard extends StatelessWidget {
  final String lang;
  final String placementTag;
  const WeerWiInlineAdCard({super.key, this.lang = 'fr', this.placementTag = 'feed'});

  @override
  Widget build(BuildContext context) {
    if (AdMobService.adsDisabled) return const SizedBox.shrink();
    final title = switch (lang) {
      'fr' => 'Annonce sponsorisée • Google AdMob',
      'ar' => 'إعلان ممول • Google AdMob',
      'es' => 'Anuncio patrocinado • Google AdMob',
      'pt' => 'Anúncio patrocinado • Google AdMob',
      'de' => 'Gesponserte Anzeige • Google AdMob',
      'it' => 'Annuncio sponsorizzato • Google AdMob',
      'tr' => 'Sponsorlu Reklam • Google AdMob',
      'id' => 'Iklan Bersponsor • Google AdMob',
      'ru' => 'Реклама • Google AdMob',
      'zh' => '赞助广告 • Google AdMob',
      'ja' => 'スポンサー広告 • Google AdMob',
      'ko' => '스폰서 광고 • Google AdMob',
      _ => 'Sponsored Ad • Google AdMob',
    };
    final sub = lang == 'fr'
        ? 'Format Large Banner (320×100) — actif automatiquement sur Play Store & App Store'
        : 'Large Banner (320×100) — live automatically on Play Store & App Store';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF101638).withOpacity(0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.28)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFFFD56B).withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.45)),
            ),
            child: const Icon(Icons.campaign_rounded, color: Color(0xFFFFD56B), size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD56B).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'AD',
                        style: TextStyle(color: Color(0xFFFFD56B), fontSize: 8.5, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 9.8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
