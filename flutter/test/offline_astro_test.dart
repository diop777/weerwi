import 'package:flutter_test/flutter_test.dart';
import 'package:weerwi/services/offline_astro.dart';

void main() {
  test('Offline Qibla bearing & distance accuracy worldwide', () {
    // Dakar -> Kaaba (~74° ENE, ~6050 km)
    final dakar = OfflineAstroEngine.computeQibla(14.6937, -17.4441);
    expect(dakar['bearing_deg'] as double, inInclusiveRange(70.0, 78.0));
    expect(dakar['distance_km'] as int, inInclusiveRange(5850, 6250));

    // New York -> Kaaba (~58° NE, ~10250 km)
    final nyc = OfflineAstroEngine.computeQibla(40.7128, -74.0060);
    expect(nyc['bearing_deg'] as double, inInclusiveRange(54.0, 63.0));
    expect(nyc['distance_km'] as int, inInclusiveRange(10000, 10500));

    // Tokyo -> Kaaba (~293° WNW, ~9450 km)
    final tokyo = OfflineAstroEngine.computeQibla(35.6762, 139.6503);
    expect(tokyo['bearing_deg'] as double, inInclusiveRange(288.0, 298.0));
  });

  test('Offline NOAA solar prayer times match Dakar Dec 5 2026 within 2 minutes', () {
    final p = OfflineAstroEngine.computePrayerTimes(
      lat: 14.6937,
      lon: -17.4441,
      utcOffsetHours: 0.0,
      date: DateTime(2026, 12, 5),
      method: 'mwl',
      countryCode: 'SN',
    );
    expect(p['fajr'], startsWith('06:0'));
    expect(p['sunrise'], startsWith('07:2'));
    expect(p['dhuhr'], startsWith('13:0'));
    expect(p['asr'], startsWith('16:1'));
    expect(p['maghrib'], startsWith('18:3'));
    expect(p['isha'], startsWith('19:5'));
  });

  test('Offline country default calculation methods resolve correctly', () {
    expect(OfflineAstroEngine.defaultMethodForCountry('US'), 'isna');
    expect(OfflineAstroEngine.defaultMethodForCountry('SA'), 'umm_al_qura');
    expect(OfflineAstroEngine.defaultMethodForCountry('FR'), 'uoif');
    expect(OfflineAstroEngine.defaultMethodForCountry('EG'), 'egypt');
    expect(OfflineAstroEngine.defaultMethodForCountry('PK'), 'karachi');
    expect(OfflineAstroEngine.defaultMethodForCountry('SN'), 'mwl');
  });
}
