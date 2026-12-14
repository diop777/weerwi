import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../cosmic.dart';
import '../data.dart';
import '../i18n.dart';
import '../services/offline_astro.dart';
import 'observatory_country_and_sky.dart';
import 'observatory_webgl.dart';

/// Polygone géographique simplifié d'un pays (Natural Earth GeoJSON) pour le rendu 3D natif Android/iOS & picking.
class _CountryPoly {
  final String isoA2;
  final String name;
  final double centroidLat;
  final List<List<Offset>> rings; // Offset(lon, lat)
  const _CountryPoly({
    required this.isoA2,
    required this.name,
    required this.centroidLat,
    required this.rings,
  });
}

class _WorldGeoRepository {
  static List<_CountryPoly>? _cached;
  static Future<List<_CountryPoly>> load() async {
    if (_cached != null) return _cached!;
    try {
      final raw = await rootBundle.loadString('assets/world_countries.geojson');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final feats = (decoded['features'] as List?) ?? const [];
      final out = <_CountryPoly>[];
      for (final f in feats) {
        if (f is! Map<String, dynamic>) continue;
        final props = (f['properties'] as Map<String, dynamic>?) ?? const {};
        final iso = ((props['iso_a2'] as String?) ?? '').toUpperCase();
        final name = (props['name'] as String?) ?? '';
        final geom = f['geometry'] as Map<String, dynamic>?;
        if (geom == null) continue;
        final gType = geom['type'] as String?;
        final coords = geom['coordinates'];
        final rings = <List<Offset>>[];
        if (gType == 'Polygon' && coords is List) {
          for (final r in coords) {
            final parsed = _parseRing(r);
            if (parsed.length >= 3) rings.add(parsed);
          }
        } else if (gType == 'MultiPolygon' && coords is List) {
          for (final poly in coords) {
            if (poly is List) {
              for (final r in poly) {
                final parsed = _parseRing(r);
                if (parsed.length >= 3) rings.add(parsed);
              }
            }
          }
        }
        if (rings.isNotEmpty) {
          double sumLat = 0;
          for (final pt in rings.first) {
            sumLat += pt.dy;
          }
          out.add(_CountryPoly(
            isoA2: iso,
            name: name,
            centroidLat: sumLat / rings.first.length,
            rings: rings,
          ));
        }
      }
      _cached = out;
      return out;
    } catch (_) {
      _cached = const [];
      return const [];
    }
  }

  static List<Offset> _parseRing(dynamic ringRaw) {
    if (ringRaw is! List) return const [];
    final pts = <Offset>[];
    final step = ringRaw.length > 160 ? 2 : 1;
    for (int i = 0; i < ringRaw.length; i += step) {
      final pt = ringRaw[i];
      if (pt is List && pt.length >= 2) {
        pts.add(Offset((pt[0] as num).toDouble(), (pt[1] as num).toDouble()));
      }
    }
    return pts;
  }

  static bool _pointInRing(double lon, double lat, List<Offset> ring) {
    bool inside = false;
    for (int i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i].dx, yi = ring[i].dy;
      final xj = ring[j].dx, yj = ring[j].dy;
      final intersect = ((yi > lat) != (yj > lat)) &&
          (lon < (xj - xi) * (lat - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  static String? hitTestCountry(double lat, double lon, List<_CountryPoly> polys, List<Map<String, dynamic>> catalog) {
    for (final p in polys) {
      if (p.isoA2.isEmpty || p.isoA2 == '-99') continue;
      for (final ring in p.rings) {
        if (_pointInRing(lon, lat, ring)) return p.isoA2;
      }
    }
    String? best;
    double bestD2 = 100.0;
    for (final c in catalog) {
      final cLat = (c['lat'] as num?)?.toDouble() ?? 0.0;
      final cLon = (c['lon'] as num?)?.toDouble() ?? 0.0;
      final dLat = cLat - lat;
      double dLon = cLon - lon;
      if (dLon > 180) dLon -= 360;
      if (dLon < -180) dLon += 360;
      final d2 = dLat * dLat + dLon * dLon;
      if (d2 < bestD2) {
        bestD2 = d2;
        best = c['code'] as String?;
      }
    }
    return best;
  }
}

/// Écran professionnel de l'Observatoire Astronomique 3D (Soleil – Terre – Lune + Visibilité Mondiale Yallop/Odeh).
class WeerWiObservatory3DScreen extends StatefulWidget {
  final City initialCity;
  final String lang;
  final bool modalOccluded;
  final void Function(City newCity)? onApplyCityToApp;

  const WeerWiObservatory3DScreen({
    super.key,
    required this.initialCity,
    required this.lang,
    this.modalOccluded = false,
    this.onApplyCityToApp,
  });

  @override
  State<WeerWiObservatory3DScreen> createState() => _WeerWiObservatory3DScreenState();
}

class _WeerWiObservatory3DScreenState extends State<WeerWiObservatory3DScreen> {
  static int _viewSeq = 0;
  late final String _webGlViewId;

  List<_CountryPoly> _worldPolys = const [];
  List<CountryOutlinePoly> _outlinePolys = const [];
  Map<String, dynamic>? _stateData;
  Map<String, dynamic>? _hijriPresetData;
  Map<String, dynamic>? _countryZoomData;
  Map<String, dynamic>? _regionZoomData;
  bool _loading = true;
  bool _loadingPresets = false;
  bool _loadingCountryZoom = false;
  bool _loadingRegionZoom = false;

  // Paramètres de scène 3D & caméra (par défaut : Carte Mondiale 3D Horizontale Soleil–Terre–Lune)
  String _viewMode = 'planisphere'; // 'planisphere' | 'globe' | 'system'
  String _criterion = 'odeh'; // 'odeh' | 'yallop'
  bool _showVisibilityZones = true;
  bool _expandedStage = false;
  bool _focusSelectionNext = false;
  bool _zoomOnPlanisphereNext = false;
  bool _resetWorldViewNext = false;

  // Navigation hiérarchique Pays -> Régions -> Quartiers & Villages (195 pays)
  String _zoomLevel = 'country'; // 'country' | 'region'
  String? _selectedRegionName;
  double? _selectedRegionLat;
  double? _selectedRegionLon;

  // Caméra 3D native (utilisée sur Android/iOS et en fond synchronisé sur Web)
  double _yaw = -0.30;
  double _pitch = 0.22;
  double _zoom = 1.0;
  double _baseScaleZoom = 1.0;
  Offset? _lastFocalPt;

  // Sélection géographique réelle
  late String _countryCode;
  late String _cityName;
  late double _lat;
  late double _lon;
  late double _utcOffset;

  // Contrôle du temps & simulation astronomique
  late DateTime _simUtc;
  late DateTime _obsDate;
  bool _isPlaying = false;
  int _speedMultiplier = 3600; // 60x, 900x (15m/s), 3600x (1h/s), 14400x (4h/s)
  Timer? _simTimer;
  Timer? _apiSyncDebounce;

  // Mode spécial Ramadan (9) / Chawwal (10) / Dhul Hijja (12) — ouvert par défaut pour clarté immédiate
  int _specialHijriMonth = 9;
  int _specialYear = DateTime.now().year;

  String _tr(String fr, String en) => translateUi(widget.lang, fr, en);

  @override
  void initState() {
    super.initState();
    _viewSeq++;
    _webGlViewId = 'weerwi-observatory-3d-$_viewSeq';
    _countryCode = widget.initialCity.countryCode;
    _cityName = widget.initialCity.name;
    _lat = widget.initialCity.lat;
    _lon = widget.initialCity.lon;
    _utcOffset = widget.initialCity.tz;
    _yaw = _lon * math.pi / 180.0;
    _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);

    final now = DateTime.now().toUtc();
    _simUtc = now;
    _obsDate = DateTime.utc(now.year, now.month, now.day);
    _specialYear = now.year;

    _WorldGeoRepository.load().then((polys) {
      if (mounted) {
        setState(() {
          _worldPolys = polys;
          _outlinePolys = polys
              .map((p) => CountryOutlinePoly(isoA2: p.isoA2, name: p.name, rings: p.rings))
              .toList(growable: false);
        });
      }
    });
    _fetchObservatoryState(focusOnCity: false);
    _fetchHijriPresets(autoJump: false);
    _fetchCountryZoom();
  }

  @override
  void didUpdateWidget(covariant WeerWiObservatory3DScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lang != widget.lang) {
      _fetchObservatoryState(focusOnCity: false);
      _fetchHijriPresets(autoJump: false);
      _fetchCountryZoom();
      if (_zoomLevel == 'region' && _selectedRegionName != null) {
        _fetchRegionZoom(
          regionName: _selectedRegionName!,
          lat: _selectedRegionLat,
          lon: _selectedRegionLon,
        );
      }
    }
  }

  @override
  void dispose() {
    _simTimer?.cancel();
    _apiSyncDebounce?.cancel();
    ObservatoryWebGlBridge.unmount(_webGlViewId);
    super.dispose();
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _isoUtc(DateTime d) {
    final u = d.toUtc();
    return '${_isoDate(u)}T${u.hour.toString().padLeft(2, '0')}:${u.minute.toString().padLeft(2, '0')}:${u.second.toString().padLeft(2, '0')}Z';
  }

  Future<void> _fetchObservatoryState({bool focusOnCity = false}) async {
    setState(() {
      _loading = true;
      if (focusOnCity) _focusSelectionNext = true;
    });
    try {
      final data = await Api.observatoryState(
        utcIso: _isoUtc(_simUtc),
        dateIso: _isoDate(_obsDate),
        criterion: _criterion,
        countryCode: _countryCode,
        city: _cityName,
        lat: _lat,
        lon: _lon,
        utcOffset: _utcOffset,
        lang: widget.lang,
      );
      if (!mounted) return;
      final selLoc = data['selected_location'] as Map<String, dynamic>?;
      setState(() {
        _stateData = data;
        if (selLoc != null) {
          _cityName = (selLoc['city'] as String?) ?? _cityName;
          _lat = (selLoc['lat'] as num?)?.toDouble() ?? _lat;
          _lon = (selLoc['lon'] as num?)?.toDouble() ?? _lon;
          _utcOffset = (selLoc['utc_offset'] as num?)?.toDouble() ?? _utcOffset;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      final prayers = OfflineAstroEngine.computePrayerTimes(
        lat: _lat,
        lon: _lon,
        utcOffsetHours: _utcOffset,
        date: _obsDate,
        countryCode: _countryCode,
      );
      setState(() {
        _stateData ??= {
          'date': _isoDate(_obsDate),
          'date_label': _isoDate(_obsDate),
          'criterion': _criterion,
          'disclaimer': _tr(
            'Mode hors-ligne : positions solaires estimées localement. Une prévision astronomique ne constitue jamais une observation confirmée.',
            'Offline mode: solar geometry estimated locally. Astronomical forecasts never constitute confirmed sightings.',
          ),
          'celestial_3d': _estimateLocalCelestial3d(_simUtc),
          'visibility_map': {'zone_counts': {'A': 0, 'B': 0, 'C': 0, 'D': 0}},
          'countries': const <Map<String, dynamic>>[],
          'selected_country': {'code': _countryCode, 'name': _countryCode, 'flag': '🌍', 'cities': const []},
          'selected_location': {
            'city': _cityName,
            'country': _countryCode,
            'country_code': _countryCode,
            'flag': '🌍',
            'lat': _lat,
            'lon': _lon,
            'sunset': prayers['maghrib'],
            'moonset': '--:--',
            'verdict_text': _tr('Connexion requise pour Yallop/Odeh DE421', 'Connect for DE421 Yallop/Odeh'),
          },
        };
        _loading = false;
      });
    }
  }

  Future<void> _fetchCountryZoom({String? countryOverride}) async {
    final cc = (countryOverride ?? _countryCode).toUpperCase();
    setState(() => _loadingCountryZoom = true);
    try {
      final data = await Api.observatoryCountryZoom(
        countryCode: cc,
        dateIso: _isoDate(_obsDate),
        criterion: _criterion,
        lang: widget.lang,
      );
      if (!mounted) return;
      setState(() {
        _countryZoomData = data;
        _loadingCountryZoom = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingCountryZoom = false);
    }
  }

  Future<void> _fetchRegionZoom({
    required String regionName,
    double? lat,
    double? lon,
  }) async {
    setState(() => _loadingRegionZoom = true);
    try {
      final data = await Api.observatoryRegionZoom(
        countryCode: _countryCode,
        region: regionName,
        lat: lat,
        lon: lon,
        dateIso: _isoDate(_obsDate),
        criterion: _criterion,
        lang: widget.lang,
      );
      if (!mounted) return;
      setState(() {
        _regionZoomData = data;
        _loadingRegionZoom = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRegionZoom = false);
    }
  }

  Future<void> _fetchHijriPresets({required bool autoJump}) async {
    setState(() => _loadingPresets = true);
    try {
      final res = await Api.observatoryHijriPresets(
        year: _specialYear,
        hijriMonth: _specialHijriMonth,
        lang: widget.lang,
      );
      if (!mounted) return;
      setState(() {
        _hijriPresetData = res;
        _loadingPresets = false;
      });
      if (autoJump) {
        final evs = (res['evenings'] as List?) ?? const [];
        final recIdx =
            ((res['recommended_evening_index'] as int?) ?? 1).clamp(0, math.max(0, evs.length - 1)).toInt();
        if (evs.isNotEmpty && evs[recIdx] is Map) {
          final dStr = (evs[recIdx] as Map)['date'] as String?;
          if (dStr != null) _jumpToDateIso(dStr);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPresets = false);
    }
  }

  Map<String, dynamic> _estimateLocalCelestial3d(DateTime utc) {
    final base = (_stateData?['celestial_3d'] as Map<String, dynamic>?) ?? const {};
    final baseIso = (_stateData?['utc_iso'] as String?) ?? '';
    final baseDt = DateTime.tryParse(baseIso)?.toUtc();

    if (baseDt == null || base.isEmpty) {
      final hours = utc.hour + utc.minute / 60.0 + utc.second / 3600.0;
      final subLon = ((12.0 - hours) * 15.0 + 540.0) % 360.0 - 180.0;
      return {
        'subsolar_lat': 0.0,
        'subsolar_lon': subLon,
        'earth_spin_deg': (hours * 15.0) % 360.0,
        'sun_geo_dir': _sphToXyz(0.0, subLon),
        'moon_geo_dir': _sphToXyz(8.0, subLon + 45.0),
        'sun_icrf_dir': const [1.0, 0.0, 0.0],
        'moon_icrf_er': const [42.0, 4.0, -40.0],
        'illumination_pct': 12.0,
        'lunar_age_hours': 26.0,
        'waxing': true,
      };
    }

    final dtHours = utc.difference(baseDt).inSeconds / 3600.0;
    final subLat = (base['subsolar_lat'] as num?)?.toDouble() ?? 0.0;
    final baseSubLon = (base['subsolar_lon'] as num?)?.toDouble() ?? 0.0;
    final newSubLon = ((baseSubLon - dtHours * 15.0) + 540.0) % 360.0 - 180.0;

    final baseMoonLat = (base['sublunar_lat'] as num?)?.toDouble() ?? 0.0;
    final baseMoonLon = (base['sublunar_lon'] as num?)?.toDouble() ?? 0.0;
    final newMoonLon = ((baseMoonLon - dtHours * 14.451) + 540.0) % 360.0 - 180.0;

    final baseSpin = (base['earth_spin_deg'] as num?)?.toDouble() ?? 0.0;
    final newSpin = (baseSpin + dtHours * 15.04107) % 360.0;

    final mEr = (base['moon_icrf_er'] as List?)?.cast<num>() ?? const [55.0, 3.0, 15.0];
    final angRad = (dtHours / (27.32166 * 24.0)) * 2.0 * math.pi;
    final cosA = math.cos(angRad), sinA = math.sin(angRad);
    final mx = mEr[0].toDouble(), my = mEr[1].toDouble(), mz = mEr[2].toDouble();
    final rotMx = mx * cosA + mz * sinA;
    final rotMz = -mx * sinA + mz * cosA;

    return {
      ...base,
      'subsolar_lat': subLat,
      'subsolar_lon': newSubLon,
      'sublunar_lat': baseMoonLat,
      'sublunar_lon': newMoonLon,
      'earth_spin_deg': newSpin,
      'sun_geo_dir': _sphToXyz(subLat, newSubLon),
      'moon_geo_dir': _sphToXyz(baseMoonLat, newMoonLon),
      'moon_icrf_er': [rotMx, my, rotMz],
    };
  }

  static List<double> _sphToXyz(double latDeg, double lonDeg) {
    final p = latDeg * math.pi / 180.0;
    final l = lonDeg * math.pi / 180.0;
    return [math.cos(p) * math.cos(l), math.sin(p), -math.cos(p) * math.sin(l)];
  }

  void _togglePlayPause() {
    setState(() => _isPlaying = !_isPlaying);
    _simTimer?.cancel();
    if (_isPlaying) {
      _simTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (!mounted || !_isPlaying) return;
        final deltaMs = 50 * _speedMultiplier;
        final nextUtc = _simUtc.add(Duration(milliseconds: deltaMs));
        final dayChanged = nextUtc.day != _obsDate.day || nextUtc.month != _obsDate.month;
        setState(() {
          _simUtc = nextUtc;
          if (dayChanged) {
            _obsDate = DateTime.utc(nextUtc.year, nextUtc.month, nextUtc.day);
          }
        });
        if (dayChanged) {
          _scheduleDebouncedApiSync();
        }
      });
    } else {
      _fetchObservatoryState(focusOnCity: false);
    }
  }

  void _stepTime(Duration delta) {
    final nextUtc = _simUtc.add(delta);
    setState(() {
      _simUtc = nextUtc;
      _obsDate = DateTime.utc(nextUtc.year, nextUtc.month, nextUtc.day);
    });
    _scheduleDebouncedApiSync();
  }

  void _scrubHourOfDay(double utcMinutes) {
    final mins = utcMinutes.round().clamp(0, 1439);
    setState(() {
      _simUtc = DateTime.utc(_obsDate.year, _obsDate.month, _obsDate.day, mins ~/ 60, mins % 60);
    });
    _scheduleDebouncedApiSync();
  }

  void _jumpToDateIso(String dateIso) {
    final parsed = DateTime.tryParse(dateIso);
    if (parsed == null) return;
    // Calcule l'heure UTC approximative du coucher local de la ville sélectionnée (~18h30 locale - tz)
    final approxSunsetUtcMin = ((18.5 - _utcOffset) * 60.0).round();
    final baseDay = DateTime.utc(parsed.year, parsed.month, parsed.day);
    setState(() {
      _obsDate = baseDay;
      _simUtc = baseDay.add(Duration(minutes: approxSunsetUtcMin));
    });
    _fetchObservatoryState(focusOnCity: false);
    _fetchCountryZoom();
    if (_zoomLevel == 'region' && _selectedRegionName != null) {
      _fetchRegionZoom(regionName: _selectedRegionName!, lat: _selectedRegionLat, lon: _selectedRegionLon);
    }
  }

  void _scheduleDebouncedApiSync() {
    _apiSyncDebounce?.cancel();
    _apiSyncDebounce = Timer(const Duration(milliseconds: 420), () {
      if (mounted) _fetchObservatoryState(focusOnCity: false);
    });
  }

  void _onCountryPickedFromGlobe(String isoCode, double tapLat, double tapLon) {
    final countries = ((_stateData?['countries'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final match = countries.where((c) => (c['code'] as String?)?.toUpperCase() == isoCode.toUpperCase()).toList();
    if (match.isNotEmpty) {
      _selectCountryEntry(match.first, zoomPlanisphere: true);
    } else {
      final cc = isoCode.toUpperCase();
      setState(() {
        _countryCode = cc;
        _cityName = '';
        _lat = tapLat;
        _lon = tapLon;
        _yaw = _lon * math.pi / 180.0;
        _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);
        _zoomLevel = 'country';
        _selectedRegionName = null;
        _regionZoomData = null;
        _zoomOnPlanisphereNext = true;
      });
      _fetchObservatoryState(focusOnCity: true);
      _fetchCountryZoom(countryOverride: cc);
    }
  }

  void _selectCountryEntry(Map<String, dynamic> c, {bool zoomPlanisphere = true}) {
    final cLat = (c['lat'] as num?)?.toDouble() ?? _lat;
    final cLon = (c['lon'] as num?)?.toDouble() ?? _lon;
    final cc = ((c['code'] as String?) ?? _countryCode).toUpperCase();
    setState(() {
      _countryCode = cc;
      _cityName = (c['city'] as String?) ?? '';
      _lat = cLat;
      _lon = cLon;
      _utcOffset = (c['tz'] as num?)?.toDouble() ?? 0.0;
      _yaw = _lon * math.pi / 180.0;
      _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);
      _zoomLevel = 'country';
      _selectedRegionName = null;
      _regionZoomData = null;
      if (zoomPlanisphere) _zoomOnPlanisphereNext = true;
    });
    _fetchObservatoryState(focusOnCity: true);
    _fetchCountryZoom(countryOverride: cc);
  }

  void _selectRegionOnCountryMap(Map<String, dynamic> regMap) {
    final rName = (regMap['region'] as String?) ?? (regMap['region_id'] as String?) ?? '';
    final rId = (regMap['region_id'] as String?) ?? rName;
    final rCap = (regMap['capital'] as String?) ?? rName;
    final rLat = (regMap['lat'] as num?)?.toDouble() ?? _lat;
    final rLon = (regMap['lon'] as num?)?.toDouble() ?? _lon;
    final rTz = (regMap['tz'] as num?)?.toDouble() ?? _utcOffset;
    setState(() {
      _zoomLevel = 'region';
      _selectedRegionName = rName;
      _selectedRegionLat = rLat;
      _selectedRegionLon = rLon;
      _cityName = rCap;
      _lat = rLat;
      _lon = rLon;
      _utcOffset = rTz;
      _yaw = _lon * math.pi / 180.0;
      _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);
    });
    _fetchRegionZoom(regionName: rId, lat: rLat, lon: rLon);
    _fetchObservatoryState(focusOnCity: false);
  }

  void _selectLocalityInRegion(Map<String, dynamic> locMap) {
    final lName = (locMap['name'] as String?) ?? _cityName;
    final lLat = (locMap['lat'] as num?)?.toDouble() ?? _lat;
    final lLon = (locMap['lon'] as num?)?.toDouble() ?? _lon;
    final lTz = (locMap['tz'] as num?)?.toDouble() ?? _utcOffset;
    final selCountry = (_stateData?['selected_country'] as Map<String, dynamic>?) ?? const {};
    final countryName = (selCountry['name'] as String?) ?? _countryCode;
    final flag = (selCountry['flag'] as String?) ?? '🌍';
    setState(() {
      _cityName = lName;
      _lat = lLat;
      _lon = lLon;
      _utcOffset = lTz;
      _yaw = _lon * math.pi / 180.0;
      _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);
    });
    _fetchObservatoryState(focusOnCity: false);
    if (widget.onApplyCityToApp != null) {
      widget.onApplyCityToApp!(
        City(
          lName,
          countryName,
          flag,
          lLat,
          lLon,
          lTz,
          _countryCode,
          _selectedRegionName ?? lName,
        ),
      );
    }
  }

  void _selectCityInCountry(Map<String, dynamic> cityMap) {
    final cLat = (cityMap['lat'] as num?)?.toDouble() ?? _lat;
    final cLon = (cityMap['lon'] as num?)?.toDouble() ?? _lon;
    final cTz = (cityMap['tz'] as num?)?.toDouble() ?? _utcOffset;
    final cName = (cityMap['name'] as String?) ?? _cityName;
    setState(() {
      _cityName = cName;
      _lat = cLat;
      _lon = cLon;
      _utcOffset = cTz;
      _yaw = _lon * math.pi / 180.0;
      _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);
    });
    _fetchObservatoryState(focusOnCity: true);
    if (widget.onApplyCityToApp != null) {
      widget.onApplyCityToApp!(
        City(
          cName,
          (cityMap['country'] as String?) ?? _countryCode,
          (cityMap['flag'] as String?) ?? '🌍',
          cLat,
          cLon,
          cTz,
          _countryCode,
          (cityMap['region'] as String?) ?? cName,
        ),
      );
    }
  }

  Future<void> _openWorldCountryPickerModal() async {
    final countries = ((_stateData?['countries'] as List?) ?? const []).cast<Map<String, dynamic>>();
    if (countries.isEmpty) return;
    String query = '';
    String contFilter = 'ALL';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0A1028),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final filtered = countries.where((c) {
            if (contFilter != 'ALL' && c['continent'] != contFilter) return false;
            if (query.isNotEmpty) {
              final n = ((c['name'] as String?) ?? '').toLowerCase();
              final city = ((c['city'] as String?) ?? '').toLowerCase();
              final code = ((c['code'] as String?) ?? '').toLowerCase();
              final q = query.toLowerCase();
              return n.contains(q) || city.contains(q) || code == q;
            }
            return true;
          }).toList();

          return DraggableScrollableSheet(
            initialChildSize: 0.80,
            minChildSize: 0.50,
            maxChildSize: 0.94,
            expand: false,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.public_rounded, color: kGold, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _tr('Catalogue Mondial • 195 Pays (5 Continents)', 'World Catalog • 195 Countries (5 Continents)'),
                          style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setModal(() => query = v.trim()),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: _tr('Rechercher pays ou capitale (ex: Sénégal, Maroc, Arabie…)', 'Search country or capital…'),
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                      prefixIcon: const Icon(Icons.search_rounded, color: kGold, size: 18),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.06),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final item in [
                          ('ALL', _tr('Tous (195)', 'All (195)')),
                          ('AF', _tr('🌍 Afrique', '🌍 Africa')),
                          ('EU', _tr('🌍 Europe', '🌍 Europe')),
                          ('AS', _tr('🌏 Asie', '🌏 Asia')),
                          ('AM', _tr('🌎 Amériques', '🌎 Americas')),
                          ('OC', _tr('🌏 Océanie', '🌏 Oceania')),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(item.$2, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              selected: contFilter == item.$1,
                              selectedColor: kGold.withOpacity(0.25),
                              backgroundColor: Colors.white.withOpacity(0.05),
                              labelStyle: TextStyle(color: contFilter == item.$1 ? kGold : Colors.white70),
                              onSelected: (_) => setModal(() => contFilter = item.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollCtrl,
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final c = filtered[idx];
                        final zone = (c['zone'] as String?) ?? 'D';
                        final zCol = _zoneColor(zone);
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          leading: Text((c['flag'] as String?) ?? '🌍', style: const TextStyle(fontSize: 22)),
                          title: Text(
                            (c['name'] as String?) ?? '',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${c['city']} • ${(c['lat'] as num).toStringAsFixed(2)}°, ${(c['lon'] as num).toStringAsFixed(2)}°',
                            style: const TextStyle(color: Colors.white54, fontSize: 11),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: zCol.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: zCol.withOpacity(0.6)),
                            ),
                            child: Text(
                              _zoneShortLabel(zone),
                              style: TextStyle(color: zCol, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            _selectCountryEntry(c);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static Color _zoneColor(String z) {
    switch (z) {
      case 'A':
        return const Color(0xFF10B981);
      case 'B':
        return const Color(0xFFFACC15);
      case 'C':
        return const Color(0xFFF97316);
      default:
        return const Color(0xFF64748B);
    }
  }

  String _zoneShortLabel(String z) {
    switch (z) {
      case 'A':
        return _tr('Œil nu', 'Naked Eye');
      case 'B':
        return _tr('Favorable', 'Favorable');
      case 'C':
        return _tr('Optique', 'Optical');
      default:
        return _tr('Non visible', 'Not visible');
    }
  }

  Map<String, dynamic> _buildScenePayload() {
    final visMap = (_stateData?['visibility_map'] as Map<String, dynamic>?) ?? const {};
    final focus = _focusSelectionNext;
    final zoomPlan = _zoomOnPlanisphereNext;
    final resetWorld = _resetWorldViewNext;
    _focusSelectionNext = false;
    _zoomOnPlanisphereNext = false;
    _resetWorldViewNext = false;
    return {
      'viewMode': _viewMode,
      'date': _isoDate(_obsDate),
      'criterion': _criterion,
      'showVisibility': _showVisibilityZones,
      'selectedCountryCode': _countryCode,
      'selectedLat': _lat,
      'selectedLon': _lon,
      'focusSelection': focus || zoomPlan,
      'zoomOnPlanisphere': zoomPlan,
      'resetWorldView': resetWorld,
      'celestial3d': _estimateLocalCelestial3d(_simUtc),
      'grid': visMap['grid'],
      'countries': _stateData?['countries'] ?? const [],
    };
  }

  @override
  Widget build(BuildContext context) {
    final c3d = _estimateLocalCelestial3d(_simUtc);
    final selLoc = (_stateData?['selected_location'] as Map<String, dynamic>?) ?? const {};
    final selCountry = (_stateData?['selected_country'] as Map<String, dynamic>?) ?? const {};
    final cities = ((selCountry['cities'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final visMap = (_stateData?['visibility_map'] as Map<String, dynamic>?) ?? const {};
    final zCounts = (visMap['zone_counts'] as Map<String, dynamic>?) ?? const {};
    final countriesCatalog = ((_stateData?['countries'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final flag = (selLoc['flag'] as String?) ?? (selCountry['flag'] as String?) ?? '🌍';
    final countryName = (selLoc['country'] as String?) ?? (selCountry['name'] as String?) ?? _countryCode;
    final activeCityLabel = (selLoc['city'] as String?) ?? _cityName;

    final webGlWidget = ObservatoryWebGlBridge.buildView(
      viewId: _webGlViewId,
      scenePayload: _buildScenePayload(),
      occluded: widget.modalOccluded,
      onCountryTap: _onCountryPickedFromGlobe,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Scène Planétarium 3D (Carte Mondiale 3D Horizontale Soleil–Terre–Lune + Globe 3D + Orbite 3D)
        _buildImmersivePlanetariumStage(webGlWidget, c3d, visMap, selLoc, selCountry, countriesCatalog, zCounts),
        const SizedBox(height: 12),

        // 2. Console Temporelle & Curseur Horaire 24h (rotation Terre & orbite Lune en direct)
        _buildTimeConsoleCard(),
        const SizedBox(height: 12),

        // 3. Simulateur du Ciel Local à l'Heure Exacte (présence ou absence de la Lune dans la localité active)
        ObservatoryLocalHorizonSkyCard(
          lang: widget.lang,
          criterion: _criterion,
          localityName: activeCityLabel,
          countryName: countryName,
          flag: flag,
          utcOffset: _utcOffset,
          simUtc: _simUtc,
          selectedLocation: selLoc,
          celestial3d: c3d,
          onScrubUtcMinutes: _scrubHourOfDay,
        ),
        const SizedBox(height: 12),

        // 4. Zoom Cartographique Interactif : Pays → Régions → Quartiers & Villages (195 Pays)
        ObservatoryCountryRegionZoomCard(
          lang: widget.lang,
          criterion: _criterion,
          countryCode: _countryCode,
          countryName: countryName,
          flag: flag,
          activeLocalityName: activeCityLabel,
          activeLat: _lat,
          activeLon: _lon,
          worldPolys: _outlinePolys,
          countryZoomData: _countryZoomData,
          regionZoomData: _regionZoomData,
          loadingCountry: _loadingCountryZoom,
          loadingRegion: _loadingRegionZoom,
          zoomLevel: _zoomLevel,
          selectedRegionName: _selectedRegionName,
          onBackToWorld: () {
            setState(() {
              _zoomLevel = 'country';
              _selectedRegionName = null;
              _resetWorldViewNext = true;
              _zoom = 1.0;
            });
          },
          onBackToCountry: () {
            setState(() {
              _zoomLevel = 'country';
              _selectedRegionName = null;
            });
          },
          onSelectRegion: _selectRegionOnCountryMap,
          onSelectLocality: _selectLocalityInRegion,
        ),
        const SizedBox(height: 12),

        // 5. Station Géographique Active : 195 Pays (5 Continents) & Villes Réelles
        _buildActiveStationCard(selCountry, selLoc, cities),
        const SizedBox(height: 12),

        // 6. Préparation Spéciale Hilal : Ramadan • Chawwal • Dhul Hijja (Conjonction DE421 & 3 Soirées)
        _buildSpecialHijriPlannerCard(),
        const SizedBox(height: 12),

        // 7. Verdict Scientifique & Tableau Complet des Paramètres (Odeh, Yallop, ARCL, W, Couchers)
        _buildScientificTelemetryDashboard(selLoc, c3d),
      ],
    );
  }

  Widget _buildImmersivePlanetariumStage(
    Widget? webGlWidget,
    Map<String, dynamic> c3d,
    Map<String, dynamic> visMap,
    Map<String, dynamic> selLoc,
    Map<String, dynamic> selCountry,
    List<Map<String, dynamic>> countriesCatalog,
    Map<String, dynamic> zCounts,
  ) {
    final stageH = _expandedStage ? 510.0 : 408.0;
    final illum = (c3d['illumination_pct'] as num?)?.toDouble() ?? 0.0;
    final waxing = (c3d['waxing'] as bool?) ?? true;
    final distKm = (c3d['moon_distance_km'] as num?)?.toInt() ?? 384400;
    final flag = (selLoc['flag'] as String?) ?? (selCountry['flag'] as String?) ?? '🌍';
    final cityLabel = (selLoc['city'] as String?) ?? _cityName;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF03050F),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.32), width: 1.2),
        boxShadow: [
          BoxShadow(color: const Color(0xFF0284C7).withOpacity(0.14), blurRadius: 28, spreadRadius: 1),
          BoxShadow(color: Colors.black.withOpacity(0.70), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        children: [
          // Barre supérieure épurée du planétarium
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0E173B), Color(0xFF070B20)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
              border: Border(bottom: BorderSide(color: Colors.white.withOpacity(0.08))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _isPlaying ? const Color(0xFF10B981) : kCyan,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: (_isPlaying ? const Color(0xFF10B981) : kCyan).withOpacity(0.8), blurRadius: 8),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _tr('OBSERVATOIRE ASTRONOMIQUE 3D', '3D ASTRONOMICAL OBSERVATORY'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                    if (_loading)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: kCyan),
                      )
                    else
                      Text(
                        'NASA DE421',
                        style: TextStyle(
                          color: kGold.withOpacity(0.88),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                // Sélecteur segmenté 3 modes : Carte Mondiale 3D Horizontale • Globe 3D • Orbite 3D
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.38),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _segmentedTab(
                          active: _viewMode == 'planisphere',
                          icon: Icons.map_rounded,
                          label: _tr('Carte 3D', '3D Map'),
                          onTap: () => setState(() {
                            _viewMode = 'planisphere';
                            _resetWorldViewNext = true;
                          }),
                        ),
                      ),
                      Expanded(
                        child: _segmentedTab(
                          active: _viewMode == 'globe',
                          icon: Icons.public_rounded,
                          label: _tr('Globe 3D', '3D Globe'),
                          onTap: () => setState(() => _viewMode = 'globe'),
                        ),
                      ),
                      Expanded(
                        child: _segmentedTab(
                          active: _viewMode == 'system',
                          icon: Icons.blur_circular_rounded,
                          label: _tr('Orbite 3D', '3D Orbit'),
                          onTap: () => setState(() => _viewMode = 'system'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Scène 3D interactive (408px / 510px)
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            height: stageH,
            width: double.infinity,
            child: Stack(
              children: [
                // Rendu 3D Natif Flutter (Android/iOS & fond synchronisé)
                Positioned.fill(
                  child: GestureDetector(
                    onScaleStart: (d) {
                      _lastFocalPt = d.localFocalPoint;
                      _baseScaleZoom = _zoom;
                    },
                    onScaleUpdate: (d) {
                      setState(() {
                        if (d.pointerCount >= 2) {
                          _zoom = (_baseScaleZoom * d.scale).clamp(0.55, 3.4);
                        } else if (_lastFocalPt != null) {
                          final delta = d.localFocalPoint - _lastFocalPt!;
                          _yaw -= delta.dx * 0.008 / math.max(0.7, _zoom);
                          _pitch = (_pitch + delta.dy * 0.008 / math.max(0.7, _zoom)).clamp(-1.3, 1.3);
                        }
                        _lastFocalPt = d.localFocalPoint;
                      });
                    },
                    onTapUp: (d) {
                      final box = context.findRenderObject() as RenderBox?;
                      if (box == null) return;
                      final hit = ObservatoryNative3DPainter.hitTestLatLon(
                        tapLocal: d.localPosition,
                        size: Size(box.size.width, stageH),
                        yaw: _yaw,
                        pitch: _pitch,
                        zoom: _zoom,
                        viewMode: _viewMode,
                      );
                      if (hit != null) {
                        final iso = _WorldGeoRepository.hitTestCountry(hit.$1, hit.$2, _worldPolys, countriesCatalog);
                        if (iso != null) {
                          _onCountryPickedFromGlobe(iso, hit.$1, hit.$2);
                        }
                      }
                    },
                    child: CustomPaint(
                      painter: ObservatoryNative3DPainter(
                        polys: _worldPolys,
                        celestial3d: c3d,
                        grid: visMap['grid'] as Map<String, dynamic>?,
                        criterion: _criterion,
                        showVisibility: _showVisibilityZones,
                        viewMode: _viewMode,
                        yaw: _yaw,
                        pitch: _pitch,
                        zoom: _zoom,
                        selectedCountryCode: _countryCode,
                        selectedLat: _lat,
                        selectedLon: _lon,
                      ),
                    ),
                  ),
                ),

                // Couche WebGL Three.js photoréaliste (textures NASA jour/nuit/spéculaire/nuages/Lune)
                if (webGlWidget != null) Positioned.fill(child: webGlWidget),

                // HUD Haut-Gauche & Haut-Droite (verre dépoli, non bloquant pour le toucher)
                Positioned(
                  left: 10,
                  top: 10,
                  right: 10,
                  child: IgnorePointer(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF060B1E).withOpacity(0.78),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withOpacity(0.14)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$flag $cityLabel',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${_isoUtc(_simUtc).replaceFirst('T', ' ').substring(0, 16)} UTC',
                                style: const TextStyle(
                                  color: kCyan,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF060B1E).withOpacity(0.78),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: kGold.withOpacity(0.38)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CustomPaint(
                                size: const Size(20, 20),
                                painter: MoonPainter(illumination: illum, waxing: waxing, glow: 0.4),
                              ),
                              const SizedBox(width: 7),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${illum.toStringAsFixed(1)}% ${_tr('éclairée', 'lit')}',
                                    style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w900),
                                  ),
                                  Text(
                                    '${_formatThousands(distKm)} km',
                                    style: const TextStyle(color: Colors.white60, fontSize: 9.5, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Colonne d'outils caméra flottante à droite (Zoom +, Zoom -, Centrer, Calque Visibilité, Agrandir)
                Positioned(
                  right: 10,
                  bottom: 14,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _stageToolBtn(
                        icon: _expandedStage ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                        tooltip: _tr('Agrandir la vue 3D', 'Expand 3D stage'),
                        active: _expandedStage,
                        onTap: () => setState(() => _expandedStage = !_expandedStage),
                      ),
                      const SizedBox(height: 6),
                      _stageToolBtn(
                        icon: Icons.layers_rounded,
                        tooltip: _tr('Afficher/Masquer les zones de visibilité', 'Toggle visibility zones'),
                        active: _showVisibilityZones,
                        onTap: () => setState(() => _showVisibilityZones = !_showVisibilityZones),
                      ),
                      const SizedBox(height: 6),
                      _stageToolBtn(
                        icon: Icons.add_rounded,
                        tooltip: 'Zoom +',
                        onTap: () {
                          setState(() => _zoom = (_zoom * 1.22).clamp(0.55, 3.4));
                          ObservatoryWebGlBridge.zoom(_webGlViewId, 0.82);
                        },
                      ),
                      const SizedBox(height: 6),
                      _stageToolBtn(
                        icon: Icons.remove_rounded,
                        tooltip: 'Zoom −',
                        onTap: () {
                          setState(() => _zoom = (_zoom / 1.22).clamp(0.55, 3.4));
                          ObservatoryWebGlBridge.zoom(_webGlViewId, 1.22);
                        },
                      ),
                      const SizedBox(height: 6),
                      _stageToolBtn(
                        icon: Icons.my_location_rounded,
                        tooltip: _viewMode == 'planisphere'
                            ? _tr('Vue mondiale complète (5 continents)', 'Full 5-continent world view')
                            : _tr('Centrer sur la ville', 'Center on city'),
                        onTap: () {
                          setState(() {
                            if (_viewMode == 'planisphere') {
                              _resetWorldViewNext = true;
                              _zoom = 1.0;
                            } else {
                              _yaw = _lon * math.pi / 180.0;
                              _pitch = (_lat * math.pi / 180.0).clamp(-1.15, 1.15);
                              _focusSelectionNext = true;
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ),

                // Indication tactile discrète en bas à gauche
                Positioned(
                  left: 10,
                  bottom: 12,
                  right: 54,
                  child: IgnorePointer(
                    child: Text(
                      _viewMode == 'planisphere'
                          ? _tr(
                              'Carte Mondiale 3D Horizontale • Cliquez sur un pays pour zoomer sur ses régions & son ciel',
                              '3D Horizontal World Map • Tap any country to zoom into its regions & local sky',
                            )
                          : (_viewMode == 'globe'
                              ? _tr('Glissez pour tourner • Pincez pour zoomer • Touchez un pays', 'Drag to rotate • Pinch to zoom • Tap any country')
                              : _tr('Orbite réelle 28 jours • Rotation terrestre GMST • Éclairage solaire exact', 'True 28-day lunar orbit • GMST Earth spin • Real solar lighting')),
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.68),
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        shadows: const [Shadow(color: Colors.black, blurRadius: 6)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Ruban inférieur : Légende immédiate des zones colorées sur le globe + choix Odeh / Yallop
          Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0A102B),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(23)),
              border: Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      _tr('Critère scientifique :', 'Scientific criterion:'),
                      style: const TextStyle(color: Colors.white60, fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    _criterionChip('Odeh (2004)', _criterion == 'odeh', () {
                      setState(() => _criterion = 'odeh');
                      _fetchObservatoryState(focusOnCity: false);
                      _fetchCountryZoom();
                      if (_zoomLevel == 'region' && _selectedRegionName != null) {
                        _fetchRegionZoom(
                          regionName: _selectedRegionName!,
                          lat: _selectedRegionLat,
                          lon: _selectedRegionLon,
                        );
                      }
                    }),
                    const SizedBox(width: 6),
                    _criterionChip('Yallop (1997)', _criterion == 'yallop', () {
                      setState(() => _criterion = 'yallop');
                      _fetchObservatoryState(focusOnCity: false);
                      _fetchCountryZoom();
                      if (_zoomLevel == 'region' && _selectedRegionName != null) {
                        _fetchRegionZoom(
                          regionName: _selectedRegionName!,
                          lat: _selectedRegionLat,
                          lon: _selectedRegionLon,
                        );
                      }
                    }),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _legendDot(const Color(0xFF10B981), _tr('Œil nu', 'Naked eye'), zCounts['A'] ?? 0),
                    _legendDot(const Color(0xFFFACC15), _tr('Favorable', 'Favorable'), zCounts['B'] ?? 0),
                    _legendDot(const Color(0xFFF97316), _tr('Optique', 'Optical'), zCounts['C'] ?? 0),
                    _legendDot(const Color(0xFF64748B), _tr('Impossible', 'Impossible'), zCounts['D'] ?? 0),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _formatThousands(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  Widget _segmentedTab({
    required bool active,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          gradient: active ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: active ? kInk : Colors.white70),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? kInk : Colors.white70,
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stageToolBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: active ? kCyan.withOpacity(0.24) : const Color(0xFF0A1230).withOpacity(0.86),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: active ? kCyan : Colors.white24),
          ),
          child: Icon(icon, color: active ? kCyan : Colors.white, size: 17),
        ),
      ),
    );
  }

  Widget _criterionChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? kCyan.withOpacity(0.20) : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? kCyan : Colors.white12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? kCyan : Colors.white60,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _legendDot(Color col, String label, dynamic count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: col,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: col.withOpacity(0.55), blurRadius: 5)],
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '$label ($count)',
          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _buildTimeConsoleCard() {
    final speeds = [
      (60, '1 min/s'),
      (900, '15 min/s'),
      (3600, '1 h/s'),
      (14400, '4 h/s'),
    ];
    final utcMins = (_simUtc.hour * 60 + _simUtc.minute).toDouble().clamp(0.0, 1439.0);
    final hh = _simUtc.hour.toString().padLeft(2, '0');
    final mm = _simUtc.minute.toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1536).withOpacity(0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.av_timer_rounded, color: kGold, size: 17),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${_tr('CONTRÔLE DU TEMPS', 'TIME CONTROL')} • ${_isoDate(_obsDate)} ($hh:$mm UTC)',
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
              _smallHeaderChip(
                icon: Icons.calendar_month_rounded,
                label: _tr('Date', 'Date'),
                color: kCyan,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _obsDate,
                    firstDate: DateTime(2024, 1, 1),
                    lastDate: DateTime(2035, 12, 31),
                  );
                  if (picked != null) _jumpToDateIso(_isoDate(picked));
                },
              ),
              const SizedBox(width: 6),
              _smallHeaderChip(
                icon: Icons.bolt_rounded,
                label: _tr('Maintenant', 'Now'),
                color: Colors.white70,
                onTap: () {
                  final now = DateTime.now().toUtc();
                  setState(() {
                    _isPlaying = false;
                    _simTimer?.cancel();
                    _simUtc = now;
                    _obsDate = DateTime.utc(now.year, now.month, now.day);
                  });
                  _fetchObservatoryState(focusOnCity: false);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Curseur fluide 00:00 -> 23:59 UTC pour observer la rotation du terminateur jour/nuit
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3.5,
              activeTrackColor: kGold,
              inactiveTrackColor: Colors.white12,
              thumbColor: kGold,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              value: utcMins,
              min: 0,
              max: 1439,
              onChanged: _scrubHourOfDay,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _stepBtn('−1j', () => _stepTime(const Duration(days: -1))),
              const SizedBox(width: 6),
              _stepBtn('−1h', () => _stepTime(const Duration(hours: -1))),
              const SizedBox(width: 6),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isPlaying ? const Color(0xFF10B981) : kGold,
                    foregroundColor: kInk,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _togglePlayPause,
                  icon: Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 18),
                  label: Text(
                    _isPlaying ? _tr('Pause', 'Pause') : _tr('Animer l’orbite', 'Animate Orbit'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _stepBtn('+1h', () => _stepTime(const Duration(hours: 1))),
              const SizedBox(width: 6),
              _stepBtn('+1j', () => _stepTime(const Duration(days: 1))),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _tr('Cadence :', 'Speed:'),
                style: const TextStyle(color: Colors.white54, fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
              for (final s in speeds)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _speedMultiplier = s.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _speedMultiplier == s.$1 ? kGold.withOpacity(0.20) : Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _speedMultiplier == s.$1 ? kGold : Colors.white10),
                    ),
                    child: Text(
                      s.$2,
                      style: TextStyle(
                        color: _speedMultiplier == s.$1 ? kGold : Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _smallHeaderChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withOpacity(0.38)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 12),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _stepBtn(String label, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Colors.white12),
        ),
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _buildActiveStationCard(
    Map<String, dynamic> selCountry,
    Map<String, dynamic> selLoc,
    List<Map<String, dynamic>> cities,
  ) {
    final flag = (selLoc['flag'] as String?) ?? (selCountry['flag'] as String?) ?? '🌍';
    final countryName = (selLoc['country'] as String?) ?? (selCountry['name'] as String?) ?? _countryCode;
    final cityName = (selLoc['city'] as String?) ?? _cityName;
    final latDir = _lat >= 0 ? 'N' : 'S';
    final lonDir = _lon >= 0 ? 'E' : (_tr('O', 'W'));

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1536).withOpacity(0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: Text(flag, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$cityName, $countryName',
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_lat.abs().toStringAsFixed(3)}°$latDir · ${_lon.abs().toStringAsFixed(3)}°$lonDir · UTC${_utcOffset >= 0 ? '+${_utcOffset.toStringAsFixed(0)}' : _utcOffset.toStringAsFixed(0)}',
                      style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kGold.withOpacity(0.16),
                  foregroundColor: kGold,
                  elevation: 0,
                  side: BorderSide(color: kGold.withOpacity(0.55)),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _openWorldCountryPickerModal,
                icon: const Icon(Icons.travel_explore_rounded, size: 15),
                label: Text(
                  _tr('195 Pays', '195 Countries'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          if (cities.isNotEmpty) ...[
            const SizedBox(height: 11),
            Text(
              _tr('Villes & régions de $countryName (coordonnées réelles) :', 'Cities & regions in $countryName (exact coordinates):'),
              style: const TextStyle(color: Colors.white54, fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 7),
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: cities.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final c = cities[idx];
                  final active = ((c['name'] as String?) ?? '').toLowerCase() == cityName.toLowerCase();
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _selectCityInCountry(c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? kCyan.withOpacity(0.22) : Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: active ? kCyan : Colors.white12),
                      ),
                      child: Text(
                        (c['name'] as String?) ?? '',
                        style: TextStyle(
                          color: active ? kCyan : Colors.white70,
                          fontSize: 11,
                          fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpecialHijriPlannerCard() {
    final evenings = ((_hijriPresetData?['evenings'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final conjHm = (_hijriPresetData?['conjunction_hm_utc'] as String?) ?? '';
    final recIdx = (_hijriPresetData?['recommended_evening_index'] as int?) ?? 1;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF171844), Color(0xFF0C1230)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kGold.withOpacity(0.38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: kGold, size: 17),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _tr('PRÉPARATION OBSERVATION DU HILAL', 'HILAL SIGHTING PLANNER'),
                  style: const TextStyle(color: kGold, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                ),
              ),
              if (_loadingPresets)
                const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: kGold),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // 3 grands boutons : Ramadan, Chawwal, Dhul Hijja
          Row(
            children: [
              for (final m in [
                (9, _tr('🌙 Ramadan', '🌙 Ramadan')),
                (10, _tr('✨ Chawwal', '✨ Shawwal')),
                (12, _tr('🕋 Dhul Hijja', '🕋 Dhul Hijjah')),
              ])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: m.$1 == 12 ? 0 : 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () {
                        setState(() => _specialHijriMonth = m.$1);
                        _fetchHijriPresets(autoJump: true);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: _specialHijriMonth == m.$1
                              ? const LinearGradient(colors: [kGoldDeep, kGold])
                              : null,
                          color: _specialHijriMonth == m.$1 ? null : Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: _specialHijriMonth == m.$1 ? kGold : Colors.white12),
                        ),
                        child: Text(
                          m.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _specialHijriMonth == m.$1 ? kInk : Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Sélecteur d'année
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(
                  _tr('Année :', 'Year:'),
                  style: const TextStyle(color: Colors.white60, fontSize: 10.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                for (final yr in [2025, 2026, 2027, 2028, 2029, 2030])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() => _specialYear = yr);
                        _fetchHijriPresets(autoJump: true);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _specialYear == yr ? kCyan.withOpacity(0.22) : Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _specialYear == yr ? kCyan : Colors.white12),
                        ),
                        child: Text(
                          '$yr',
                          style: TextStyle(
                            color: _specialYear == yr ? kCyan : Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (conjHm.isNotEmpty) ...[
            const SizedBox(height: 9),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.28),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white10),
              ),
              child: Text(
                '🌑 ${_tr('Conjonction géocentrique (Nouvelle Lune) :', 'Geocentric Conjunction (New Moon):')} $conjHm',
                style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
          if (evenings.isNotEmpty) ...[
            const SizedBox(height: 9),
            for (int i = 0; i < evenings.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == evenings.length - 1 ? 0 : 6),
                child: _buildEveningPresetTile(evenings[i], i == recIdx),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildEveningPresetTile(Map<String, dynamic> ev, bool isRecommended) {
    final dIso = (ev['date'] as String?) ?? '';
    final selected = _isoDate(_obsDate) == dIso;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _jumpToDateIso(dIso),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF10B981).withOpacity(0.18) : Colors.white.withOpacity(0.045),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF10B981) : (isRecommended ? kGold.withOpacity(0.45) : Colors.white10),
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.nightlight_round,
              color: selected ? const Color(0xFF10B981) : kGold,
              size: 16,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${ev['date_label']}',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${ev['tag']}',
                    style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            if (isRecommended)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: kGold.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _tr('Clé', 'Key'),
                  style: const TextStyle(color: kGold, fontSize: 9.5, fontWeight: FontWeight.w900),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildScientificTelemetryDashboard(Map<String, dynamic> selLoc, Map<String, dynamic> c3d) {
    final disclaimer = (_stateData?['disclaimer'] as String?) ?? '';
    final verdictText = (selLoc['verdict_text'] as String?) ?? '—';
    final odehCode = (selLoc['odeh_code'] as String?) ?? 'D';
    final yallopCode = (selLoc['yallop_code'] as String?) ?? 'F';
    final odehV = selLoc['odeh_v'];
    final yallopQ = selLoc['yallop_q'];
    final ageH = selLoc['age_hours'];
    final elong = selLoc['elongation_deg'];
    final moonAlt = selLoc['moon_alt_sunset_deg'];
    final arcl = selLoc['arcl_deg'];
    final arcv = selLoc['arcv_deg'];
    final widthW = selLoc['width_arcmin'];
    final sunset = (selLoc['sunset'] as String?) ?? '--:--';
    final moonset = (selLoc['moonset'] as String?) ?? '--:--';
    final bestTime = (selLoc['best_time'] as String?) ?? '--:--';
    final lag = selLoc['lag_minutes'];
    final liveSky = (selLoc['live_sky_at_utc'] as Map<String, dynamic>?) ?? const {};

    final activeZone = _criterion == 'odeh' ? odehCode : (yallopCode == 'E' || yallopCode == 'F' ? 'D' : yallopCode);
    final zCol = _zoneColor(activeZone);

    final metrics = [
      (Icons.verified_rounded, _tr('Critère d’Odeh', 'Odeh Criterion'), odehV != null ? 'V = $odehV • Zone $odehCode' : 'Zone $odehCode'),
      (Icons.analytics_rounded, _tr('Critère de Yallop', 'Yallop Criterion'), yallopQ != null ? 'q = $yallopQ • Zone $yallopCode' : 'Zone $yallopCode'),
      (Icons.hourglass_bottom_rounded, _tr('Âge lunaire', 'Lunar Age'), ageH != null ? '$ageH h' : '—'),
      (Icons.open_in_full_rounded, _tr('Élongation Soleil–Lune', 'Elongation'), elong != null ? '$elong°' : '—'),
      (Icons.trending_up_rounded, _tr('Altitude Lune (coucher)', 'Moon Alt. at Sunset'), moonAlt != null ? '$moonAlt°' : '—'),
      (Icons.architecture_rounded, _tr('ARCL & ARCV', 'ARCL & ARCV'), arcl != null ? '$arcl° / ${arcv ?? "—"}°' : '—'),
      (Icons.brightness_3_rounded, _tr('Largeur croissant (W)', 'Crescent Width (W)'), widthW != null ? "$widthW′" : '—'),
      (
        Icons.explore_rounded,
        _tr('Hauteur en direct', 'Live Altitude'),
        liveSky.isNotEmpty ? '☀️ ${liveSky['sun_alt_deg']}° · 🌙 ${liveSky['moon_alt_deg']}°' : '—',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1536).withOpacity(0.95),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: zCol.withOpacity(0.45), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête de verdict clair & rassurant pour la ville
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: zCol.withOpacity(0.13),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: zCol.withOpacity(0.55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: zCol.withOpacity(0.22),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    activeZone == 'A'
                        ? Icons.visibility_rounded
                        : (activeZone == 'B' || activeZone == 'C' ? Icons.biotech_rounded : Icons.visibility_off_rounded),
                    color: zCol,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${selLoc['city'] ?? _cityName} • ${_isoDate(_obsDate)}',
                        style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        verdictText,
                        style: TextStyle(color: zCol, fontSize: 13, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),

          // Frise chronologique locale : Coucher Soleil -> Fenêtre Optimale -> Coucher Lune
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.28),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _timelineItem('🌅', _tr('Coucher Soleil', 'Sunset'), sunset, kGold),
                Container(width: 1, height: 26, color: Colors.white12),
                _timelineItem('🔭', _tr('Instant optimal', 'Best window'), bestTime, kCyan),
                Container(width: 1, height: 26, color: Colors.white12),
                _timelineItem(
                  '🌙',
                  _tr('Coucher Lune', 'Moonset'),
                  lag != null ? '$moonset (${lag >= 0 ? "+$lag" : "$lag"}m)' : moonset,
                  Colors.white,
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),

          // Grille lisible des 8 paramètres astronomiques clés
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: metrics.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.45,
            ),
            itemBuilder: (_, i) {
              final m = metrics[i];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.045),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    Icon(m.$1, color: kCyan.withOpacity(0.85), size: 15),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            m.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white54, fontSize: 9.8, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            m.$3,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 11.8, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          if (disclaimer.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFD56B).withOpacity(0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD56B).withOpacity(0.30)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_user_rounded, color: kGold, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      disclaimer,
                      style: const TextStyle(color: Colors.white70, fontSize: 10.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _timelineItem(String emoji, String label, String val, Color col) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$emoji $label', style: const TextStyle(color: Colors.white54, fontSize: 9.8, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(val, style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w900)),
      ],
    );
  }
}

/// Moteur 3D Sphérique & Orbital Natif Flutter enrichi (biomes réalistes, lumières urbaines nocturnes,
/// halo atmosphérique, zones lissées Yallop/Odeh et Lune 3D réaliste) pour Android/iOS, tests et fond Web.
class ObservatoryNative3DPainter extends CustomPainter {
  final List<_CountryPoly> polys;
  final Map<String, dynamic> celestial3d;
  final Map<String, dynamic>? grid;
  final String criterion;
  final bool showVisibility;
  final String viewMode;
  final double yaw;
  final double pitch;
  final double zoom;
  final String selectedCountryCode;
  final double selectedLat;
  final double selectedLon;

  static const List<(double, double)> _worldMetros = [
    (14.69, -17.44), (33.57, -7.59), (30.04, 31.23), (21.42, 39.82), (24.71, 46.67),
    (25.20, 55.27), (41.01, 28.97), (48.85, 2.35), (51.50, -0.12), (40.41, -3.70),
    (55.75, 37.61), (19.07, 72.87), (28.61, 77.20), (-6.20, 106.84), (3.13, 101.68),
    (35.68, 139.69), (39.90, 116.40), (40.71, -74.00), (34.05, -118.24), (-23.55, -46.63),
    (6.52, 3.37), (-26.20, 28.04), (-33.86, 151.20),
  ];

  const ObservatoryNative3DPainter({
    required this.polys,
    required this.celestial3d,
    required this.grid,
    required this.criterion,
    required this.showVisibility,
    required this.viewMode,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.selectedCountryCode,
    required this.selectedLat,
    required this.selectedLon,
  });

  static Offset _planProject(double lat, double lon, Size size, double zoom) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.58;
    final rx = size.width * 0.44 * zoom.clamp(0.75, 2.5);
    final ry = size.height * 0.27 * zoom.clamp(0.75, 2.5);
    final uLat = (lat / 90.0).clamp(-1.0, 1.0);
    final uLon = (lon / 180.0).clamp(-1.0, 1.0);
    final wLat = math.sqrt(math.max(0.08, 1.0 - 0.70 * uLat * uLat));
    return Offset(cx + uLon * rx * wLat, cy - uLat * ry);
  }

  static (double, double)? hitTestLatLon({
    required Offset tapLocal,
    required Size size,
    required double yaw,
    required double pitch,
    required double zoom,
    required String viewMode,
  }) {
    if (viewMode == 'planisphere') {
      final cx = size.width * 0.5;
      final cy = size.height * 0.58;
      final rx = size.width * 0.44 * zoom.clamp(0.75, 2.5);
      final ry = size.height * 0.27 * zoom.clamp(0.75, 2.5);
      final uLat = ((cy - tapLocal.dy) / math.max(1.0, ry));
      if (uLat.abs() > 1.04) return null;
      final cLat = uLat.clamp(-1.0, 1.0);
      final wLat = math.sqrt(math.max(0.08, 1.0 - 0.70 * cLat * cLat));
      final uLon = (tapLocal.dx - cx) / math.max(1.0, rx * wLat);
      if (uLon.abs() > 1.04) return null;
      return (cLat * 90.0, uLon.clamp(-1.0, 1.0) * 180.0);
    }
    final cx = size.width * 0.5;
    final cy = size.height * 0.50;
    final baseR = (viewMode == 'system' ? size.shortestSide * 0.17 : size.shortestSide * 0.37) * zoom;
    final nx = (tapLocal.dx - cx) / baseR;
    final ny = -(tapLocal.dy - cy) / baseR;
    final r2 = nx * nx + ny * ny;
    if (r2 > 1.0) return null;
    final nz = math.sqrt(1.0 - r2);

    final cosP = math.cos(pitch), sinP = math.sin(pitch);
    final y1 = ny * cosP + nz * sinP;
    final z1 = -ny * sinP + nz * cosP;
    final x1 = nx;

    final cosY = math.cos(yaw), sinY = math.sin(yaw);
    final wx = z1 * cosY + x1 * sinY;
    final wy = y1;
    final wz = -z1 * sinY + x1 * cosY;

    final lat = math.asin(wy.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final lon = math.atan2(-wz, wx) * 180.0 / math.pi;
    return (lat, lon);
  }

  (double, double, double) _projectWorld(double wx, double wy, double wz) {
    final cosY = math.cos(yaw), sinY = math.sin(yaw);
    final rx = wx * sinY + wz * cosY;
    final fz0 = wx * cosY - wz * sinY;

    final cosP = math.cos(pitch), sinP = math.sin(pitch);
    final uy = wy * cosP - fz0 * sinP;
    final depth = wy * sinP + fz0 * cosP;
    return (rx, uy, depth);
  }

  static Color _biomeColorForLatitude(double absLat) {
    if (absLat > 66) return const Color(0xFFDCE6F2);
    if (absLat > 38) return const Color(0xFF2D6A4F);
    if (absLat > 16) return const Color(0xFF9C834F);
    return const Color(0xFF1F6340);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.0, -0.05),
          radius: 1.0,
          colors: [Color(0xFF0A1330), Color(0xFF03050F)],
        ).createShader(rect),
    );

    for (int i = 0; i < 90; i++) {
      final sx = ((i * 73 + 19) % 97) / 97.0 * size.width;
      final sy = ((i * 41 + 11) % 89) / 89.0 * size.height;
      final alpha = 0.30 + ((i * 17) % 60) / 100.0;
      canvas.drawCircle(
        Offset(sx, sy),
        (i % 4 == 0) ? 1.25 : 0.7,
        Paint()..color = Colors.white.withOpacity(alpha),
      );
    }

    final center = Offset(size.width * 0.5, size.height * 0.50);
    final earthR = (viewMode == 'system' ? size.shortestSide * 0.17 : size.shortestSide * 0.37) * zoom;

    final sGeo = ((celestial3d['sun_geo_dir'] as List?)?.cast<num>()) ?? const [1.0, 0.1, 0.0];
    final sx = sGeo[0].toDouble(), sy = sGeo[1].toDouble(), sz = sGeo[2].toDouble();
    final sProj = _projectWorld(sx, sy, sz);

    if (viewMode == 'planisphere') {
      _paintPlanisphere3D(canvas, size, sProj);
    } else if (viewMode == 'system') {
      _paintOrbitalSystem(canvas, size, center, earthR, sProj, (sx, sy, sz));
    } else {
      _paintEarthGlobe(canvas, center, earthR, sProj, (sx, sy, sz));
      final mGeo = ((celestial3d['moon_geo_dir'] as List?)?.cast<num>()) ?? const [-0.6, 0.2, 0.7];
      final mProj = _projectWorld(mGeo[0].toDouble(), mGeo[1].toDouble(), mGeo[2].toDouble());
      _paintRealisticMoon(canvas, Offset(size.width - 44, 68), 19.0, sProj, mProj);
    }
  }

  void _paintPlanisphere3D(Canvas canvas, Size size, (double, double, double) sProj) {
    final zc = zoom.clamp(0.75, 2.5);
    final discCenter = Offset(size.width * 0.5, size.height * 0.58);
    final rx = size.width * 0.44 * zc;
    final ry = size.height * 0.27 * zc;
    final discRect = Rect.fromCenter(center: discCenter, width: rx * 2.0, height: ry * 2.0);

    // 1. Soleil 3D lumineux en haut-gauche + Rayons dorés éclairant la carte mondiale horizontale
    final sunPos = Offset(size.width * 0.14, size.height * 0.22);
    canvas.drawCircle(
      sunPos,
      46,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFFBEB),
            const Color(0xFFFBBF24).withOpacity(0.60),
            const Color(0xFFF97316).withOpacity(0.0),
          ],
        ).createShader(Rect.fromCircle(center: sunPos, radius: 46)),
    );
    canvas.drawCircle(sunPos, 15, Paint()..color = const Color(0xFFFFFBEB));

    for (int i = 0; i < 5; i++) {
      final tgt = Offset(discCenter.dx - rx * 0.45 + i * (rx * 0.18), discCenter.dy - ry * 0.22 + (i % 2) * 14);
      canvas.drawLine(
        sunPos,
        tgt,
        Paint()
          ..color = const Color(0xFFFBBF24).withOpacity(0.24 - i * 0.03)
          ..strokeWidth = 1.2,
      );
    }

    // 2. Arche orbitale pointillée de la Lune au-dessus du planisphère
    final arcPaint = Paint()
      ..color = const Color(0xFF60A5FA).withOpacity(0.55)
      ..strokeWidth = 1.3;
    for (int i = 0; i < 34; i += 2) {
      final t0 = i / 34.0, t1 = (i + 1) / 34.0;
      final p0 = Offset(
        discCenter.dx + (t0 * 2 - 1) * rx * 0.88,
        discCenter.dy - math.sin(t0 * math.pi) * size.height * 0.38,
      );
      final p1 = Offset(
        discCenter.dx + (t1 * 2 - 1) * rx * 0.88,
        discCenter.dy - math.sin(t1 * math.pi) * size.height * 0.38,
      );
      canvas.drawLine(p0, p1, arcPaint);
    }

    // 3. Plateau Mondial 3D Horizontal (Océans + Tous les Continents & Pays + Zones Odeh/Yallop + Halo Cyan)
    canvas.drawOval(
      discRect.inflate(5),
      Paint()
        ..color = const Color(0xFF38BDF8).withOpacity(0.26)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(discRect));
    canvas.drawOval(
      discRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F3B78), Color(0xFF0A244D)],
        ).createShader(discRect),
    );

    final selFill = Paint()..color = const Color(0xFFFFD56B).withOpacity(0.52);
    final borderPaint = Paint()
      ..color = const Color(0xFFBAE6FD).withOpacity(0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    final selBorder = Paint()
      ..color = kGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9;

    for (final poly in polys) {
      final isSel = poly.isoA2 == selectedCountryCode;
      final landFill = Paint()..color = _biomeColorForLatitude(poly.centroidLat.abs());
      for (final ring in poly.rings) {
        final path = Path();
        for (int i = 0; i < ring.length; i++) {
          final pt = _planProject(ring[i].dy, ring[i].dx, size, zoom);
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, isSel ? selFill : landFill);
        canvas.drawPath(path, isSel ? selBorder : borderPaint);
      }
    }

    if (showVisibility && grid != null) {
      final rows = (grid!['rows'] as int?) ?? 0;
      final cols = (grid!['cols'] as int?) ?? 0;
      final latStart = (grid!['lat_start'] as num?)?.toDouble() ?? -56.0;
      final latStep = (grid!['lat_step'] as num?)?.toDouble() ?? 4.0;
      final lonStart = (grid!['lon_start'] as num?)?.toDouble() ?? -180.0;
      final lonStep = (grid!['lon_step'] as num?)?.toDouble() ?? 5.0;
      final zStr = (criterion == 'yallop' ? grid!['yallop'] : grid!['odeh']) as String? ?? '';
      if (zStr.length == rows * cols) {
        for (int ri = 0; ri < rows; ri++) {
          final lat = latStart + ri * latStep;
          for (int ci = 0; ci < cols; ci++) {
            final ch = zStr.codeUnitAt(ri * cols + ci);
            if (ch == 68) continue;
            final lon = lonStart + ci * lonStep;
            final pt = _planProject(lat, lon, size, zoom);
            final col = ch == 65
                ? const Color(0xFF10B981).withOpacity(0.28)
                : (ch == 66 ? const Color(0xFFFACC15).withOpacity(0.25) : const Color(0xFFF97316).withOpacity(0.22));
            canvas.drawCircle(pt, 7.0, Paint()..color = col);
          }
        }
      }
    }

    final pinPt = _planProject(selectedLat, selectedLon, size, zoom);
    canvas.drawCircle(pinPt, 9.0, Paint()..color = kCyan.withOpacity(0.32));
    canvas.drawCircle(pinPt, 4.2, Paint()..color = kGold);
    canvas.restore();

    canvas.drawOval(
      discRect,
      Paint()
        ..color = const Color(0xFF38BDF8).withOpacity(0.88)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // 4. Lune 3D éclairée par le Soleil sur son arche orbitale
    final mLon = (celestial3d['sublunar_lon'] as num?)?.toDouble() ?? 25.0;
    final tM = ((mLon + 165.0) / 330.0).clamp(0.18, 0.84);
    final moonPos = Offset(
      discCenter.dx + (tM * 2 - 1) * rx * 0.88,
      discCenter.dy - math.sin(tM * math.pi) * size.height * 0.38,
    );
    _paintRealisticMoon(canvas, moonPos, 17.5, (-0.85, 0.35, 0.2), (0.0, 0.0, 1.0));
  }

  void _paintOrbitalSystem(
    Canvas canvas,
    Size size,
    Offset center,
    double earthR,
    (double, double, double) sProj,
    (double, double, double) sWorld,
  ) {
    final sunDirLen = math.max(0.01, math.sqrt(sProj.$1 * sProj.$1 + sProj.$2 * sProj.$2));
    final sunPos = Offset(
      center.dx + (sProj.$1 / sunDirLen) * (size.width * 0.37),
      center.dy - (sProj.$2 / sunDirLen) * (size.height * 0.31),
    );
    canvas.drawCircle(
      sunPos,
      54,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF9E0),
            const Color(0xFFFFD56B).withOpacity(0.55),
            const Color(0xFFFF8C24).withOpacity(0.0),
          ],
        ).createShader(Rect.fromCircle(center: sunPos, radius: 54)),
    );
    canvas.drawCircle(sunPos, 14, Paint()..color = const Color(0xFFFFFAEA));

    final orbitPts = (celestial3d['orbit_ring_er'] as List?) ?? const [];
    final orbScale = (earthR * 2.55) / 60.0;
    if (orbitPts.length > 6) {
      final path = Path();
      for (int i = 0; i < orbitPts.length; i++) {
        final p = (orbitPts[i] as List).cast<num>();
        final pr = _projectWorld(p[0].toDouble(), p[1].toDouble(), p[2].toDouble());
        final pt = Offset(center.dx + pr.$1 * orbScale, center.dy - pr.$2 * orbScale);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = kCyan.withOpacity(0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    }

    final mEr = ((celestial3d['moon_icrf_er'] as List?)?.cast<num>()) ?? const [52.0, 4.0, 22.0];
    final mPr = _projectWorld(mEr[0].toDouble(), mEr[1].toDouble(), mEr[2].toDouble());
    final moonPos = Offset(center.dx + mPr.$1 * orbScale, center.dy - mPr.$2 * orbScale);
    final moonR = math.max(8.5, earthR * 0.34);

    if (mPr.$3 < 0) {
      _paintRealisticMoon(canvas, moonPos, moonR, sProj, mPr);
      _paintEarthGlobe(canvas, center, earthR, sProj, sWorld);
    } else {
      _paintEarthGlobe(canvas, center, earthR, sProj, sWorld);
      _paintRealisticMoon(canvas, moonPos, moonR, sProj, mPr);
    }
  }

  void _paintEarthGlobe(
    Canvas canvas,
    Offset center,
    double r,
    (double, double, double) sProj,
    (double, double, double) sWorld,
  ) {
    // Halo atmosphérique Rayleigh bleu-cyan
    canvas.drawCircle(
      center,
      r * 1.09,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFF38BDF8).withOpacity(0.30), const Color(0xFF38BDF8).withOpacity(0.0)],
          stops: const [0.80, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: r * 1.09)),
    );

    final globeRect = Rect.fromCircle(center: center, radius: r);
    canvas.save();
    canvas.clipPath(Path()..addOval(globeRect));

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: Alignment((sProj.$1 * 0.5).clamp(-0.75, 0.75), (-sProj.$2 * 0.5).clamp(-0.75, 0.75)),
          radius: 1.2,
          colors: const [Color(0xFF1A56A8), Color(0xFF0B2B5C), Color(0xFF040F26)],
        ).createShader(globeRect),
    );

    final selFill = Paint()..color = const Color(0xFFFFD56B).withOpacity(0.50);
    final borderPaint = Paint()
      ..color = const Color(0xFFBAE6FD).withOpacity(0.36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    final selBorder = Paint()
      ..color = kGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (final poly in polys) {
      final isSel = poly.isoA2 == selectedCountryCode;
      final landFill = Paint()..color = _biomeColorForLatitude(poly.centroidLat.abs());
      for (final ring in poly.rings) {
        final path = Path();
        bool started = false;
        int visiblePts = 0;
        for (final ll in ring) {
          final phi = ll.dy * math.pi / 180.0;
          final lam = ll.dx * math.pi / 180.0;
          final pr = _projectWorld(
            math.cos(phi) * math.cos(lam),
            math.sin(phi),
            -math.cos(phi) * math.sin(lam),
          );
          if (pr.$3 > -0.05) {
            visiblePts++;
            final pt = Offset(center.dx + pr.$1 * r, center.dy - pr.$2 * r);
            if (!started) {
              path.moveTo(pt.dx, pt.dy);
              started = true;
            } else {
              path.lineTo(pt.dx, pt.dy);
            }
          } else {
            started = false;
          }
        }
        if (visiblePts >= 3) {
          canvas.drawPath(path, isSel ? selFill : landFill);
          canvas.drawPath(path, isSel ? selBorder : borderPaint);
        }
      }
    }

    if (showVisibility && grid != null) {
      final rows = (grid!['rows'] as int?) ?? 0;
      final cols = (grid!['cols'] as int?) ?? 0;
      final latStart = (grid!['lat_start'] as num?)?.toDouble() ?? -56.0;
      final latStep = (grid!['lat_step'] as num?)?.toDouble() ?? 4.0;
      final lonStart = (grid!['lon_start'] as num?)?.toDouble() ?? -180.0;
      final lonStep = (grid!['lon_step'] as num?)?.toDouble() ?? 5.0;
      final zStr = (criterion == 'yallop' ? grid!['yallop'] : grid!['odeh']) as String? ?? '';
      if (zStr.length == rows * cols) {
        final dotR = math.max(5.0, r * 0.082);
        for (int ri = 0; ri < rows; ri++) {
          final lat = latStart + ri * latStep;
          final phi = lat * math.pi / 180.0;
          for (int ci = 0; ci < cols; ci++) {
            final ch = zStr.codeUnitAt(ri * cols + ci);
            if (ch == 68) continue;
            final lon = lonStart + ci * lonStep;
            final lam = lon * math.pi / 180.0;
            final pr = _projectWorld(
              math.cos(phi) * math.cos(lam),
              math.sin(phi),
              -math.cos(phi) * math.sin(lam),
            );
            if (pr.$3 <= 0.02) continue;
            final col = ch == 65
                ? const Color(0xFF10B981).withOpacity(0.28)
                : (ch == 66 ? const Color(0xFFFACC15).withOpacity(0.25) : const Color(0xFFF97316).withOpacity(0.22));
            canvas.drawCircle(
              Offset(center.dx + pr.$1 * r, center.dy - pr.$2 * r),
              dotR,
              Paint()
                ..color = col
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
            );
          }
        }
      }
    }

    // Terminateur Jour / Nuit doux
    final nightCenter = Offset(center.dx - sProj.$1 * r * 0.85, center.dy + sProj.$2 * r * 0.85);
    canvas.drawCircle(
      nightCenter,
      r * 1.28,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF020410).withOpacity(0.66),
            const Color(0xFF020410).withOpacity(0.0),
          ],
        ).createShader(Rect.fromCircle(center: nightCenter, radius: r * 1.28)),
    );

    // Lumières dorées des grandes métropoles sur l'hémisphère nocturne
    for (final m in _worldMetros) {
      final phi = m.$1 * math.pi / 180.0;
      final lam = m.$2 * math.pi / 180.0;
      final wx = math.cos(phi) * math.cos(lam);
      final wy = math.sin(phi);
      final wz = -math.cos(phi) * math.sin(lam);
      final sunDot = wx * sWorld.$1 + wy * sWorld.$2 + wz * sWorld.$3;
      if (sunDot < -0.05) {
        final pr = _projectWorld(wx, wy, wz);
        if (pr.$3 > 0.08) {
          final pt = Offset(center.dx + pr.$1 * r, center.dy - pr.$2 * r);
          canvas.drawCircle(pt, 2.2, Paint()..color = const Color(0xFFFFD56B).withOpacity(0.55));
        }
      }
    }

    final sPhi = selectedLat * math.pi / 180.0;
    final sLam = selectedLon * math.pi / 180.0;
    final pinPr = _projectWorld(
      math.cos(sPhi) * math.cos(sLam),
      math.sin(sPhi),
      -math.cos(sPhi) * math.sin(sLam),
    );
    if (pinPr.$3 > 0) {
      final pinPt = Offset(center.dx + pinPr.$1 * r, center.dy - pinPr.$2 * r);
      canvas.drawCircle(pinPt, 9.5, Paint()..color = kCyan.withOpacity(0.30));
      canvas.drawCircle(pinPt, 4.4, Paint()..color = kGold);
    }

    canvas.restore();
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = const Color(0xFF7DD3FC).withOpacity(0.40)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _paintRealisticMoon(
    Canvas canvas,
    Offset pos,
    double r,
    (double, double, double) sProj,
    (double, double, double) mProj,
  ) {
    final rect = Rect.fromCircle(center: pos, radius: r);
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.drawCircle(pos, r, Paint()..color = const Color(0xFFD6D2C9));
    final mariaPaint = Paint()..color = const Color(0xFF8A867E).withOpacity(0.58);
    canvas.drawCircle(pos + Offset(-r * 0.25, -r * 0.15), r * 0.34, mariaPaint);
    canvas.drawCircle(pos + Offset(r * 0.22, -r * 0.08), r * 0.26, mariaPaint);
    canvas.drawCircle(pos + Offset(r * 0.05, r * 0.28), r * 0.20, mariaPaint);

    final shadowCenter = Offset(pos.dx - sProj.$1 * r * 1.05, pos.dy + sProj.$2 * r * 1.05);
    canvas.drawCircle(
      shadowCenter,
      r * 1.32,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF040714).withOpacity(0.92),
            const Color(0xFF040714).withOpacity(0.65),
            const Color(0xFF040714).withOpacity(0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: shadowCenter, radius: r * 1.32)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ObservatoryNative3DPainter old) {
    return old.yaw != yaw ||
        old.pitch != pitch ||
        old.zoom != zoom ||
        old.viewMode != viewMode ||
        old.criterion != criterion ||
        old.showVisibility != showVisibility ||
        old.selectedCountryCode != selectedCountryCode ||
        old.selectedLat != selectedLat ||
        old.selectedLon != selectedLon ||
        old.polys.length != polys.length ||
        old.celestial3d != celestial3d;
  }
}
