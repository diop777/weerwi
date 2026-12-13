import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weerwi/i18n.dart';
import 'package:weerwi/services/adhan_player.dart';
import 'package:weerwi/widgets/legal_and_account_sheets.dart';
import 'package:weerwi/widgets/observatory_3d_screen.dart';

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

  test('ObservatoryNative3DPainter inverse spherical raycast maps center to camera (lat, lon)', () {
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
  });

  test('Muezzin Adhan catalog exposes 6 authentic Muezzin voices + chime & silent', () {
    expect(kWeerWiMuezzins.length, 8);
    expect(kWeerWiMuezzins.where((m) => m.isAdhanVoice).length, 6);
    expect(normalizeMuezzinId('adhan'), 'adhan_makkah');
    expect(normalizeMuezzinId('adhan_cairo'), 'adhan_cairo');
    expect(findMuezzinById('adhan_aqsa').rawResource, 'adhan_aqsa');
  });
}
