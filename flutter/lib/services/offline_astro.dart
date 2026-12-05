import 'dart:math' as math;

/// Moteur astronomique 100 % hors-ligne en Dart pur (éphémérides solaires NOAA haute précision + Qibla sphérique).
///
/// Permet à WeerWi de calculer instantanément, sans aucune connexion Internet :
/// - Les 6 horaires exacts (Fajr, Lever, Dhuhr, Asr, Maghrib, Isha) pour les 195 pays et les 6 méthodes officielles.
/// - L'azimut et la distance exacte de la Qibla vers la Kaaba (La Mecque) depuis n'importe quel point GPS.
/// - Les 7 prochains jours de prières pour programmer les alarmes natives hors-ligne.
class OfflineAstroEngine {
  static const double kaabaLat = 21.422487;
  static const double kaabaLon = 39.826206;

  static const Set<String> _isnaCountries = {'US', 'CA'};
  static const Set<String> _ummAlQuraCountries = {'SA', 'AE', 'QA', 'KW', 'BH', 'OM', 'YE', 'JO'};
  static const Set<String> _egyptCountries = {'EG', 'SD', 'LY', 'SY', 'LB', 'PS', 'IQ', 'MA', 'DZ', 'TN'};
  static const Set<String> _karachiCountries = {'PK', 'IN', 'BD', 'AF', 'NP', 'LK'};
  static const Set<String> _uoifCountries = {'FR', 'BE', 'LU', 'CH'};

  static String defaultMethodForCountry(String countryCode) {
    final cc = countryCode.trim().toUpperCase();
    if (_isnaCountries.contains(cc)) return 'isna';
    if (_ummAlQuraCountries.contains(cc)) return 'umm_al_qura';
    if (_egyptCountries.contains(cc)) return 'egypt';
    if (_karachiCountries.contains(cc)) return 'karachi';
    if (_uoifCountries.contains(cc)) return 'uoif';
    return 'mwl';
  }

  /// Calcul sphérique exact de la Qibla (degrés 0..360 depuis le Nord géographique) et distance (km).
  static Map<String, dynamic> computeQibla(double latDeg, double lonDeg) {
    final phi1 = _degToRad(latDeg);
    final phi2 = _degToRad(kaabaLat);
    final dLam = _degToRad(kaabaLon - lonDeg);

    final y = math.sin(dLam) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) - math.sin(phi1) * math.cos(phi2) * math.cos(dLam);
    final bearing = (_radToDeg(math.atan2(y, x)) + 360.0) % 360.0;

    final dPhi = phi2 - phi1;
    final a = math.pow(math.sin(dPhi / 2), 2) +
        math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dLam / 2), 2);
    final distKm = 6371.0 * 2.0 * math.atan2(math.sqrt(a), math.sqrt(math.max(0.0, 1.0 - a)));

    const dirs = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSO', 'SO', 'OSO', 'O', 'ONO', 'NO', 'NNO'];
    final idx = ((bearing + 11.25) / 22.5).floor() % 16;

    return {
      'bearing_deg': double.parse(bearing.toStringAsFixed(1)),
      'distance_km': distKm.round(),
      'compass': dirs[idx],
    };
  }

  /// Paramètres solaires NOAA (siècle julien) : déclinaison (rad) et équation du temps (minutes).
  static ({double declRad, double eqTimeMin}) _solarParams(DateTime date, double utcOffsetHours) {
    int y = date.year;
    int m = date.month;
    final int d = date.day;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    // Midi local converti en UTC
    final jd = (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        d +
        b -
        1524.5 +
        (12.0 - utcOffsetHours) / 24.0;
    final t = (jd - 2451545.0) / 36525.0;

    final l0 = (280.46646 + t * (36000.76983 + 0.0003032 * t)) % 360.0;
    final mDeg = 357.52911 + t * (35999.05029 - 0.0001537 * t);
    final e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
    final mRad = _degToRad(mDeg);

    final cDeg = math.sin(mRad) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
        math.sin(2 * mRad) * (0.019993 - 0.000101 * t) +
        math.sin(3 * mRad) * 0.000289;
    final trueLong = l0 + cDeg;
    final omega = 125.04 - 1934.136 * t;
    final appLong = trueLong - 0.00569 - 0.00478 * math.sin(_degToRad(omega));

    final eps0 = 23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0;
    final epsCorr = eps0 + 0.00256 * math.cos(_degToRad(omega));

    final declRad = math.asin(math.sin(_degToRad(epsCorr)) * math.sin(_degToRad(appLong)));

    final yTan = math.pow(math.tan(_degToRad(epsCorr) / 2.0), 2).toDouble();
    final l0Rad = _degToRad(l0);
    final eqTimeRad = yTan * math.sin(2 * l0Rad) -
        2 * e * math.sin(mRad) +
        4 * e * yTan * math.sin(mRad) * math.cos(2 * l0Rad) -
        0.5 * yTan * yTan * math.sin(4 * l0Rad) -
        1.25 * e * e * math.sin(2 * mRad);
    final eqTimeMin = 4.0 * _radToDeg(eqTimeRad);

    return (declRad: declRad, eqTimeMin: eqTimeMin);
  }

  static double? _hourAngleForAltitude(double latRad, double declRad, double altDeg) {
    final num = math.sin(_degToRad(altDeg)) - math.sin(latRad) * math.sin(declRad);
    final den = math.cos(latRad) * math.cos(declRad);
    if (den.abs() < 1e-9) return null;
    final cosH = num / den;
    if (cosH < -1.0 || cosH > 1.0) return null;
    return _radToDeg(math.acos(cosH)) / 15.0; // heures
  }

  static String _fmtHours(double? h) {
    if (h == null || h.isNaN || h.isInfinite) return '--:--';
    final totalMin = ((h % 24.0 + 24.0) % 24.0 * 60.0).round() % 1440;
    final hh = (totalMin ~/ 60).toString().padLeft(2, '0');
    final mm = (totalMin % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Calcule les 6 horaires astronomiques exacts pour une date, position, fuseau et méthode donnés.
  static Map<String, dynamic> computePrayerTimes({
    required double lat,
    required double lon,
    required double utcOffsetHours,
    required DateTime date,
    String method = 'auto',
    String countryCode = 'SN',
  }) {
    final resolvedMethod = (method == 'auto' || method.isEmpty)
        ? defaultMethodForCountry(countryCode)
        : method;

    double fajrAngle = 18.0;
    double? ishaAngle = 17.0;
    int? ishaAfterMaghribMin;
    int asrShadowFactor = 1; // Shafi'i / Maliki / Hanbali

    switch (resolvedMethod) {
      case 'isna':
        fajrAngle = 15.0;
        ishaAngle = 15.0;
        break;
      case 'umm_al_qura':
        fajrAngle = 18.5;
        ishaAngle = null;
        ishaAfterMaghribMin = 90;
        break;
      case 'egypt':
        fajrAngle = 19.5;
        ishaAngle = 17.5;
        break;
      case 'karachi':
        fajrAngle = 18.0;
        ishaAngle = 18.0;
        asrShadowFactor = 2;
        break;
      case 'uoif':
        fajrAngle = 12.0;
        ishaAngle = 12.0;
        break;
      case 'mwl':
      default:
        fajrAngle = 18.0;
        ishaAngle = 17.0;
        break;
    }

    final solar = _solarParams(date, utcOffsetHours);
    final latRad = _degToRad(lat);
    final noon = 12.0 + utcOffsetHours - lon / 15.0 - solar.eqTimeMin / 60.0;

    final hSun = _hourAngleForAltitude(latRad, solar.declRad, -0.833);
    final hFajr = _hourAngleForAltitude(latRad, solar.declRad, -fajrAngle);

    final asrAlt = _radToDeg(math.atan(1.0 / (asrShadowFactor + math.tan((latRad - solar.declRad).abs()))));
    final hAsr = _hourAngleForAltitude(latRad, solar.declRad, asrAlt);

    final sunriseH = hSun != null ? noon - hSun : null;
    final maghribH = hSun != null ? noon + hSun : null;
    final fajrH = hFajr != null ? noon - hFajr : null;
    final dhuhrH = noon + 1.0 / 60.0; // +1 min de sécurité après le zénith
    final asrH = hAsr != null ? noon + hAsr : null;

    double? ishaH;
    if (ishaAfterMaghribMin != null && maghribH != null) {
      ishaH = maghribH + ishaAfterMaghribMin / 60.0;
    } else if (ishaAngle != null) {
      final hIsha = _hourAngleForAltitude(latRad, solar.declRad, -ishaAngle);
      ishaH = hIsha != null ? noon + hIsha : null;
    }

    return {
      'fajr': _fmtHours(fajrH),
      'sunrise': _fmtHours(sunriseH),
      'dhuhr': _fmtHours(dhuhrH),
      'asr': _fmtHours(asrH),
      'maghrib': _fmtHours(maghribH),
      'isha': _fmtHours(ishaH),
      'method_code': resolvedMethod,
      'offline': true,
    };
  }

  /// Construit un rapport minimal compatible avec l'écran "Ce soir" si le téléphone est 100 % hors-ligne.
  static Map<String, dynamic> buildOfflineTonightFallback({
    required double lat,
    required double lon,
    required double utcOffsetHours,
    required String dateIso,
    required String countryCode,
    required String lang,
    String prayerMethod = 'auto',
  }) {
    final parsed = DateTime.tryParse(dateIso) ?? DateTime.now();
    final prayers = computePrayerTimes(
      lat: lat,
      lon: lon,
      utcOffsetHours: utcOffsetHours,
      date: parsed,
      method: prayerMethod,
      countryCode: countryCode,
    );
    final qibla = computeQibla(lat, lon);
    final isFr = lang == 'fr';
    return {
      'date': dateIso,
      'offline_mode': true,
      'sunset': prayers['maghrib'],
      'moonset': '--:--',
      'moon_rise_tonight': '--:--',
      'moon_present_tonight': false,
      'verdict': isFr ? 'Mode hors-ligne actif' : 'Offline mode active',
      'verdict_short': isFr ? 'Hors-ligne' : 'Offline',
      'summary': isFr
          ? 'Horaires de prière et Qibla calculés localement sans connexion Internet.'
          : 'Prayer times and Qibla computed locally without an Internet connection.',
      'prayers': prayers,
      'qibla': qibla,
      'sky': {'sun_now_az': null, 'moon_now_az': null},
    };
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
  static double _radToDeg(double rad) => rad * 180.0 / math.pi;
}
