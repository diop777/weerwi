import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../admob_service.dart';
import '../cosmic.dart';
import '../i18n.dart';
import '../services/pro_billing_service.dart';

/// Générateur de messages viraux propres pour le partage WhatsApp / Réseaux en 1 clic.
class WeerWiViralShare {
  static Future<void> shareLunarMonthGuide(Map<String, dynamic> g, {required String lang}) async {
    final isFr = lang == 'fr';
    final mName = (g['hijri_month_name'] as String?) ?? '';
    final hy = g['hijri_year'] ?? '';
    final rank = (g['rank_badge'] as String?) ?? '';
    final hadith = (g['hadith_text'] as String?) ?? '';
    final src = (g['hadith_source'] as String?) ?? '';
    final whites = ((g['white_days'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final wStr = whites.map((w) => '${w['hijri_day']}e j (${w['label']})').join(' • ');

    final msg = isFr
        ? '🌙 *Mois de $mName $hy H — WeerWi*\n'
            '✨ $rank\n\n'
            '📜 $hadith\n— $src\n\n'
            '${wStr.isNotEmpty ? '🌕 *3 Jours Blancs* : $wStr\n\n' : ''}'
            '📲 Découvre les horaires exacts, la Qibla et l’Observatoire 3D sur *WeerWi* !'
        : '🌙 *Month of $mName $hy AH — WeerWi*\n'
            '✨ $rank\n\n'
            '📜 $hadith\n— $src\n\n'
            '${wStr.isNotEmpty ? '🌕 *3 White Days*: $wStr\n\n' : ''}'
            '📲 Get exact prayer times, Qibla & 3D Moon Observatory on *WeerWi*!';
    await Share.share(msg);
  }

  static Future<void> shareHilalPhoto(Map<String, dynamic> rec, {required String lang}) async {
    final isFr = lang == 'fr';
    final city = (rec['city'] as String?) ?? '';
    final cc = (rec['country_code'] as String?) ?? '';
    final date = (rec['date_iso'] as String?) ?? '';
    final zoom = (rec['zoom_level'] as num?)?.toDouble() ?? 10.0;
    final conf = (rec['ai_confidence'] as num?)?.toInt() ?? 88;
    final msg = isFr
        ? '📸 *Croissant lunaire (Hilal) photographié en direct à $city ($cc) !*\n'
            '📅 $date • Zoom ${zoom.toStringAsFixed(0)}× • Vérifié IA ($conf %) & NASA DE421\n\n'
            '📲 Voir la capture vérifiée sur *WeerWi* !'
        : '📸 *Lunar crescent (Hilal) photographed live in $city ($cc)!*\n'
            '📅 $date • ${zoom.toStringAsFixed(0)}× Zoom • AI ($conf%) & NASA DE421 Verified\n\n'
            '📲 View the verified sighting on *WeerWi*!';
    await Share.share(msg);
  }
}

/// Barre compacte d'accès rapide aux 4 alertes automatiques (Joumou'a, Éclipse, Suhoor/Iftar, Fenêtre Hilal).
class WeerWiSmartAlertChipsBar extends StatelessWidget {
  final Map<String, dynamic> smartAlerts;
  final String lang;
  final void Function(String alertKind) onSelectAlert;

  const WeerWiSmartAlertChipsBar({
    super.key,
    required this.smartAlerts,
    required this.lang,
    required this.onSelectAlert,
  });

  String _tr(String fr, String en) => translateUi(lang, fr, en);

  @override
  Widget build(BuildContext context) {
    final friday = (smartAlerts['friday'] as Map<String, dynamic>?) ?? const {};
    final eclipse = (smartAlerts['eclipse'] as Map<String, dynamic>?) ?? const {};
    final ram = (smartAlerts['ramadan_suhoor_iftar'] as Map<String, dynamic>?) ?? const {};
    final hilalW = (smartAlerts['hilal_window'] as Map<String, dynamic>?) ?? const {};

    final chips = <(String, String, Color)>[
      ('friday', '🕌 ${_tr('Joumou’a', 'Jumu’ah')}', friday['is_active_today'] == true ? kGold : kGreen),
      if (ram['is_ramadan_now'] == true)
        ('ramadan_suhoor_iftar', '🍽️ ${_tr('Suhoor & Iftar', 'Suhoor & Iftar')}', kGold),
      if (eclipse['available'] == true)
        (
          'eclipse',
          '🌘 ${_tr('Éclipse', 'Eclipse')} (J-${eclipse['days_until'] ?? ''})',
          kCyan,
        ),
      if (hilalW['is_active_today'] == true)
        ('hilal_window', '🔭 ${_tr('Ciel Ouest', 'West Sky')} ${hilalW['sunset'] ?? ''}', kOrange),
      if (ram['is_ramadan_now'] != true)
        ('ramadan_suhoor_iftar', '🍽️ ${_tr('Doua Iftar', 'Iftar Dua')}', Colors.white70),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < chips.length; i++)
            Padding(
              padding: EdgeInsets.only(right: i == chips.length - 1 ? 0 : 7),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onSelectAlert(chips[i].$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
                  decoration: BoxDecoration(
                    color: chips[i].$3.withOpacity(0.13),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: chips[i].$3.withOpacity(0.45)),
                  ),
                  child: Text(
                    chips[i].$2,
                    style: TextStyle(color: chips[i].$3, fontSize: 10.8, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Fiche complète pour Joumou'a, Éclipse (Salat al-Kousouf), Suhoor/Iftar Ramadan ou Fenêtre Hilal + Partage WhatsApp.
class WeerWiSmartAlertDetailModal extends StatelessWidget {
  final String alertKind;
  final Map<String, dynamic> smartAlerts;
  final String cityName;
  final String lang;
  final VoidCallback onClose;
  final VoidCallback? onOpenTelescope;

  const WeerWiSmartAlertDetailModal({
    super.key,
    required this.alertKind,
    required this.smartAlerts,
    required this.cityName,
    required this.lang,
    required this.onClose,
    this.onOpenTelescope,
  });

  String _tr(String fr, String en) => translateUi(lang, fr, en);

  @override
  Widget build(BuildContext context) {
    final isFr = lang == 'fr';
    final friday = (smartAlerts['friday'] as Map<String, dynamic>?) ?? const {};
    final eclipse = (smartAlerts['eclipse'] as Map<String, dynamic>?) ?? const {};
    final ram = (smartAlerts['ramadan_suhoor_iftar'] as Map<String, dynamic>?) ?? const {};
    final hilalW = (smartAlerts['hilal_window'] as Map<String, dynamic>?) ?? const {};

    String headerTitle;
    String headerSub;
    String shareText;
    Color accent;
    List<Widget> sections;

    if (alertKind == 'eclipse') {
      accent = kCyan;
      headerTitle = (eclipse['title'] as String?) ?? _tr('Alerte Éclipse', 'Eclipse Alert');
      headerSub = '${eclipse['date_label'] ?? ''} • ${eclipse['local_time'] ?? ''} ($cityName)';
      shareText = isFr
          ? '🌘 *$headerTitle* ($headerSub)\n${eclipse['prayer_name'] ?? ''}\n\n${eclipse['hadith'] ?? ''}\n\n📲 Alerte astronomique NASA DE421 sur *WeerWi* !'
          : '🌘 *$headerTitle* ($headerSub)\n${eclipse['prayer_name'] ?? ''}\n\n${eclipse['hadith'] ?? ''}\n\n📲 NASA DE421 eclipse alert on *WeerWi*!';
      sections = [
        _box(
          accent,
          '🕌 ${(eclipse['prayer_name'] as String?) ?? 'Salat al-Kousouf'}',
          eclipse['visible_locally'] == true
              ? _tr(
                  'Cette éclipse sera visible depuis votre zone géographique ($cityName). La Sunna recommande d’accomplir la prière de l’éclipse (Salat al-Kousouf / Khousouf), d’invoquer Allah et de faire l’aumône.',
                  'This eclipse will be visible from your region ($cityName). The Sunnah recommends performing Eclipse Prayer (Salat al-Kusuf/Khusuf), making Dua, and giving charity.',
                )
              : _tr(
                  'Prochaine éclipse majeure calculée par NASA DE421 dans ${eclipse['days_until'] ?? ''} jour(s).',
                  'Next major NASA DE421 eclipse in ${eclipse['days_until'] ?? ''} day(s).',
                ),
        ),
        const SizedBox(height: 10),
        _box(kGold, '📜 ${_tr('HADITH AUTHENTIQUE', 'AUTHENTIC HADITH')}', (eclipse['hadith'] as String?) ?? '', italic: true),
      ];
    } else if (alertKind == 'ramadan_suhoor_iftar') {
      accent = kGold;
      headerTitle = _tr('Suhoor & Iftar • Ramadan', 'Suhoor & Iftar • Ramadan');
      headerSub = '$cityName • Fajr ${ram['fajr'] ?? '--:--'} · Maghrib ${ram['maghrib'] ?? '--:--'}';
      shareText = isFr
          ? '🌙 *Suhoor & Iftar à $cityName (WeerWi)*\n🍽️ Fin Suhoor (Fajr) : ${ram['fajr']}\n🌅 Rupture Iftar (Maghrib) : ${ram['maghrib']}\n\n🤲 Doua de l’Iftar :\n${ram['iftar_dua_ar']}\n${ram['iftar_dua_meaning']}'
          : '🌙 *Suhoor & Iftar in $cityName (WeerWi)*\n🍽️ Suhoor ends (Fajr): ${ram['fajr']}\n🌅 Iftar (Maghrib): ${ram['maghrib']}\n\n🤲 Iftar Dua:\n${ram['iftar_dua_ar']}\n${ram['iftar_dua_meaning']}';
      sections = [
        _box(
          kGold,
          '🤲 ${_tr('DOUA AUTHENTIQUE DE RUPTURE (IFTAR)', 'AUTHENTIC IFTAR DUA')}',
          '${ram['iftar_dua_ar'] ?? ''}\n\n${ram['iftar_dua_translit'] ?? ''}\n\n${ram['iftar_dua_meaning'] ?? ''}',
        ),
        const SizedBox(height: 10),
        _box(kGreen, '🔔 ${_tr('RAPPELS AUTOMATIQUES RAMADAN', 'AUTOMATIC RAMADAN REMINDERS')}', (ram['short_body'] as String?) ?? ''),
      ];
    } else if (alertKind == 'hilal_window') {
      accent = kOrange;
      headerTitle = _tr('Fenêtre Ciel Ouest • Hilal', 'Western Sky Window • Hilal');
      headerSub = '$cityName • ${_tr('Coucher Soleil', 'Sunset')} ${hilalW['sunset'] ?? '--:--'}';
      shareText = (hilalW['short_title'] as String? ?? '') + '\n' + (hilalW['short_body'] as String? ?? '') + '\n📲 WeerWi';
      sections = [
        _box(accent, '🔭 ${_tr('REPÈRE D’OBSERVATION', 'SIGHTING CUE')}', (hilalW['short_body'] as String?) ?? ''),
        if (onOpenTelescope != null) ...[
          const SizedBox(height: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: kGold,
              foregroundColor: kInk,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () {
              onClose();
              onOpenTelescope!();
            },
            icon: const Icon(Icons.camera_enhance_rounded, size: 18),
            label: Text(
              _tr('Ouvrir la Caméra Télescope Hilal', 'Open Hilal Telescope Camera'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ];
    } else {
      accent = kGreen;
      headerTitle = _tr('Vendredi Béni (Joumou’a)', 'Blessed Friday (Jumu’ah)');
      headerSub = '${friday['next_date_label'] ?? ''} • ${_tr('Rappel automatique 08:30', 'Auto reminder 08:30')}';
      final items = ((friday['checklist'] as List?) ?? const []).cast<String>();
      shareText = isFr
          ? '🕌 *Vendredi Béni (Joumou’a) — WeerWi*\n\n📜 ${friday['hadith_text'] ?? ''}\n\n✅ *Sunnas du Vendredi* :\n${items.map((e) => '• $e').join('\n')}\n\n📲 Partagé depuis *WeerWi*'
          : '🕌 *Blessed Friday (Jumu’ah) — WeerWi*\n\n📜 ${friday['hadith_text'] ?? ''}\n\n✅ *Friday Sunnahs*:\n${items.map((e) => '• $e').join('\n')}\n\n📲 Shared via *WeerWi*';
      sections = [
        _box(kGold, '📜 ${_tr('PAROLE DU PROPHÈTE ﷺ', 'PROPHETIC HADITH ﷺ')}', (friday['hadith_text'] as String?) ?? '', italic: true),
        const SizedBox(height: 10),
        _box(kGreen, '✅ ${_tr('SUNNAS DU VENDREDI', 'FRIDAY SUNNAHS')}', items.map((e) => '• $e').join('\n\n')),
      ];
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 24, 12, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF131B45), Color(0xFF070B20)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withOpacity(0.55), width: 1.3),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.8), blurRadius: 28)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(headerTitle, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 2),
                      Text(headerSub, style: TextStyle(color: accent, fontSize: 10.8, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _tr('Partager sur WhatsApp', 'Share on WhatsApp'),
                  onPressed: () => Share.share(shareText),
                  icon: const Icon(Icons.share_rounded, color: kGold, size: 20),
                ),
                IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded, color: Colors.white70)),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...sections,
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: const Color(0xFF06150E),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => Share.share(shareText),
                    icon: const Icon(Icons.share_rounded, size: 17),
                    label: Text(
                      _tr('Partager sur WhatsApp / Réseaux', 'Share on WhatsApp / Social'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(height: 10),
                  WeerWiInlineAdCard(lang: lang, placementTag: 'smart_alert_detail'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(Color col, String title, String body, {bool italic = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: col.withOpacity(0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: col.withOpacity(0.42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: col, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.4)),
          const SizedBox(height: 6),
          Text(
            body,
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              height: 1.42,
            ),
          ),
        ],
      ),
    );
  }
}

/// Page plein écran moderne WeerWi Pro (affichée au lancement pour les utilisateurs gratuits
/// et depuis les boutons Pro de l'application — prête pour Google Play Billing & Apple StoreKit).
class WeerWiProPaywallModal extends StatefulWidget {
  final String lang;
  final VoidCallback onClose;
  final VoidCallback onProChanged;
  final VoidCallback? onOpenLegal;
  final bool isLaunchOffer;

  const WeerWiProPaywallModal({
    super.key,
    required this.lang,
    required this.onClose,
    required this.onProChanged,
    this.onOpenLegal,
    this.isLaunchOffer = false,
  });

  @override
  State<WeerWiProPaywallModal> createState() => _WeerWiProPaywallModalState();
}

class _WeerWiProPaywallModalState extends State<WeerWiProPaywallModal> {
  String _selectedSku = WeerWiProBillingService.skuYearly;
  bool _busy = false;

  String _tr(String fr, String en) => translateUi(widget.lang, fr, en);

  Future<void> _activate() async {
    setState(() => _busy = true);
    await WeerWiProBillingService.activatePlan(_selectedSku);
    AdMobService.adsDisabled = true;
    widget.onProChanged();
    if (mounted) {
      setState(() => _busy = false);
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPro = WeerWiProBillingService.isPro;
    final isYearly = _selectedSku == WeerWiProBillingService.skuYearly;
    final ctaLabel = isPro
        ? _tr('WeerWi Pro déjà actif ✓', 'WeerWi Pro Active ✓')
        : isYearly
            ? _tr('Activer WeerWi Pro — 7 900 FCFA / an', 'Activate WeerWi Pro — \$14.99 / yr')
            : _tr('Activer WeerWi Pro — 990 FCFA / mois', 'Activate WeerWi Pro — \$1.99 / mo');

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF171C4D), Color(0xFF0A0E2B), Color(0xFF050716)],
          stops: [0.0, 0.48, 1.0],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Barre supérieure : badge Pro + bouton Fermer (×) très visible
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: kGold.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: kGold.withOpacity(0.55)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.workspace_premium_rounded, color: kGold, size: 15),
                        SizedBox(width: 5),
                        Text(
                          'WEERWI PRO',
                          style: TextStyle(
                            color: kGold,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: Colors.white.withOpacity(0.12),
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const Key('weerwi_pro_close_btn'),
                      customBorder: const CircleBorder(),
                      onTap: widget.onClose,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.close_rounded,
                          color: Colors.white.withOpacity(0.9),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Contenu principal plein écran scrollable
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Emblème doré + titre accrocheur
                        Center(
                          child: Container(
                            width: 74,
                            height: 74,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  kGold.withOpacity(0.40),
                                  kGold.withOpacity(0.12),
                                  Colors.transparent,
                                ],
                              ),
                              border: Border.all(color: kGold.withOpacity(0.75), width: 1.8),
                              boxShadow: [
                                BoxShadow(color: kGold.withOpacity(0.28), blurRadius: 24, spreadRadius: 2),
                              ],
                            ),
                            child: const Center(
                              child: Text('🌙', style: TextStyle(fontSize: 34)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _tr('Passez à WeerWi Pro', 'Upgrade to WeerWi Pro'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _tr(
                            'Profitez de WeerWi sans aucune publicité et débloquez toute la puissance astronomique.',
                            'Enjoy WeerWi completely ad-free and unlock the full astronomical experience.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 18),
                        // Liste des avantages premium
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white.withOpacity(0.12)),
                          ),
                          child: Column(
                            children: [
                              _perk(
                                '🚫',
                                _tr('100 % sans publicité', '100% Ad-Free'),
                                _tr('Supprime bannières, encarts et pubs plein écran', 'Removes all banners, cards & interstitial ads'),
                              ),
                              _perk(
                                '🔭',
                                _tr('Caméra Télescope Hilal 30× toute l’année', '30× Hilal Telescope Camera Year-Round'),
                                _tr('Capturez et vérifiez le croissant chaque mois', 'Capture & verify the lunar crescent every month'),
                              ),
                              _perk(
                                '📄',
                                _tr('Cache hors-ligne 30 jours & PDF illimités', '30-Day Offline Cache & Unlimited PDFs'),
                                _tr('Horaires de prière accessibles même sans Internet', 'Prayer times available even without Internet'),
                              ),
                              _perk(
                                '✨',
                                _tr('Observatoire 3D & Alertes prioritaires', '3D Observatory & Priority Alerts'),
                                _tr('Ramadan, Éclipses, Jours Blancs et Qibla HD', 'Ramadan, Eclipses, White Days & HD Qibla'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Sélecteur d'offres Annuel & Mensuel
                        Text(
                          _tr('CHOISISSEZ VOTRE FORMULE', 'CHOOSE YOUR PLAN'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: kGold.withOpacity(0.9),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _planTile(
                          sku: WeerWiProBillingService.skuYearly,
                          title: _tr('Offre Annuelle', 'Yearly Plan'),
                          price: _tr('7 900 FCFA / an', '\$14.99 / yr'),
                          sub: _tr('Soit ~658 FCFA / mois • Économisez 33 %', 'Only \$1.25 / mo • Save 33%'),
                          badge: _tr('MEILLEURE OFFRE −33 %', 'BEST VALUE −33%'),
                        ),
                        const SizedBox(height: 10),
                        _planTile(
                          sku: WeerWiProBillingService.skuMonthly,
                          title: _tr('Offre Mensuelle', 'Monthly Plan'),
                          price: _tr('990 FCFA / mois', '\$1.99 / mo'),
                          sub: _tr('Flexible • Annulable à tout moment', 'Flexible • Cancel anytime'),
                        ),
                        const SizedBox(height: 16),
                        // Bouton principal d'activation
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: kGold.withOpacity(0.32),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            key: const Key('weerwi_pro_activate_btn'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kGold,
                              foregroundColor: kInk,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              elevation: 0,
                            ),
                            onPressed: _busy ? null : _activate,
                            child: Text(
                              ctaLabel,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Bouton secondaire clair pour fermer et entrer dans l'application
                        TextButton(
                          key: const Key('weerwi_pro_continue_free_btn'),
                          onPressed: widget.onClose,
                          child: Text(
                            widget.isLaunchOffer
                                ? _tr('Continuer gratuitement (avec publicités)', 'Continue for Free (with ads)')
                                : _tr('Plus tard', 'Maybe Later'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Restaurer les achats / Revenir en mode gratuit
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          children: [
                            TextButton(
                              onPressed: () async {
                                final ok = await WeerWiProBillingService.restorePurchases();
                                AdMobService.adsDisabled = ok;
                                widget.onProChanged();
                                if (mounted && ok) widget.onClose();
                              },
                              child: Text(
                                _tr('Restaurer les achats', 'Restore Purchases'),
                                style: const TextStyle(color: kCyan, fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (isPro)
                              TextButton(
                                onPressed: () async {
                                  await WeerWiProBillingService.deactivate();
                                  AdMobService.adsDisabled = false;
                                  widget.onProChanged();
                                  if (mounted) widget.onClose();
                                },
                                child: Text(
                                  _tr('Revenir en mode gratuit', 'Switch to Free Mode'),
                                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _tr(
                            'Abonnement renouvelé automatiquement sauf annulation au moins 24 h avant la fin de la période en cours dans les réglages de votre compte App Store / Google Play.',
                            'Subscription auto-renews unless canceled at least 24 hours before the end of the current period in your App Store / Google Play account settings.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white38, fontSize: 9.5, height: 1.35),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            InkWell(
                              onTap: widget.onOpenLegal,
                              child: Text(
                                _tr('Politique de confidentialité', 'Privacy Policy'),
                                style: const TextStyle(
                                  color: kCyan,
                                  fontSize: 10.5,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            const Text('•', style: TextStyle(color: Colors.white38, fontSize: 10)),
                            InkWell(
                              onTap: widget.onOpenLegal,
                              child: Text(
                                _tr('Conditions (EULA)', 'Terms of Use (EULA)'),
                                style: const TextStyle(
                                  color: kCyan,
                                  fontSize: 10.5,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _perk(String icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: kGold.withOpacity(0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(child: Text(icon, style: const TextStyle(fontSize: 15))),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 1.5),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white60, fontSize: 10.6, height: 1.25),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _planTile({
    required String sku,
    required String title,
    required String price,
    required String sub,
    String? badge,
  }) {
    final active = _selectedSku == sku;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => _selectedSku = sku),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: active ? kGold.withOpacity(0.16) : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? kGold : Colors.white24, width: active ? 1.8 : 1),
        ),
        child: Row(
          children: [
            Icon(
              active ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: active ? kGold : Colors.white38,
              size: 20,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: active ? kGold : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (badge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: kGold,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 8.8,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    style: const TextStyle(color: Colors.white60, fontSize: 10.6),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              price,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
