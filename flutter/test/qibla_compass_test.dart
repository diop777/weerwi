import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weerwi/cosmic.dart';

double qiblaSignedDelta(double qiblaDeg, double headingDeg) =>
    ((qiblaDeg - headingDeg + 540) % 360) - 180;

void main() {
  group('Qibla Watch Compass — Geometry & Alignment', () {
    test('Senegal (Qibla 74° East): West -> turn right, SE -> turn left, 74° -> aligned', () {
      const qibla = 74.0;
      // Appareil pointé vers l'Ouest (270°) : écart +164° -> tourner à droite
      final dWest = qiblaSignedDelta(qibla, 270.0);
      expect(dWest, closeTo(164.0, 0.01));
      expect(dWest.abs() <= 6.0, isFalse);

      // Appareil pointé vers le Nord (0°) : écart +74° -> tourner à droite
      final dNorth = qiblaSignedDelta(qibla, 0.0);
      expect(dNorth, closeTo(74.0, 0.01));
      expect(dNorth.abs() <= 6.0, isFalse);

      // Appareil pointé vers le Sud-Est (130°) : écart -56° -> tourner à gauche
      final dSe = qiblaSignedDelta(qibla, 130.0);
      expect(dSe, closeTo(-56.0, 0.01));
      expect(dSe.abs() <= 6.0, isFalse);

      // Appareil aligné sur La Mecque (74° ±6°) -> verrouillage vert !
      expect(qiblaSignedDelta(qibla, 74.0).abs() <= 6.0, isTrue);
      expect(qiblaSignedDelta(qibla, 70.0).abs() <= 6.0, isTrue);
      expect(qiblaSignedDelta(qibla, 79.5).abs() <= 6.0, isTrue);
      expect(qiblaSignedDelta(qibla, 81.0).abs() <= 6.0, isFalse);
    });

    test('Wrap-around across 0°/360° North aligns seamlessly', () {
      final d = qiblaSignedDelta(358.0, 2.0);
      expect(d, closeTo(-4.0, 0.01));
      expect(d.abs() <= 6.0, isTrue);
    });

    testWidgets('All 3 Qibla painters render cleanly in West, Aligned, Sun/Moon, and Street Map modes',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: 232,
                    height: 232,
                    child: CustomPaint(
                      painter: QiblaWatchPainter(qiblaDeg: 74.0, headingDeg: 270.0),
                    ),
                  ),
                  SizedBox(
                    width: 232,
                    height: 232,
                    child: CustomPaint(
                      painter: QiblaWatchPainter(qiblaDeg: 74.0, headingDeg: 74.0),
                    ),
                  ),
                  SizedBox(
                    width: 232,
                    height: 232,
                    child: CustomPaint(
                      painter: QiblaSunMoonPainter(qiblaDeg: 74.0, refAzimuthDeg: 255.0, isSun: true),
                    ),
                  ),
                  SizedBox(
                    width: 236,
                    height: 236,
                    child: CustomPaint(
                      painter: QiblaMapOverlayPainter(qiblaDeg: 74.0),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
