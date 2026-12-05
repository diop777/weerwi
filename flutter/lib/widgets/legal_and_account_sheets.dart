import 'package:flutter/material.dart';

import '../data.dart';
import '../services/pdf_exporter.dart';

/// Bandeau discret affiché en mode hors-ligne ou en cas de coupure réseau avec bouton « Réessayer ».
class WeerWiOfflineBanner extends StatelessWidget {
  final String lang;
  final VoidCallback onRetry;
  final String? customMessage;

  const WeerWiOfflineBanner({
    super.key,
    required this.lang,
    required this.onRetry,
    this.customMessage,
  });

  @override
  Widget build(BuildContext context) {
    final isFr = lang == 'fr';
    final msg = customMessage ??
        (isFr
            ? 'Mode hors-ligne : horaires de prière et Qibla calculés localement.'
            : 'Offline mode: prayer times and Qibla computed locally.');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFF1F274F).withOpacity(0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Color(0xFFFFD56B), size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              msg,
              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.3),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFFFFD56B).withOpacity(0.18),
              foregroundColor: const Color(0xFFFFD56B),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: onRetry,
            child: Text(
              isFr ? 'Réessayer' : 'Retry',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// Affiche la Politique de Confidentialité ou les Conditions d'Utilisation (conformité App Store & Play Store).
Future<void> showWeerWiLegalSheet(
  BuildContext context, {
  required String lang,
  required bool isPrivacy,
}) async {
  final isFr = lang == 'fr';
  final title = isPrivacy
      ? (isFr ? 'Politique de Confidentialité' : 'Privacy Policy')
      : (isFr ? 'Conditions d’Utilisation' : 'Terms of Service');
  final url = isPrivacy ? Api.privacyUrl(lang) : Api.termsUrl(lang);

  final sections = isPrivacy
      ? (isFr
          ? const [
              ('1. Position GPS',
                  'Utilisée uniquement pour calculer vos éphémérides NASA JPL DE421, vos horaires de prière, la direction de la Qibla, les repères de votre quartier et la météo locale. Vos coordonnées ne sont jamais vendues.'),
              ('2. Compte facultatif',
                  'Vous pouvez utiliser WeerWi sans compte. Si vous créez un compte, seuls votre identifiant, nom et préférences d’alertes sont stockés.'),
              ('3. Publicité & Consentement RGPD (AdMob / UMP)',
                  'La version gratuite affiche des annonces Google AdMob. Dans l’EEE, au Royaume-Uni et en Suisse, votre consentement est recueilli via Google UMP et modifiable à tout moment.'),
              ('4. Suppression définitive du compte',
                  'Vous pouvez supprimer définitivement votre compte et toutes vos données d’abonnement à tout moment depuis votre profil.'),
            ]
          : const [
              ('1. GPS Location',
                  'Used exclusively to calculate NASA JPL DE421 lunar ephemeris, prayer times, Qibla direction, neighborhood landmarks, and local weather. Your GPS coordinates are never sold.'),
              ('2. Optional Account',
                  'You can use WeerWi without an account. If you register, only your identifier, name, and notification settings are stored.'),
              ('3. Advertising & GDPR Consent (AdMob / UMP)',
                  'The free version displays Google AdMob ads. In the EEA, UK, and Switzerland, consent is collected via Google UMP and can be changed anytime.'),
              ('4. Permanent Account Deletion',
                  'You can permanently delete your account and all associated data anytime directly from your profile.'),
            ])
      : (isFr
          ? const [
              ('1. Vocation scientifique',
                  'WeerWi calcule la visibilité du croissant lunaire (NASA JPL DE421, Yallop 1997, Odeh 2004), les horaires solaires NOAA et la météo mondiale.'),
              ('2. Annonces officielles',
                  'Les calculs astronomiques sont un outil scientifique. Le début officiel des mois lunaires (Ramadan, Aïd) relève des commissions religieuses de chaque pays.'),
              ('3. Signalements communautaires',
                  'Chaque observation déclarée est confrontée automatiquement aux lois de la mécanique céleste.'),
            ]
          : const [
              ('1. Scientific Purpose',
                  'WeerWi computes lunar crescent visibility (NASA JPL DE421, Yallop 1997, Odeh 2004), NOAA solar prayer times, and live weather worldwide.'),
              ('2. Official Religious Announcements',
                  'Astronomical data is a scientific guide. Official starts of Islamic months remain under each country’s religious authorities.'),
              ('3. Community Sightings',
                  'Submitted sightings are automatically cross-checked against celestial mechanics.'),
            ]);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0C1230),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  isPrivacy ? Icons.privacy_tip_rounded : Icons.gavel_rounded,
                  color: const Color(0xFFFFD56B),
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
            const Divider(color: Colors.white12),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                children: [
                  for (final s in sections) ...[
                    const SizedBox(height: 10),
                    Text(
                      s.$1,
                      style: const TextStyle(color: Color(0xFFFFD56B), fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.$2,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.48),
                    ),
                  ],
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF5CE1E6),
                      side: BorderSide(color: const Color(0xFF5CE1E6).withOpacity(0.45)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => WeerWiPdfExporter.openExternalUrl(url),
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    label: Text(isFr ? 'Ouvrir la version web complète' : 'Open full web page'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Boîte de dialogue de suppression définitive du compte (exigence stricte Apple App Store & Google Play).
Future<void> showWeerWiDeleteAccountDialog(
  BuildContext context, {
  required String lang,
  required String contact,
  required Future<void> Function() onDeleted,
}) async {
  final isFr = lang == 'fr';
  bool deleting = false;
  String? errorMsg;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        backgroundColor: const Color(0xFF101536),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: const Color(0xFFFF6B6B).withOpacity(0.45)),
        ),
        title: Row(
          children: [
            const Icon(Icons.delete_forever_rounded, color: Color(0xFFFF6B6B)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isFr ? 'Supprimer mon compte' : 'Delete My Account',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isFr
                  ? 'Cette action supprimera définitivement votre compte ($contact), vos abonnements aux alertes et vos données associées de nos serveurs. Cette opération est irréversible.'
                  : 'This will permanently erase your account ($contact), alert subscriptions, and associated data from our servers. This action cannot be undone.',
              style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
            ),
            if (errorMsg != null) ...[
              const SizedBox(height: 10),
              Text(errorMsg!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: deleting ? null : () => Navigator.of(ctx).pop(),
            child: Text(isFr ? 'Annuler' : 'Cancel', style: const TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD93848),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: deleting
                ? null
                : () async {
                    setLocal(() {
                      deleting = true;
                      errorMsg = null;
                    });
                    try {
                      if (contact.isNotEmpty) {
                        await Api.deleteAccount(contact);
                      }
                      await LocalCache.clearSession();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      await onDeleted();
                    } catch (e) {
                      setLocal(() {
                        deleting = false;
                        errorMsg = isFr
                            ? 'Erreur réseau : impossible de contacter le serveur. Réessayez.'
                            : 'Network error: unable to reach server. Please retry.';
                      });
                    }
                  },
            child: deleting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    isFr ? 'Supprimer définitivement' : 'Delete Permanently',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ],
      ),
    ),
  );
}
