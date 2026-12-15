import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weerwi/i18n.dart';
import 'package:weerwi/services/adhan_player.dart';
import 'package:weerwi/services/pro_billing_service.dart';
import 'package:weerwi/widgets/legal_and_account_sheets.dart';
import 'package:weerwi/widgets/observatory_3d_screen.dart';
import 'package:weerwi/widgets/observatory_country_and_sky.dart';
import 'package:weerwi/widgets/smart_alerts_and_pro.dart';

void main() {
  test('RTL language detection covers Arabic and Urdu', () {
    expect(isRtlLang('ar'), isTrue);
    expect(isRtlLang('ur'), isTrue);
    expect(isRtlLang('fr'), isFalse);
    expect(isRtlLang('en'), isFalse);
  });

  testWidgets('WeerWiOfflineBanner renders Retry button and fires callback', (tester) async {
    int retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeerWiOfflineBanner(
            lang: 'fr',
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    expect(find.textContaining('Mode hors-ligne'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    expect(retries, 1);
  });

  test('ObservatoryNative3DPainter inverse spherical & planisphere raycasts map accurately', () {
    const size = Size(360, 356);
    const centerTap = Offset(180, 356 * 0.50);
    final hit = ObservatoryNative3DPainter.hitTestLatLon(
      tapLocal: centerTap,
      size: size,
      yaw: -17.44 * 3.1415926535 / 180.0,
      pitch: 14.69 * 3.1415926535 / 180.0,
      zoom: 1.0,
      viewMode: 'globe',
    );
    expect(hit, isNotNull);
    expect(hit!.$1, closeTo(14.69, 0.5));
    expect(hit.$2, closeTo(-17.44, 0.5));

    final planHit = ObservatoryNative3DPainter.hitTestLatLon(
      tapLocal: const Offset(180, 356 * 0.58),
      size: size,
      yaw: 0.0,
      pitch: 0.62,
      zoom: 1.0,
      viewMode: 'planisphere',
    );
    expect(planHit, isNotNull);
    expect(planHit!.$1, closeTo(0.0, 0.2));
    expect(planHit.$2, closeTo(0.0, 0.2));
  });

  testWidgets('ObservatoryLocalHorizonSkyCard displays exact-hour Moon presence status', (tester) async {
    double? scrubbedUtc;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ObservatoryLocalHorizonSkyCard(
              lang: 'fr',
              criterion: 'odeh',
              localityName: 'Dakar Plateau',
              countryName: 'Sénégal',
              flag: '🇸🇳',
              utcOffset: 0.0,
              simUtc: DateTime.utc(2027, 2, 7, 19, 10),
              selectedLocation: const {
                'sunset': '19:05',
                'best_time': '19:22',
                'moonset': '20:04',
                'odeh_code': 'A',
                'age_hours': 28.4,
                'sky_day_track': [
                  {'u': 1140, 'hm': '19:00', 'sa': -0.8, 'saz': 255.0, 'ma': 11.4, 'maz': 252.0, 'tilt': -86.0},
                  {'u': 1170, 'hm': '19:30', 'sa': -7.6, 'saz': 257.0, 'ma': 4.8, 'maz': 254.0, 'tilt': -87.0},
                ],
              },
              celestial3d: const {'illumination_pct': 4.2, 'lunar_age_hours': 28.4},
              onScrubUtcMinutes: (v) => scrubbedUtc = v,
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('Dakar Plateau'), findsWidgets);
    expect(find.textContaining('Visible à l’œil nu'), findsOneWidget);
    await tester.tap(find.textContaining('Heure optimale Hilal'));
    expect(scrubbedUtc, isNotNull);
  });

  test('Muezzin Adhan catalog exposes 6 authentic Muezzin voices + chime & silent', () {
    expect(kWeerWiMuezzins.length, 8);
    expect(kWeerWiMuezzins.where((m) => m.isAdhanVoice).length, 6);
    expect(normalizeMuezzinId('adhan'), 'adhan_makkah');
    expect(normalizeMuezzinId('adhan_cairo'), 'adhan_cairo');
    expect(findMuezzinById('adhan_aqsa').rawResource, 'adhan_aqsa');
  });

  test('WeerWiProBillingService activates and deactivates Pro entitlement reactively', () async {
    await WeerWiProBillingService.deactivate();
    expect(WeerWiProBillingService.isPro, isFalse);
    await WeerWiProBillingService.activatePlan(WeerWiProBillingService.skuYearly);
    expect(WeerWiProBillingService.isPro, isTrue);
    expect(WeerWiProBillingService.activePlan, WeerWiProBillingService.skuYearly);
    await WeerWiProBillingService.deactivate();
    expect(WeerWiProBillingService.isPro, isFalse);
  });

  testWidgets('Full-screen WeerWi Pro launch offer shows monthly & yearly plans and dismisses cleanly', (tester) async {
    int closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeerWiProPaywallModal(
            lang: 'fr',
            isLaunchOffer: true,
            onClose: () => closed++,
            onProChanged: () {},
          ),
        ),
      ),
    );
    expect(find.text('Passez à WeerWi Pro'), findsOneWidget);
    expect(find.text('Offre Annuelle'), findsOneWidget);
    expect(find.text('Offre Mensuelle'), findsOneWidget);
    expect(find.text('7 900 FCFA / an'), findsOneWidget);
    expect(find.text('990 FCFA / mois'), findsOneWidget);
    await tester.tap(find.byKey(const Key('weerwi_pro_close_btn')));
    await tester.pump();
    expect(closed, 1);
  });
}
