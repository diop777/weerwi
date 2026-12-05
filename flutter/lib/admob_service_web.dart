import 'package:flutter/material.dart';

/// Implémentation Web (AdMob natif tourne sur Android/iOS ; sur Web, emplacement publicitaire discret prêt pour AdSense/Sponsor).
class AdMobService {
  static bool adsDisabled = false;

  static Future<void> init() async {}
  static void maybeShowInterstitial() {}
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
