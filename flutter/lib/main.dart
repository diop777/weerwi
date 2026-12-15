import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';

import 'admob_service.dart';
import 'cosmic.dart';
import 'data.dart';
import 'i18n.dart';
import 'prayer_notif.dart';
import 'qibla_sensor.dart';
import 'services/adhan_player.dart';
import 'services/error_reporter.dart';
import 'services/offline_30d_cache.dart';
import 'services/pdf_exporter.dart';
import 'services/pro_billing_service.dart';
import 'services/push_client.dart';
import 'widgets/hilal_camera_modal.dart';
import 'widgets/legal_and_account_sheets.dart';
import 'widgets/observatory_3d_screen.dart';
import 'widgets/smart_alerts_and_pro.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WeerWiErrorReporter.installGlobalHandlers();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  try {
    final cfg = await Api.fetchClientConfig();
    final ads = cfg['ads'] as Map<String, dynamic>?;
    if (ads != null) {
      AdMobService.configureCadence(
        searchEvery: ads['search_interstitial_every'] as int?,
        searchCooldownSec: ads['search_interstitial_cooldown_sec'] as int?,
        tabCooldownSec: ads['tab_interstitial_cooldown_sec'] as int?,
      );
    }
  } catch (_) {}
  try {
    await WeerWiProBillingService.init();
    AdMobService.adsDisabled = WeerWiProBillingService.isPro;
  } catch (_) {}
  try {
    await AdMobService.init();
  } catch (_) {}
  runApp(const WeerWiApp());
}

class WeerWiApp extends StatelessWidget {
  const WeerWiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WeerWi • Observatoire Lunaire',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('fr'),
        Locale('en'),
        Locale('ar'),
        Locale('es'),
        Locale('pt'),
        Locale('de'),
        Locale('it'),
        Locale('tr'),
        Locale('id'),
        Locale('ru'),
        Locale('zh'),
        Locale('ja'),
        Locale('ko'),
      ],
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: kSpace,
        colorScheme: ColorScheme.fromSeed(seedColor: kGold, brightness: Brightness.dark),
      ),
      home: const HomeScreen(),
    );
  }
}

enum _AppStage { login, verifyOtp, locationPermission, ready }

enum _PhoneModal {
  none,
  dialPicker,
  langPicker,
  notifications,
  localitySearch,
  regionExplorer,
  profile,
  bulletin,
  guestRestriction,
  shareCard,
  reportSighting,
  legalInfo,
  deleteAccountConfirm,
  qiblaFinder,
  qiblaMapFullScreen,
  prayerSettings,
  lunarMonthGuide,
  hilalCamera,
  hilalPhotoViewer,
  smartAlertDetail,
  proPaywall,
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  _AppStage _stage = _AppStage.login;
  _PhoneModal _modal = _PhoneModal.none;
  bool _isSignUp = false;
  bool _loginWithPhone = true;
  bool _obscurePassword = true;
  bool _isGuest = false;
  bool _authBusy = false;

  DialCountry _dialCountry = kWestAfricaDialCodes[0];
  String? _preferredCountryCode;
  String _lang = 'fr';
  bool _langManuallyChosen = false;
  String _notifLangLabel = '';
  Map<String, dynamic>? _lunarMonthGuideData;
  bool _showNextLunarMonthInGuide = false;
  bool _isProUnlocked = false;
  bool _isLaunchProOffer = false;
  bool _launchProOfferShown = false;
  Map<String, dynamic>? _activeHilalPhotoRecord;
  Map<String, dynamic>? _smartAlertsData;
  String _activeSmartAlertKind = 'friday';

  bool get _isEn => _lang != 'fr';
  String _tr(String fr, String en) => translateUi(_lang, fr, en);
  String _tx(dynamic raw) => translateAstroText(_lang, (raw as String?) ?? '');
  String get _countryLabel => localizedCountryName(_city.countryCode, _city.country, _lang);

  void _setLanguage(String newLang) {
    if (_lang == newLang) return;
    setState(() {
      _lang = newLang;
      _langManuallyChosen = true;
    });
    if (_stage == _AppStage.ready) {
      _loadAllForCurrentCity();
    }
  }

  Widget _buildLangSwitchBadge() {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => setState(() => _modal = _PhoneModal.langPicker),
      child: Tooltip(
        message: _tr('Choisir la langue', 'Select language'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kCyan.withOpacity(0.55)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.translate_rounded, size: 12, color: kCyan),
              const SizedBox(width: 3),
              Text(
                _lang.toUpperCase(),
                style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w900),
              ),
              const SizedBox(width: 1),
              const Icon(Icons.expand_more_rounded, size: 13, color: kCyan),
            ],
          ),
        ),
      ),
    );
  }

  final TextEditingController _firstNameCtrl = TextEditingController();
  final TextEditingController _lastNameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _otpCtrl = TextEditingController();
  final TextEditingController _countrySearchCtrl = TextEditingController();
  final TextEditingController _localitySearchCtrl = TextEditingController();
  final TextEditingController _regionFilterCtrl = TextEditingController();
  final ScrollController _mainScrollCtrl = ScrollController();

  // État Recherche Universelle (Villages, Quartiers, Communes) & Explorateur Régional
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _searchResults = [];
  bool _searchingLocalities = false;
  Map<String, dynamic>? _evaluatedLocality;
  bool _evaluatingLocality = false;
  Map<String, dynamic>? _exploringRegion;
  bool _loadingRegionExplore = false;
  String _selectedDeptFilter = 'ALL';
  String _selectedKindFilter = 'ALL';

  List<DialCountry> _worldCountries = kWestAfricaDialCodes;
  String _continentFilter = 'ALL';

  // État Étude Scientifique Mondiale (Top 5 Pays & 5 Continents) & Notifications Abonnés
  int _worldDayOffset = 0;
  Map<String, dynamic>? _worldTop5Data;
  bool _loadingWorldTop5 = false;
  bool _notifSubscribed = true;
  bool _weatherNotifSubscribed = true;
  bool _notifUnread = true;
  List<Map<String, dynamic>> _notifFeed = [];
  bool _loadingNotifFeed = false;
  Map<String, dynamic>? _activePushBanner;

  String? _authIdentity;
  String? _userFullName;
  String? _pendingContact;
  String _pendingChannel = 'sms';
  String? _otpPreviewCode;
  String? _authError;

  City _city = kDefaultCountryCities[0];
  List<City> _countryCities = kDefaultCountryCities;
  int _regionCount = 14;
  int _tab = 0; // 0: Ce soir, 1: Calendrier, 2: Ramadan, 3: Régions
  bool _phoneMode = true;
  bool _gpsLoading = false;

  // État Onglet 0 (Ce soir)
  DateTime _date = DateTime.now();
  Map<String, dynamic>? _eveningData;
  bool _loadingEvening = false;
  String? _errorEvening;

  // État Onglet 1 (Calendrier mensuel)
  int _calYear = DateTime.now().year;
  int _calMonth = DateTime.now().month;
  Map<String, dynamic>? _monthData;
  bool _loadingMonth = false;
  String? _errorMonth;
  Map<String, dynamic>? _selectedDayData;

  // État Onglet 2 (Hilal & Ramadan)
  int _targetHijriMonth = 9;
  Map<String, dynamic>? _hilalData;
  bool _loadingHilal = false;
  String? _errorHilal;

  // État Onglet 3 (Régions du pays de l'utilisateur)
  int _regionHijriMonth = 9;
  int _regionDayOffset = 1;
  Map<String, dynamic>? _regionsData;
  bool _loadingRegions = false;
  String? _errorRegions;

  late final AnimationController _float;
  late final AnimationController _orbit;
  late final AnimationController _pulse;
  late final AnimationController _marqueeCtrl;
  final GlobalKey _tickerUnitKey = GlobalKey();
  final GlobalKey _shareCardKey = GlobalKey();

  // Capteurs mobiles natifs (boussole magnétique), mode hors-ligne, signalements communautaires & légal
  double? _compassHeading;
  StreamSubscription<CompassEvent>? _compassSub;
  bool _offlineMode = false;
  List<Map<String, dynamic>> _sightings = [];
  bool _submittingSighting = false;
  Map<String, dynamic>? _lastSightingResult;
  final TextEditingController _sightingNoteCtrl = TextEditingController();
  String _sightingMethod = 'naked_eye';
  String _legalMode = 'privacy';
  bool _nightVisionMode = false;
  bool _switchingCountryFromProfile = false;
  bool _wasQiblaAligned = false;
  bool _compassPermissionRequested = false;
  int _qiblaMode = 0; // 0: Boussole directe, 1: Soleil/Lune (sans boussole), 2: Carte rue → Mecque (sans boussole)
  int _qiblaMapZoom = 17; // Zoom rues & immeubles en plein écran (15..18)
  double? _qiblaLiveLat;
  double? _qiblaLiveLon;
  bool _qiblaLocating = false;
  bool _qiblaSatellite = false;
  Map<String, dynamic>? _qiblaLandmarksData;
  bool _loadingQiblaLandmarks = false;
  String? _selectedQiblaPoiName;
  String _prayerMethod = 'auto';
  int _prayerLeadMin = 0;
  String _prayerSound = 'adhan_makkah';
  bool _prayerFajrSpecial = true;
  String? _lastTriggeredAdhanSlot;
  String? _liveRingingPrayerLabel;
  bool _downloadingPrayerPdf = false;
  int _tabSwitchCount = 0;
  Map<String, bool> _prayerAlarms = {
    'fajr': true,
    'dhuhr': false,
    'asr': false,
    'maghrib': true,
    'isha': false,
  };
  DateTime _nowUtc = DateTime.now().toUtc();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _float = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat();
    _orbit = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
      ..repeat(reverse: true);
    _marqueeCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 16))..repeat();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _stage != _AppStage.ready) return;
      final nowU = DateTime.now().toUtc();
      if (_tab == 0 || _tab == 2) {
        setState(() => _nowUtc = nowU);
      } else {
        _nowUtc = nowU;
      }
      _checkLiveInAppAdhanAlarm(nowU);
    });
    _loadWorldCountries();
    _initNativeSensorsAndPush();
    _loadPrayerSettings();
    _restoreSavedSession();
    _isProUnlocked = WeerWiProBillingService.isPro;
    AdMobService.adsDisabled = _isProUnlocked;
    WeerWiProBillingService.init().then((_) {
      if (!mounted) return;
      final isPro = WeerWiProBillingService.isPro;
      AdMobService.adsDisabled = isPro;
      setState(() {
        _isProUnlocked = isPro;
        if (_stage == _AppStage.ready) {
          _maybeShowLaunchProOfferOnHomeEntry();
        }
      });
    });
    PrayerReminderService.onNotificationTap = (payload) {
      if (!mounted) return;
      if (payload == 'lunar_month_guide') {
        final g = _lunarMonthGuideData ?? (_eveningData?['lunar_month_guide'] as Map<String, dynamic>?);
        if (g != null) _openLunarMonthGuideWithAd(g);
      } else if (payload == 'friday_guide') {
        _openSmartAlertWithAd('friday');
      } else if (payload == 'eclipse_guide') {
        _openSmartAlertWithAd('eclipse');
      } else if (payload == 'ramadan_suhoor_iftar') {
        _openSmartAlertWithAd('ramadan_suhoor_iftar');
      } else if (payload == 'hilal_window_open') {
        _openSmartAlertWithAd('hilal_window');
      }
    };
  }

  Future<void> _openSmartAlertWithAd(String kind) async {
    final labels = {
      'friday': _tr('Joumou’a', 'Jumu’ah'),
      'eclipse': _tr('Éclipse', 'Eclipse'),
      'ramadan_suhoor_iftar': _tr('Suhoor & Iftar', 'Suhoor & Iftar'),
      'hilal_window': _tr('Ciel Ouest Hilal', 'West Sky Hilal'),
    };
    await AdMobService.showInterstitialThen(
      context,
      lang: _lang,
      nextLabel: labels[kind] ?? 'WeerWi',
      bypassCooldown: true,
      onContinue: () {
        if (!mounted) return;
        setState(() {
          _activeSmartAlertKind = kind;
          _modal = _PhoneModal.smartAlertDetail;
        });
      },
    );
  }

  Future<void> _openLunarMonthGuideWithAd(Map<String, dynamic> guide, {bool startOnNext = false}) async {
    final mName = (guide['hijri_month_name'] as String?) ?? _tr('Mois lunaire', 'Lunar month');
    await AdMobService.showInterstitialThen(
      context,
      lang: _lang,
      nextLabel: mName,
      bypassCooldown: true,
      onContinue: () {
        if (!mounted) return;
        setState(() {
          _lunarMonthGuideData = guide;
          _showNextLunarMonthInGuide = startOnNext;
          _modal = _PhoneModal.lunarMonthGuide;
        });
      },
    );
  }

  void _onCompassHeading(double h) {
    if (!mounted || h.isNaN || h.isInfinite) return;
    final norm = ((h % 360) + 360) % 360;
    final qDeg = toD((_eveningData?['qibla'] as Map<String, dynamic>?)?['bearing_deg']);
    if (_modal == _PhoneModal.qiblaFinder && qDeg != null) {
      final delta = ((qDeg - norm + 540) % 360) - 180;
      final nowAligned = delta.abs() <= 6.0;
      if (nowAligned && !_wasQiblaAligned && !kIsWeb) {
        HapticFeedback.mediumImpact();
      }
      _wasQiblaAligned = nowAligned;
    }
    setState(() => _compassHeading = norm);
  }

  Future<void> _initNativeSensorsAndPush() async {
    if (kIsWeb) {
      // Capteur matériel Web (deviceorientationabsolute / deviceorientation / AbsoluteOrientationSensor)
      QiblaWebSensor.start(_onCompassHeading);
      return;
    }
    try {
      _compassSub = FlutterCompass.events?.listen((ev) {
        if (ev.heading != null) {
          _onCompassHeading(ev.heading!);
        }
      });
    } catch (_) {}
    try {
      await WeerWiPushClient.initAndRegister(
        subscriberId: _authIdentity ?? 'device_${_city.countryCode}',
        countryCode: _city.countryCode,
        lang: _lang,
        lat: _city.lat,
        lon: _city.lon,
        city: _city.name,
      );
      FirebaseMessaging.onMessage.listen((msg) {
        if (!mounted) return;
        final notif = msg.notification;
        if (notif != null) {
          _triggerPushPreview({
            'title': notif.title ?? 'WeerWi',
            'body': notif.body ?? '',
            'category': (msg.data['category'] as String?) ?? 'country_weather_daily',
            'level': 'good',
          });
        }
      });
    } catch (_) {}
  }

  void _checkLiveInAppAdhanAlarm(DateTime nowUtc) {
    final p = (_eveningData?['prayers'] as Map<String, dynamic>?) ?? const {};
    if (p.isEmpty || _prayerSound == 'silent') return;
    final cityClock = nowUtc.add(Duration(minutes: (_city.tz * 60.0).round()));
    final targetClock = cityClock.add(Duration(minutes: _prayerLeadMin));
    final hhmm =
        '${targetClock.hour.toString().padLeft(2, '0')}:${targetClock.minute.toString().padLeft(2, '0')}';
    final dayTag = '${cityClock.year}-${cityClock.month}-${cityClock.day}';

    const labels = {
      'fajr': 'Fajr',
      'dhuhr': 'Dhuhr',
      'asr': 'Asr',
      'maghrib': 'Maghrib',
      'isha': 'Isha',
    };
    for (final entry in labels.entries) {
      if (_prayerAlarms[entry.key] != true) continue;
      if (p[entry.key] == hhmm) {
        final slotKey = '${dayTag}_${entry.key}_$hhmm';
        if (_lastTriggeredAdhanSlot == slotKey) return;
        _lastTriggeredAdhanSlot = slotKey;
        final voice = findMuezzinById(_prayerSound);
        setState(() {
          _liveRingingPrayerLabel = '${entry.value} ($hhmm) • ${voice.title(_lang)}';
        });
        WeerWiAdhanPlayer.play(
          _prayerSound,
          isFajrPrayer: entry.key == 'fajr',
          fajrSpecial: _prayerFajrSpecial,
          onStateChanged: () {
            if (!mounted) return;
            if (!WeerWiAdhanPlayer.isPlaying) {
              setState(() => _liveRingingPrayerLabel = null);
            } else {
              setState(() {});
            }
          },
        );
        return;
      }
    }
  }

  Future<void> _loadPrayerSettings() async {
    final s = await PrayerReminderService.loadSettings();
    if (!mounted) return;
    setState(() {
      _prayerMethod = (s['method'] as String?) ?? 'auto';
      _prayerLeadMin = (s['lead_minutes'] as int?) ?? 0;
      _prayerSound = normalizeMuezzinId(s['sound'] as String?);
      _prayerFajrSpecial = (s['fajr_special'] as bool?) ?? true;
      _prayerAlarms = Map<String, bool>.from((s['enabled'] as Map?) ?? _prayerAlarms);
    });
  }

  Future<void> _saveAndSyncPrayerSettings({bool reloadEvening = false}) async {
    await PrayerReminderService.saveSettings(
      method: _prayerMethod,
      leadMinutes: _prayerLeadMin,
      sound: _prayerSound,
      fajrSpecial: _prayerFajrSpecial,
      enabled: _prayerAlarms,
    );
    final p = (_eveningData?['prayers'] as Map<String, dynamic>?) ?? {};
    if (p.isNotEmpty) {
      await PrayerReminderService.syncNativeAlarms(
        prayers: p,
        enabled: _prayerAlarms,
        leadMinutes: _prayerLeadMin,
        cityName: _city.name,
        lang: _lang,
        lat: _city.lat,
        lon: _city.lon,
        utcOffsetHours: _city.tz,
        method: _prayerMethod,
        countryCode: _city.countryCode,
        sound: _prayerSound,
        fajrSpecial: _prayerFajrSpecial,
      );
    }
    if (reloadEvening) {
      await _loadEvening();
    }
  }

  /// Affiche la page plein écran WeerWi Pro juste avant l'interface d'accueil
  /// (après création de compte, connexion, mode invité + localisation, ou ouverture d'une session enregistrée)
  /// tant que l'utilisateur n'a pas encore activé WeerWi Pro.
  void _maybeShowLaunchProOfferOnHomeEntry() {
    if (!WeerWiProBillingService.isPro && !_launchProOfferShown) {
      _launchProOfferShown = true;
      _isLaunchProOffer = true;
      _modal = _PhoneModal.proPaywall;
    }
  }

  Future<void> _restoreSavedSession() async {
    final sess = await LocalCache.loadSession();
    if (!mounted || sess == null) return;
    final rawCity = sess['city'] as Map<String, dynamic>?;
    if (rawCity == null) return;
    final savedCity = City.fromJson(rawCity);
    final savedLang = (sess['lang'] as String?) ?? langForCountry(savedCity.countryCode);
    setState(() {
      _authIdentity = sess['identity'] as String?;
      _userFullName = sess['full_name'] as String?;
      _isGuest = (sess['is_guest'] as bool?) ?? false;
      _city = savedCity;
      _lang = savedLang;
      _stage = _AppStage.ready;
      _maybeShowLaunchProOfferOnHomeEntry();
    });
    _loadAllForCurrentCity();
  }

  Future<void> _loadWorldCountries() async {
    try {
      final list = await Api.countries();
      if (mounted && list.isNotEmpty) {
        setState(() => _worldCountries = list);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _otpCtrl.dispose();
    _countrySearchCtrl.dispose();
    _localitySearchCtrl.dispose();
    _regionFilterCtrl.dispose();
    _sightingNoteCtrl.dispose();
    _compassSub?.cancel();
    if (kIsWeb) QiblaWebSensor.stop();
    _clockTimer?.cancel();
    _searchDebounce?.cancel();
    _mainScrollCtrl.dispose();
    _float.dispose();
    _orbit.dispose();
    _pulse.dispose();
    _marqueeCtrl.dispose();
    super.dispose();
  }

  void _switchTab(int newTab) {
    if (newTab != _tab) {
      _tabSwitchCount++;
      if (_tabSwitchCount % 4 == 0) {
        AdMobService.maybeShowInterstitial();
      }
    }
    setState(() => _tab = newTab);
    if (_mainScrollCtrl.hasClients) {
      _mainScrollCtrl.jumpTo(0);
    }
  }

  // ─────────────────────────── Étape 1 : Connexion / Création de Compte ───────────────────────────
  Future<void> _submitAuthForm() async {
    setState(() => _authError = null);

    final firstName = _firstNameCtrl.text.trim();
    final lastName = _lastNameCtrl.text.trim();
    final pass = _passCtrl.text.trim();

    if (_isSignUp && (firstName.isEmpty || lastName.isEmpty)) {
      setState(() => _authError = _tr(
            'Veuillez renseigner votre prénom et votre nom.',
            'Please enter your first and last name.',
          ));
      return;
    }

    String contact;
    String channel;
    if (_loginWithPhone) {
      final rawPhone = _phoneCtrl.text.trim();
      if (rawPhone.length < 5) {
        setState(() => _authError = _tr(
              'Veuillez saisir un numéro de téléphone valide.',
              'Please enter a valid phone number.',
            ));
        return;
      }
      contact = '${_dialCountry.dial} $rawPhone';
      channel = 'sms';
      _preferredCountryCode = _dialCountry.code;
      _lang = langForCountry(_dialCountry.code);
    } else {
      final email = _emailCtrl.text.trim();
      if (email.isEmpty || !email.contains('@')) {
        setState(() => _authError = _tr(
              'Veuillez saisir une adresse e-mail valide.',
              'Please enter a valid email address.',
            ));
        return;
      }
      contact = email;
      channel = 'email';
      _preferredCountryCode = null;
    }

    if (pass.length < 4) {
      setState(() => _authError = _tr(
            'Veuillez définir un mot de passe (4 caractères min.).',
            'Please set a password (at least 4 characters).',
          ));
      return;
    }

    if (_isSignUp) {
      setState(() => _authBusy = true);
      try {
        final res = await Api.sendOtp(
          firstName: firstName,
          lastName: lastName,
          contact: contact,
          channel: channel,
        );
        if (!mounted) return;
        setState(() {
          _pendingContact = contact;
          _pendingChannel = channel;
          _otpPreviewCode = (res['code_preview'] as String?) ?? '';
          _userFullName = '$firstName $lastName';
          _otpCtrl.clear();
          _stage = _AppStage.verifyOtp;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _authError = _tr(
              "Impossible d'envoyer le code de vérification.",
              'Unable to send the verification code.',
            ));
      } finally {
        if (mounted) setState(() => _authBusy = false);
      }
    } else {
      if (!_loginWithPhone) {
        try {
          await FirebaseAuth.instance.signInWithEmailAndPassword(email: contact, password: pass);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _isGuest = false;
        _authIdentity = contact;
        _stage = _AppStage.locationPermission;
      });
    }
  }

  Future<void> _verifyOtpCode() async {
    setState(() => _authError = null);
    final code = _otpCtrl.text.trim();
    if (code.length < 4) {
      setState(() => _authError = _tr(
            'Veuillez saisir le code à 6 chiffres reçu.',
            'Please enter the 6-digit verification code.',
          ));
      return;
    }
    setState(() => _authBusy = true);
    try {
      await Api.verifyOtp(contact: _pendingContact ?? '', code: code);
      if (!_loginWithPhone && _pendingContact != null) {
        try {
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: _pendingContact!,
            password: _passCtrl.text.trim(),
          );
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _isGuest = false;
        _authIdentity = _pendingContact;
        _stage = _AppStage.locationPermission;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _authError = _tr(
            'Code de vérification incorrect.',
            'Incorrect verification code.',
          ));
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _resendOtpCode() async {
    setState(() {
      _authBusy = true;
      _authError = null;
    });
    try {
      final res = await Api.sendOtp(
        firstName: _firstNameCtrl.text.trim(),
        lastName: _lastNameCtrl.text.trim(),
        contact: _pendingContact ?? '',
        channel: _pendingChannel,
      );
      if (!mounted) return;
      setState(() => _otpPreviewCode = (res['code_preview'] as String?) ?? '');
    } catch (_) {
      if (!mounted) return;
      setState(() => _authError = _tr(
            'Impossible de renvoyer le code.',
            'Unable to resend the verification code.',
          ));
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _submitAppleLogin() async {
    setState(() => _authError = null);
    try {
      final provider = OAuthProvider('apple.com');
      await FirebaseAuth.instance.signInWithProvider(provider);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _isGuest = false;
      _preferredCountryCode = null;
      _authIdentity = 'Compte Apple';
      _stage = _AppStage.locationPermission;
    });
  }

  void _continueAsGuest() {
    setState(() {
      _authError = null;
      _isGuest = true;
      _authIdentity = null;
      _userFullName = null;
      _preferredCountryCode = null;
      _stage = _AppStage.locationPermission;
    });
  }

  // ─────────────────────────── Étape 3 : Autorisation GPS & Adaptation au Pays ───────────────────────────
  Future<void> _authorizeAndDetectGps() async {
    setState(() => _gpsLoading = true);
    try {
      double? nativeLat;
      double? nativeLon;
      // Sur mobile natif (Android/iOS), utilise le vrai capteur GPS du téléphone
      if (!kIsWeb && _preferredCountryCode == null) {
        try {
          var perm = await Geolocator.checkPermission();
          if (perm == LocationPermission.denied) {
            perm = await Geolocator.requestPermission();
          }
          if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
            final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
            ).timeout(const Duration(seconds: 8));
            nativeLat = pos.latitude;
            nativeLon = pos.longitude;
          }
        } catch (_) {}
      }
      final targetLang = _preferredCountryCode != null ? langForCountry(_preferredCountryCode!) : null;
      final info = await Api.gpsLocate(
        lat: nativeLat,
        lon: nativeLon,
        countryCode: _preferredCountryCode,
        lang: targetLang,
      );
      if (!mounted) return;
      final detected = City.fromJson(info);
      final autoLang = langForCountry(detected.countryCode);
      final rawCities = (info['country_cities'] as List?) ?? [];
      final parsedCities = rawCities.isNotEmpty
          ? rawCities.cast<Map<String, dynamic>>().map(City.fromJson).toList()
          : kDefaultCountryCities;
      setState(() {
        _city = detected;
        _lang = autoLang;
        _langManuallyChosen = false;
        _notifUnread = true;
        _countryCities = parsedCities;
        _regionCount = (info['region_count'] as int?) ?? 14;
        _stage = _AppStage.ready;
        _maybeShowLaunchProOfferOnHomeEntry();
      });
      if (!_isGuest && (_authIdentity ?? '').isNotEmpty) {
        Api.loginAccount(
          contact: _authIdentity!,
          password: _passCtrl.text,
          firstName: _userFullName ?? '',
          countryCode: detected.countryCode,
        ).catchError((_) => <String, dynamic>{});
        LocalCache.saveSession(
          identity: _authIdentity!,
          fullName: _userFullName ?? '',
          isGuest: false,
          city: detected,
          lang: autoLang,
        );
      }
      _loadAllForCurrentCity();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _city = kDefaultCountryCities[0];
        _lang = langForCountry(_city.countryCode);
        _countryCities = kDefaultCountryCities;
        _regionCount = 14;
        _stage = _AppStage.ready;
        _maybeShowLaunchProOfferOnHomeEntry();
      });
      _loadAllForCurrentCity();
    } finally {
      if (mounted) setState(() => _gpsLoading = false);
    }
  }

  void _selectCity(City c) {
    setState(() => _city = c);
    _loadAllForCurrentCity();
  }

  void _openLocalitySearch() {
    setState(() {
      _modal = _PhoneModal.localitySearch;
      _evaluatedLocality = null;
    });
    if (_searchResults.isEmpty) {
      _runLocalitySearch(_localitySearchCtrl.text);
    }
  }

  void _onLocalitySearchChanged(String q) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 280), () {
      _runLocalitySearch(q);
    });
  }

  Future<void> _runLocalitySearch(String query) async {
    setState(() => _searchingLocalities = true);
    try {
      final res = await Api.searchLocalities(
        query: query,
        countryCode: _city.countryCode,
        lang: _lang,
        limit: 35,
      );
      if (mounted) {
        setState(() {
          _searchResults = ((res['results'] as List?) ?? []).cast<Map<String, dynamic>>();
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _searchingLocalities = false);
    }
  }

  Future<void> _onLocalitySearchSubmitted(String query) async {
    _searchDebounce?.cancel();
    final q = query.trim();
    if (q.isEmpty) return;
    if (_searchResults.isEmpty || _searchingLocalities) {
      await _runLocalitySearch(q);
    }
    if (!mounted || _searchResults.isEmpty) return;
    final topLoc = _searchResults.first;
    final locName = (topLoc['name'] as String?) ?? q;
    await AdMobService.showInterstitialThen(
      context,
      lang: _lang,
      nextLabel: locName,
      bypassCooldown: true,
      onContinue: () {
        if (mounted) _evaluateSearchedLocality(topLoc);
      },
    );
  }

  Future<void> _openLocalityWithAd(Map<String, dynamic> loc) async {
    final locName = (loc['name'] as String?) ?? '';
    await AdMobService.showInterstitialThen(
      context,
      lang: _lang,
      nextLabel: locName,
      bypassCooldown: true,
      onContinue: () {
        if (mounted) _evaluateSearchedLocality(loc);
      },
    );
  }

  Future<void> _evaluateSearchedLocality(Map<String, dynamic> loc) async {
    setState(() {
      _evaluatingLocality = true;
      _evaluatedLocality = null;
    });
    try {
      final res = await Api.evaluateLocality(
        name: (loc['name'] as String?) ?? '',
        lat: toD(loc['lat']) ?? _city.lat,
        lon: toD(loc['lon']) ?? _city.lon,
        countryCode: (loc['country_code'] as String?) ?? _city.countryCode,
        region: (loc['region'] as String?) ?? '',
        department: (loc['department'] as String?) ?? '',
        kind: (loc['type'] as String?) ?? 'Village',
        date: _date,
        hijriMonth: _regionHijriMonth,
        dayOffset: _regionDayOffset,
        tz: toD(loc['tz']) ?? _city.tz,
        lang: _lang,
      );
      if (mounted) {
        setState(() => _evaluatedLocality = res);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _evaluatingLocality = false);
    }
  }

  void _openRegionExplorer(Map<String, dynamic> reg, {String deptFilter = 'ALL'}) {
    _regionFilterCtrl.clear();
    final existingLocs = (reg['localities'] as List?) ?? [];
    final needsLiveEnrichment = existingLocs.length < 18;
    setState(() {
      _exploringRegion = reg;
      _selectedDeptFilter = deptFilter;
      _selectedKindFilter = 'ALL';
      _loadingRegionExplore = needsLiveEnrichment;
      _modal = _PhoneModal.regionExplorer;
    });
    if (needsLiveEnrichment) {
      _enrichRegionLive(reg);
    }
  }

  Future<void> _enrichRegionLive(Map<String, dynamic> reg) async {
    final regName = (reg['region'] as String?) ?? '';
    try {
      final enriched = await Api.exploreRegion(
        countryCode: _city.countryCode,
        region: regName,
        date: _date,
        hijriMonth: _regionHijriMonth,
        dayOffset: _regionDayOffset,
        lang: _lang,
      );
      if (mounted && _modal == _PhoneModal.regionExplorer && (_exploringRegion?['region'] == regName)) {
        setState(() {
          _exploringRegion = enriched;
          final depts = ((enriched['departments'] as List?) ?? []).cast<Map<String, dynamic>>();
          final deptExists = depts.any((d) => d['department'] == _selectedDeptFilter);
          if (_selectedDeptFilter != 'ALL' && !deptExists) {
            _selectedDeptFilter = 'ALL';
          }
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRegionExplore = false);
    }
  }

  void _jumpToLocalityInObservatory(Map<String, dynamic> l, {String? fallbackRegion, String? overrideDateIso}) {
    final chosen = City(
      (l['name'] as String?) ?? _city.name,
      _countryLabel,
      (l['flag'] as String?) ?? _city.flag,
      toD(l['lat']) ?? _city.lat,
      toD(l['lon']) ?? _city.lon,
      toD(l['tz']) ?? _city.tz,
      (l['country_code'] as String?) ?? _city.countryCode,
      (l['region'] as String?) ?? fallbackRegion ?? _city.region,
    );
    final parsedDate = DateTime.tryParse(overrideDateIso ?? (l['date'] as String?) ?? '');
    setState(() {
      _city = chosen;
      if (parsedDate != null) {
        _date = parsedDate;
        _calYear = parsedDate.year;
        _calMonth = parsedDate.month;
      }
      _modal = _PhoneModal.none;
    });
    _switchTab(0);
    _loadEvening();
    _loadMonth();
    _loadHilal();
  }

  void _loadAllForCurrentCity() {
    // Réinitialise les coordonnées & repères Qibla pour s'adapter immédiatement au nouveau pays/ville sélectionné
    _qiblaLiveLat = null;
    _qiblaLiveLon = null;
    _qiblaLandmarksData = null;
    _selectedQiblaPoiName = null;
    _loadEvening();
    _loadMonth();
    _loadHilal();
    _loadRegions();
    _loadWorldTop5();
    _loadNotificationsFeed();
    _loadSightings();
  }

  Future<void> _loadSightings() async {
    try {
      final res = await Api.sightings(countryCode: _city.countryCode, limit: 15);
      if (mounted) {
        setState(() {
          _sightings = ((res['sightings'] as List?) ?? []).cast<Map<String, dynamic>>();
        });
      }
    } catch (_) {}
  }

  Future<void> _submitCommunitySighting() async {
    setState(() {
      _submittingSighting = true;
      _lastSightingResult = null;
    });
    try {
      final reporter = (_userFullName != null && _userFullName!.trim().isNotEmpty)
          ? _userFullName!.trim()
          : (_authIdentity != null ? _maskedIdentity(_authIdentity) : _tr('Observateur', 'Observer'));
      final res = await Api.reportSighting(
        reporter: reporter,
        city: _city,
        date: _date,
        method: _sightingMethod,
        notes: _sightingNoteCtrl.text.trim(),
        lang: _lang,
      );
      if (mounted) {
        setState(() {
          _lastSightingResult = res;
          _sightingNoteCtrl.clear();
        });
        _loadSightings();
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _submittingSighting = false);
    }
  }

  Future<void> _deleteCurrentAccount() async {
    final id = _authIdentity;
    if (id != null && id.isNotEmpty) {
      try {
        await Api.deleteAccount(id);
      } catch (_) {}
    }
    try {
      await FirebaseAuth.instance.currentUser?.delete();
    } catch (_) {}
    await LocalCache.clearSession();
    if (!mounted) return;
    setState(() {
      _modal = _PhoneModal.none;
      _authIdentity = null;
      _userFullName = null;
      _isGuest = false;
      _stage = _AppStage.login;
    });
  }

  Future<void> _shareVisualCard() async {
    final d = _eveningData;
    final phase = _tx(d?['phase']);
    final badge = _tx(d?['badge_text']);
    final sunset = d?['sunset'] ?? '—';
    final moonset = d?['moonset'] ?? '—';
    final shareText = '🌙 WeerWi • ${_city.flag} ${_city.name}, $_countryLabel\n'
        '📅 ${frDate(_date, weekday: true, lang: _lang)}\n'
        '✨ $phase — $badge\n'
        '🌅 ${_tr('Coucher Soleil', 'Sunset')}: $sunset  •  🌙 ${_tr('Coucher Lune', 'Moonset')}: $moonset\n'
        'NASA JPL DE421 · Yallop & Odeh';
    try {
      final boundary = _shareCardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null && !kIsWeb) {
        final image = await boundary.toImage(pixelRatio: 2.5);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final bytes = byteData.buffer.asUint8List();
          await Share.shareXFiles(
            [XFile.fromData(bytes, name: 'weerwi_hilal.png', mimeType: 'image/png')],
            text: shareText,
          );
          return;
        }
      }
      await Share.share(shareText);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: shareText));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_tr('Carte texte copiée pour partage !', 'Share card text copied!'))),
        );
      }
    }
  }

  Future<void> _loadWorldTop5() async {
    setState(() => _loadingWorldTop5 = true);
    try {
      final res = await Api.worldTop5(
        date: _date,
        hijriMonth: _targetHijriMonth,
        dayOffset: _worldDayOffset,
        lang: _lang,
      );
      if (mounted) {
        setState(() => _worldTop5Data = res);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingWorldTop5 = false);
    }
  }

  Future<void> _loadNotificationsFeed() async {
    setState(() => _loadingNotifFeed = true);
    try {
      // Par défaut, laisse le serveur choisir automatiquement la langue officielle du pays (13 langues mondiales).
      // Si l'utilisateur a manuellement forcé FR/EN dans le sélecteur, on respecte son choix.
      final res = await Api.notificationsFeed(
        lang: _langManuallyChosen ? _lang : null,
        city: _city,
        date: _date,
      );
      final alerts = ((res['alerts'] as List?) ?? []).cast<Map<String, dynamic>>();
      final nLangName = (res['notification_lang_name'] as String?) ?? '';
      if (mounted) {
        setState(() {
          _notifFeed = alerts;
          if (nLangName.isNotEmpty) _notifLangLabel = nLangName;
        });
        // Déclenche automatiquement une notification système push discrète aux abonnés (1 fois par session)
        if (_notifSubscribed && _notifUnread && alerts.isNotEmpty) {
          _notifUnread = false;
          final preferred = alerts.firstWhere(
            (a) {
              final cat = (a['category'] as String?) ?? '';
              final isWeather = cat.startsWith('country_weather');
              if (isWeather && !_weatherNotifSubscribed) return false;
              return true;
            },
            orElse: () => alerts.first,
          );
          Future.delayed(const Duration(milliseconds: 2200), () {
            if (mounted &&
                _stage == _AppStage.ready &&
                _modal == _PhoneModal.none &&
                _notifSubscribed &&
                _activePushBanner == null) {
              _triggerPushPreview(preferred);
            }
          });
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingNotifFeed = false);
    }
  }

  List<String> _currentNotificationTopics() => [
        'world_top5_hilal',
        if (_weatherNotifSubscribed) 'country_weather_daily',
        if (_weatherNotifSubscribed) 'country_weather_warning',
        'sunset_observation_reminder',
        'astronomical_conjunction',
        'national_sentinel',
        'weather_turbulence',
        'white_days_full_moon',
      ];

  Future<void> _toggleNotificationSubscription(bool value) async {
    setState(() => _notifSubscribed = value);
    try {
      await Api.subscribeNotifications(
        subscriberId: _authIdentity ?? 'device_${_city.countryCode}',
        countryCode: _city.countryCode,
        lang: _lang,
        enabled: value,
        topics: _currentNotificationTopics(),
      );
    } catch (_) {}
  }

  Future<void> _toggleWeatherNotificationSubscription(bool value) async {
    setState(() => _weatherNotifSubscribed = value);
    try {
      await Api.subscribeNotifications(
        subscriberId: _authIdentity ?? 'device_${_city.countryCode}',
        countryCode: _city.countryCode,
        lang: _lang,
        enabled: _notifSubscribed,
        topics: _currentNotificationTopics(),
      );
    } catch (_) {}
  }

  void _triggerPushPreview(Map<String, dynamic> notif) {
    if (_modal == _PhoneModal.proPaywall) return;
    setState(() {
      _activePushBanner = notif;
      _notifUnread = false;
      _modal = _PhoneModal.none;
    });
    Future.delayed(const Duration(seconds: 7), () {
      if (mounted && _activePushBanner == notif) {
        setState(() => _activePushBanner = null);
      }
    });
  }

  Future<void> _loadEvening() async {
    setState(() {
      _loadingEvening = true;
      _errorEvening = null;
    });
    final cacheKey = 'evening_${_city.countryCode}_${_city.name}_${isoDate(_date)}';
    try {
      final res = await Api.evening(_city, _date, lang: _lang, prayerMethod: _prayerMethod);
      final isOfflineRes = res['offline_mode'] == true;
      if (!isOfflineRes) {
        await LocalCache.putJson(cacheKey, res);
      }
      if (mounted) {
        final lmGuide = res['lunar_month_guide'] as Map<String, dynamic>?;
        final smartAl = res['smart_alerts'] as Map<String, dynamic>?;
        setState(() {
          _eveningData = res;
          _offlineMode = isOfflineRes;
          if (lmGuide != null) _lunarMonthGuideData = lmGuide;
          if (smartAl != null) _smartAlertsData = smartAl;
        });
        if (lmGuide != null) {
          final sched = ((lmGuide['scheduled_notifications'] as List?) ?? const []).cast<Map<String, dynamic>>();
          if (sched.isNotEmpty) {
            unawaited(PrayerReminderService.scheduleLunarMonthNotifications(
              items: sched,
              utcOffsetHours: _city.tz,
            ));
          }
        }
        if (smartAl != null) {
          final schedSmart = ((smartAl['scheduled_notifications'] as List?) ?? const []).cast<Map<String, dynamic>>();
          if (schedSmart.isNotEmpty) {
            unawaited(PrayerReminderService.scheduleSmartSpiritualNotifications(
              items: schedSmart,
              utcOffsetHours: _city.tz,
            ));
          }
        }
        unawaited(Offline30DayCache.sync30Days(
          city: _city,
          prayerMethod: _prayerMethod,
          lunarMonthGuide: lmGuide,
          smartAlerts: smartAl,
        ));
      }
      final prayersMap = (res['prayers'] as Map<String, dynamic>?) ?? {};
      if (prayersMap.isNotEmpty) {
        unawaited(PrayerReminderService.syncNativeAlarms(
          prayers: prayersMap,
          enabled: _prayerAlarms,
          leadMinutes: _prayerLeadMin,
          cityName: _city.name,
          lang: _lang,
          lat: _city.lat,
          lon: _city.lon,
          utcOffsetHours: _city.tz,
          method: _prayerMethod,
          countryCode: _city.countryCode,
          sound: _prayerSound,
          fajrSpecial: _prayerFajrSpecial,
        ));
      }
    } catch (_) {
      final cached = await LocalCache.getJson(cacheKey);
      if (mounted) {
        if (cached != null) {
          setState(() {
            _eveningData = cached;
            _offlineMode = true;
          });
        } else {
          setState(() => _errorEvening = _tr(
                'Impossible de charger les données de la soirée.',
                'Unable to load evening data.',
              ));
        }
      }
    } finally {
      if (mounted) setState(() => _loadingEvening = false);
    }
  }

  Future<void> _loadMonth() async {
    setState(() {
      _loadingMonth = true;
      _errorMonth = null;
    });
    final cacheKey = 'month_${_city.countryCode}_${_city.name}_${_calYear}_$_calMonth';
    try {
      final res = await Api.month(_city, _calYear, _calMonth, lang: _lang);
      await LocalCache.putJson(cacheKey, res);
      if (mounted) {
        setState(() {
          _monthData = res;
          _offlineMode = false;
          final days = (res['days'] as List?) ?? [];
          if (days.isNotEmpty) {
            final todayIso = isoDate(_date);
            _selectedDayData = days.cast<Map<String, dynamic>>().firstWhere(
                  (d) => d['date'] == todayIso,
                  orElse: () => days.first as Map<String, dynamic>,
                );
          }
        });
      }
    } catch (_) {
      final cached = await LocalCache.getJson(cacheKey);
      if (mounted) {
        if (cached != null) {
          setState(() {
            _monthData = cached;
            _offlineMode = true;
          });
        } else {
          setState(() => _errorMonth = _tr(
                'Impossible de charger le calendrier mensuel.',
                'Unable to load the monthly calendar.',
              ));
        }
      }
    } finally {
      if (mounted) setState(() => _loadingMonth = false);
    }
  }

  Future<void> _loadHilal() async {
    setState(() {
      _loadingHilal = true;
      _errorHilal = null;
    });
    try {
      final res = _targetHijriMonth == 0
          ? await Api.hilal(_city, DateTime.now(), lang: _lang)
          : await Api.hijriMonth(_city, _targetHijriMonth, lang: _lang);
      if (mounted) setState(() => _hilalData = res);
    } catch (_) {
      if (mounted) {
        setState(() => _errorHilal = _tr(
              'Impossible de charger les prévisions du Hilal.',
              'Unable to load Hilal forecasts.',
            ));
      }
    } finally {
      if (mounted) setState(() => _loadingHilal = false);
    }
  }

  Future<void> _loadRegions() async {
    setState(() {
      _loadingRegions = true;
      _errorRegions = null;
    });
    try {
      final res = await Api.regions(
        countryCode: _city.countryCode,
        date: _date,
        hijriMonth: _regionHijriMonth,
        dayOffset: _regionDayOffset,
        lang: _lang,
      );
      if (mounted) {
        setState(() {
          _regionsData = res;
          final regs = (res['regions'] as List?) ?? [];
          if (regs.isNotEmpty) {
            _regionCount = regs.length;
            final cname = (res['country_name'] as String?) ?? _city.country;
            final flag = (res['flag'] as String?) ?? _city.flag;
            final ccode = (res['country_code'] as String?) ?? _city.countryCode;
            final synced = <City>[];
            for (final item in regs.cast<Map<String, dynamic>>()) {
              final rname = (item['region'] as String?) ?? '';
              final locs = ((item['localities'] as List?) ?? []).cast<Map<String, dynamic>>();
              if (rname.isEmpty || locs.isEmpty) continue;
              final first = locs.first;
              synced.add(City(
                rname,
                cname,
                flag,
                toD(first['lat']) ?? _city.lat,
                toD(first['lon']) ?? _city.lon,
                toD(first['tz']) ?? _city.tz,
                ccode,
                rname,
              ));
            }
            if (synced.isNotEmpty) _countryCities = synced;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorRegions = _tr(
              'Impossible de charger les régions.',
              'Unable to load regions.',
            ));
      }
    } finally {
      if (mounted) setState(() => _loadingRegions = false);
    }
  }

  // ─────────────────────────── BUILD ───────────────────────────
  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    // Le châssis de démonstration "Téléphone Virtuel" est strictement réservé au Web grand écran (>600px).
    // Sur tout vrai appareil Android / iPhone / iPad (!kIsWeb) ou mobile Web (<=600px), affichage natif plein écran
    // avec vraie barre de navigation ancrée en bas + bannière AdMob + gestion native du bouton Retour Android.
    final showPhoneFrame = kIsWeb && _phoneMode && screenW > 600;
    final useMobileDock = !showPhoneFrame && (!kIsWeb || screenW <= 600);
    final canExitApp = _modal == _PhoneModal.none && (_stage != _AppStage.ready || _tab == 0);

    final bodyContent = Stack(
      children: [
        const Positioned.fill(child: CosmicBackground()),
        if (!showPhoneFrame)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 200,
            child: IgnorePointer(child: CustomPaint(painter: HorizonPainter())),
          ),
        SafeArea(
          child: Column(
            children: [
              if (kIsWeb && screenW > 600) _buildSimulatorToolbar(),
              Expanded(
                child: showPhoneFrame
                    ? Center(child: _buildAndroidVirtualPhone())
                    : Column(
                        children: [
                          Expanded(
                            child: Stack(
                              children: [
                                _buildStageContent(inPhone: useMobileDock),
                                if (_liveRingingPrayerLabel != null) _buildLiveRingingAdhanBanner(),
                                if (_activePushBanner != null) _buildPushNotificationBanner(),
                                if (_modal != _PhoneModal.none) _buildInScreenModalOverlay(),
                              ],
                            ),
                          ),
                          if (useMobileDock && _stage == _AppStage.ready && _modal != _PhoneModal.proPaywall)
                            _buildAndroidBottomNav(),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );

    return PopScope(
      canPop: canExitApp,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_modal == _PhoneModal.qiblaMapFullScreen) {
          setState(() => _modal = _PhoneModal.qiblaFinder);
        } else if (_modal != _PhoneModal.none) {
          WeerWiAdhanPlayer.stop();
          setState(() => _modal = _PhoneModal.none);
        } else if (_stage == _AppStage.ready && _tab != 0) {
          _switchTab(0);
        }
      },
      child: Scaffold(
        body: _nightVisionMode
            ? ColorFiltered(
                colorFilter: const ColorFilter.matrix(<double>[
                  0.78, 0.22, 0.08, 0, 0,
                  0.00, 0.14, 0.00, 0, 0,
                  0.00, 0.00, 0.06, 0, 0,
                  0.00, 0.00, 0.00, 1, 0,
                ]),
                child: bodyContent,
              )
            : bodyContent,
      ),
    );
  }

  Widget _buildSimulatorToolbar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      constraints: const BoxConstraints(maxWidth: 960),
      decoration: BoxDecoration(
        color: const Color(0xFF0E122E).withOpacity(0.85),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: kGold.withOpacity(0.35)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.phone_android_rounded, color: kGold, size: 18),
              const SizedBox(width: 8),
              Text(
                _phoneMode
                    ? _tr('Téléphone Virtuel Mobile • WeerWi', 'Virtual Mobile Phone • WeerWi')
                    : _tr('Mode Observatoire Grand Écran', 'Widescreen Observatory Mode'),
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          _buildLangSwitchBadge(),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _phoneMode = !_phoneMode),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [kGoldDeep, kGold]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_phoneMode ? Icons.fullscreen_rounded : Icons.smartphone_rounded, size: 15, color: kInk),
                  const SizedBox(width: 6),
                  Text(
                    _phoneMode ? _tr('Plein écran', 'Full Screen') : _tr('Téléphone Virtuel', 'Virtual Phone'),
                    style: const TextStyle(color: kInk, fontSize: 11.5, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAndroidVirtualPhone() {
    final hasBottomNav = _stage == _AppStage.ready && _modal != _PhoneModal.proPaywall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 424,
          height: 876,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                right: 0,
                top: 170,
                child: Container(
                  width: 4,
                  height: 48,
                  decoration: BoxDecoration(color: const Color(0xFF4A506A), borderRadius: BorderRadius.circular(4)),
                ),
              ),
              Positioned(
                right: 0,
                top: 238,
                child: Container(
                  width: 4,
                  height: 86,
                  decoration: BoxDecoration(color: const Color(0xFF4A506A), borderRadius: BorderRadius.circular(4)),
                ),
              ),
              Container(
                width: 414,
                height: 876,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(52),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF393E54), Color(0xFF171A26), Color(0xFF282C3E)],
                  ),
                  border: Border.all(color: Colors.white.withOpacity(0.28), width: 1.6),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.75), blurRadius: 45, spreadRadius: 8),
                    BoxShadow(color: kGold.withOpacity(0.14), blurRadius: 40, spreadRadius: 2),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(41),
                  child: Container(
                    color: kSpace,
                    child: Stack(
                      children: [
                        const Positioned.fill(child: CosmicBackground()),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: hasBottomNav ? 58 : 0,
                          height: 155,
                          child: const IgnorePointer(child: CustomPaint(painter: HorizonPainter())),
                        ),
                        Column(
                          children: [
                            _buildAndroidStatusBar(),
                            Expanded(
                              child: Stack(
                                children: [
                                  _buildStageContent(inPhone: true),
                                  if (_liveRingingPrayerLabel != null) _buildLiveRingingAdhanBanner(),
                                  if (_activePushBanner != null) _buildPushNotificationBanner(),
                                  if (_modal != _PhoneModal.none) _buildInScreenModalOverlay(),
                                ],
                              ),
                            ),
                            if (hasBottomNav) _buildAndroidBottomNav(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStageContent({required bool inPhone}) {
    Widget child;
    switch (_stage) {
      case _AppStage.login:
        child = _buildLoginScreen(inPhone: inPhone);
        break;
      case _AppStage.verifyOtp:
        child = _buildVerifyOtpScreen(inPhone: inPhone);
        break;
      case _AppStage.locationPermission:
        child = _buildLocationPermissionScreen(inPhone: inPhone);
        break;
      case _AppStage.ready:
        child = _buildAppScrollContent(inPhone: inPhone);
        break;
    }
    return Directionality(
      textDirection: isRtlLang(_lang) ? TextDirection.rtl : TextDirection.ltr,
      child: child,
    );
  }

  // ─────────────────────────── Champ de saisie uniforme (46px) ───────────────────────────
  Widget _uniformTextField({
    required TextEditingController controller,
    required String hint,
    IconData? prefixIcon,
    Color prefixColor = kGold,
    Widget? suffix,
    bool obscure = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return SizedBox(
      height: 46,
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
          prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: prefixColor, size: 18) : null,
          prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 46),
          suffixIcon: suffix,
          filled: true,
          fillColor: Colors.white.withOpacity(0.05),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.16), width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kGold, width: 1.4),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════ ÉCRAN 1 : CONNEXION & CRÉATION DE COMPTE ═══════════════════════════
  Widget _buildLoginScreen({required bool inPhone}) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(inPhone ? 18 : 28, 12, inPhone ? 18 : 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              SizedBox(
                height: 112,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_float, _pulse]),
                  builder: (context, _) {
                    final dy = math.sin(_float.value * 2 * math.pi) * 5;
                    return Transform.translate(
                      offset: Offset(0, dy),
                      child: CustomPaint(
                        size: const Size(106, 106),
                        painter: MoonPainter(illumination: 24, waxing: true, glow: 0.7 + 0.3 * _pulse.value),
                      ),
                    );
                  },
                ),
              ),
              ShaderMask(
                shaderCallback: (b) => const LinearGradient(colors: [kGold, Colors.white, kCyan]).createShader(b),
                child: const Text(
                  'WeerWi',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 2.8),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _tr(
                  'Observatoire scientifique du croissant lunaire',
                  'Scientific Lunar Crescent Observatory',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 16),

              Glass(
                accent: kGold,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sélecteur : Se connecter | Créer un compte
                    Container(
                      height: 42,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.35),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() {
                                _isSignUp = false;
                                _authError = null;
                              }),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: !_isSignUp ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                                ),
                                child: Text(
                                  _tr('Se connecter', 'Sign In'),
                                  style: TextStyle(
                                    color: !_isSignUp ? kInk : Colors.white70,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() {
                                _isSignUp = true;
                                _authError = null;
                              }),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: _isSignUp ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                                ),
                                child: Text(
                                  _tr('Créer un compte', 'Create Account'),
                                  style: TextStyle(
                                    color: _isSignUp ? kInk : Colors.white70,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Prénom & Nom uniquement lors de la création de compte
                    if (_isSignUp) ...[
                      Row(
                        children: [
                          Expanded(
                            child: _uniformTextField(
                              controller: _firstNameCtrl,
                              hint: _tr('Prénom', 'First Name'),
                              prefixIcon: Icons.person_outline_rounded,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _uniformTextField(
                              controller: _lastNameCtrl,
                              hint: _tr('Nom', 'Last Name'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Bascule Téléphone / E-mail
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() {
                              _loginWithPhone = true;
                              _authError = null;
                            }),
                            child: Container(
                              height: 36,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: _loginWithPhone ? kCyan.withOpacity(0.16) : Colors.white.withOpacity(0.04),
                                border: Border.all(color: _loginWithPhone ? kCyan : Colors.white12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.phone_iphone_rounded,
                                      size: 15, color: _loginWithPhone ? kCyan : Colors.white60),
                                  const SizedBox(width: 6),
                                  Text(
                                    _tr('Par Téléphone', 'By Phone'),
                                    style: TextStyle(
                                      color: _loginWithPhone ? kCyan : Colors.white60,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() {
                              _loginWithPhone = false;
                              _authError = null;
                            }),
                            child: Container(
                              height: 36,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: !_loginWithPhone ? kCyan.withOpacity(0.16) : Colors.white.withOpacity(0.04),
                                border: Border.all(color: !_loginWithPhone ? kCyan : Colors.white12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.mail_outline_rounded,
                                      size: 15, color: !_loginWithPhone ? kCyan : Colors.white60),
                                  const SizedBox(width: 6),
                                  Text(
                                    _tr('Par E-mail', 'By Email'),
                                    style: TextStyle(
                                      color: !_loginWithPhone ? kCyan : Colors.white60,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (_loginWithPhone) ...[
                      // Sélecteur d'indicatif (46px exact) + Champ numéro (46px exact)
                      Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _modal = _PhoneModal.dialPicker),
                            child: Container(
                              height: 46,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: kGold.withOpacity(0.55), width: 1),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_dialCountry.flag, style: const TextStyle(fontSize: 16)),
                                  const SizedBox(width: 6),
                                  Text(
                                    _dialCountry.dial,
                                    style: const TextStyle(
                                      color: kGold,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  const Icon(Icons.expand_more_rounded, color: Colors.white70, size: 17),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _uniformTextField(
                              controller: _phoneCtrl,
                              hint: _tr('Numéro (${_dialCountry.label(_lang)})', 'Phone (${_dialCountry.label(_lang)})'),
                              keyboardType: TextInputType.phone,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      _uniformTextField(
                        controller: _emailCtrl,
                        hint: _tr('Adresse e-mail (exemple@email.com)', 'Email address (example@email.com)'),
                        prefixIcon: Icons.mail_outline_rounded,
                        prefixColor: kCyan,
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ],

                    const SizedBox(height: 10),
                    _uniformTextField(
                      controller: _passCtrl,
                      hint: _isSignUp
                          ? _tr('Créer un mot de passe', 'Create a password')
                          : _tr('Mot de passe', 'Password'),
                      prefixIcon: Icons.lock_outline_rounded,
                      prefixColor: kViolet,
                      obscure: _obscurePassword,
                      suffix: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                          color: Colors.white54,
                          size: 17,
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),

                    if (_authError != null) ...[
                      const SizedBox(height: 8),
                      Text(_authError!, style: const TextStyle(color: kRed, fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ],

                    const SizedBox(height: 14),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _authBusy ? null : _submitAuthForm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kGold,
                          foregroundColor: kInk,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _authBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: kInk),
                              )
                            : Text(
                                _isSignUp
                                    ? _tr('Créer mon compte & Recevoir le code', 'Create Account & Receive Code')
                                    : _tr('Se connecter', 'Sign In'),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                              ),
                      ),
                    ),

                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: Divider(color: Colors.white.withOpacity(0.14))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(_tr('OU', 'OR'), style: const TextStyle(color: Colors.white38, fontSize: 10)),
                        ),
                        Expanded(child: Divider(color: Colors.white.withOpacity(0.14))),
                      ],
                    ),
                    const SizedBox(height: 12),

                    SizedBox(
                      height: 44,
                      child: ElevatedButton.icon(
                        onPressed: _submitAppleLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.apple_rounded, size: 20, color: Colors.black),
                        label: Text(
                          _tr('Continuer avec Apple', 'Continue with Apple'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Colors.black),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _continueAsGuest,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                      ),
                      icon: const Icon(Icons.explore_outlined, size: 15, color: Colors.white70),
                      label: Text(
                        _tr(
                          'Continuer sans créer de compte',
                          'Continue without creating an account',
                        ),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.underline,
                        ),
                      ),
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

  // ═══════════════════════════ ÉCRAN 2 : VÉRIFICATION DU CODE OTP (SMS / E-MAIL) ═══════════════════════════
  Widget _buildVerifyOtpScreen({required bool inPhone}) {
    final isSms = _pendingChannel == 'sms';
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: inPhone ? 18 : 28, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              if (_otpPreviewCode != null && _otpPreviewCode!.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _otpCtrl.text = _otpPreviewCode!),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 18),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF162447),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kGreen.withOpacity(0.75), width: 1.4),
                      boxShadow: [BoxShadow(color: kGreen.withOpacity(0.2), blurRadius: 18)],
                    ),
                    child: Row(
                      children: [
                        Icon(isSms ? Icons.sms_rounded : Icons.mark_email_unread_rounded, color: kGreen, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSms
                                    ? _tr('Nouveau SMS reçu • WeerWi', 'New SMS Received • WeerWi')
                                    : _tr('Nouvel E-mail reçu • WeerWi', 'New Email Received • WeerWi'),
                                style: const TextStyle(color: kGreen, fontWeight: FontWeight.w900, fontSize: 11.5),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _tr(
                                  'Code de validation : $_otpPreviewCode (Appuyez pour remplir)',
                                  'Verification code: $_otpPreviewCode (Tap to autofill)',
                                ),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              Glass(
                accent: kGold,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kGold.withOpacity(0.14),
                        border: Border.all(color: kGold, width: 1.6),
                      ),
                      child: Icon(
                        isSms ? Icons.phonelink_lock_rounded : Icons.verified_rounded,
                        color: kGold,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isSms
                          ? _tr('Vérification par SMS', 'SMS Verification')
                          : _tr('Vérification par E-mail', 'Email Verification'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _tr(
                        'Nous avons envoyé un code à 6 chiffres à :\n${_pendingContact ?? ''}',
                        'We sent a 6-digit verification code to:\n${_pendingContact ?? ''}',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _otpCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      style: const TextStyle(
                        color: kGold,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 10,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '••••••',
                        hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 10),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.06),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    if (_authError != null) ...[
                      const SizedBox(height: 10),
                      Text(_authError!, style: const TextStyle(color: kRed, fontSize: 12, fontWeight: FontWeight.bold)),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: _authBusy ? null : _verifyOtpCode,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kGold,
                          foregroundColor: kInk,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 18),
                        label: Text(
                          _tr('Valider le code & Activer mon compte', 'Verify Code & Activate Account'),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: () => setState(() {
                            _stage = _AppStage.login;
                            _authError = null;
                          }),
                          child: Text(_tr('← Modifier mes infos', '← Edit my info'),
                              style: const TextStyle(color: Colors.white60, fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: _authBusy ? null : _resendOtpCode,
                          child: Text(_tr('Renvoyer le code', 'Resend code'),
                              style: const TextStyle(color: kCyan, fontSize: 12)),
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
    );
  }

  // ═══════════════════════════ ÉCRAN 3 : AUTORISATION DE LOCALISATION GPS ═══════════════════════════
  Widget _buildLocationPermissionScreen({required bool inPhone}) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: inPhone ? 20 : 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Glass(
            accent: kCyan,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kCyan.withOpacity(0.14),
                    border: Border.all(color: kCyan.withOpacity(0.6), width: 1.8),
                    boxShadow: [BoxShadow(color: kCyan.withOpacity(0.25), blurRadius: 24)],
                  ),
                  child: const Icon(Icons.my_location_rounded, color: kCyan, size: 36),
                ),
                const SizedBox(height: 18),
                Text(
                  _tr('Autoriser votre localisation', 'Allow Your Location'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Text(
                  _tr(
                    'WeerWi utilise votre position GPS pour configurer automatiquement l’observatoire lunaire sur votre localité et afficher uniquement les régions de votre pays.',
                    'WeerWi uses your GPS position to automatically configure the lunar observatory for your locality and display only the regions of your country.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _gpsLoading ? null : _authorizeAndDetectGps,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kGold,
                      foregroundColor: kInk,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _gpsLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: kInk),
                          )
                        : const Icon(Icons.location_on_rounded, size: 19),
                    label: Text(
                      _gpsLoading
                          ? _tr('Détection GPS en cours…', 'Detecting GPS location…')
                          : _tr('Autoriser la localisation GPS', 'Allow GPS Location'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() => _stage = _AppStage.login),
                  child: Text(
                    _tr('← Retour à l’écran de connexion', '← Back to Sign In'),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveRingingAdhanBanner() {
    final lbl = _liveRingingPrayerLabel;
    if (lbl == null) return const SizedBox.shrink();
    return Positioned(
      top: 8,
      left: 10,
      right: 10,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF0E3B2E), Color(0xFF0A1D36)]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kGold, width: 1.4),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.65), blurRadius: 18)],
          ),
          child: Row(
            children: [
              const Icon(Icons.volume_up_rounded, color: kGold, size: 22),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _tr('🕌 Adhan en cours', '🕌 Adhan Playing'),
                      style: const TextStyle(color: kGold, fontSize: 11, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      lbl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  await WeerWiAdhanPlayer.stop();
                  if (mounted) setState(() => _liveRingingPrayerLabel = null);
                },
                icon: const Icon(Icons.stop_rounded, size: 15),
                label: Text(_tr('Arrêter', 'Stop'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════ BANNIÈRE NOTIFICATION PUSH ABONNÉS ═══════════════════════════
  Widget _buildPushNotificationBanner() {
    final n = _activePushBanner;
    if (n == null) return const SizedBox.shrink();
    final col = levelColor(n['level'] as String?);
    final cat = (n['category'] as String?) ?? '';
    final isWeather = cat.startsWith('country_weather') || cat == 'weather_turbulence';
    final isRtl = (n['rtl'] as bool?) == true;
    final textDir = isRtl ? TextDirection.rtl : TextDirection.ltr;
    return Positioned(
      top: 8,
      left: 10,
      right: 10,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            setState(() => _activePushBanner = null);
            if (cat == 'observatory_3d_invite' || n['action_tab'] == 4) {
              _switchTab(4);
            } else {
              _switchTab(isWeather ? 0 : 2);
            }
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF10173A).withOpacity(0.97),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: col.withOpacity(0.85), width: 1.4),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.65), blurRadius: 20, offset: const Offset(0, 6)),
                BoxShadow(color: col.withOpacity(0.25), blurRadius: 16),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isWeather
                        ? const RadialGradient(colors: [Color(0xFFB3F2FF), kCyan])
                        : const RadialGradient(colors: [Color(0xFFFFF4C2), kGoldDeep]),
                  ),
                  child: Icon(
                    isWeather ? Icons.cloud_rounded : Icons.nightlight_round,
                    color: const Color(0xFF14102A),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _tr('WeerWi • Maintenant', 'WeerWi • Now'),
                            style: const TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: () => setState(() => _activePushBanner = null),
                            child: const Icon(Icons.cancel_rounded, color: Colors.white54, size: 16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Directionality(
                        textDirection: textDir,
                        child: Column(
                          crossAxisAlignment: isRtl ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                          children: [
                            Text(
                              (n['title'] as String?) ?? 'WeerWi',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: isRtl ? TextAlign.right : TextAlign.left,
                              style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              (n['body'] as String?) ?? '',
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              textAlign: isRtl ? TextAlign.right : TextAlign.left,
                              style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.35),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════ MODALES INTÉGRÉES DANS L'ÉCRAN DU TÉLÉPHONE ═══════════════════════════
  Widget _buildInScreenModalOverlay() {
    Widget content;
    switch (_modal) {
      case _PhoneModal.dialPicker:
        content = _buildDialPickerModalCard();
        break;
      case _PhoneModal.langPicker:
        content = _buildLangPickerModalCard();
        break;
      case _PhoneModal.notifications:
        content = _buildNotificationsModalCard();
        break;
      case _PhoneModal.localitySearch:
        content = _buildLocalitySearchModalCard();
        break;
      case _PhoneModal.regionExplorer:
        content = _buildRegionExplorerModalCard();
        break;
      case _PhoneModal.profile:
        content = _buildProfileModalCard();
        break;
      case _PhoneModal.bulletin:
        content = _buildBulletinModalCard();
        break;
      case _PhoneModal.guestRestriction:
        content = _buildGuestRestrictionModalCard();
        break;
      case _PhoneModal.shareCard:
        content = _buildShareCardModalCard();
        break;
      case _PhoneModal.reportSighting:
        content = _buildReportSightingModalCard();
        break;
      case _PhoneModal.legalInfo:
        content = _buildLegalInfoModalCard();
        break;
      case _PhoneModal.deleteAccountConfirm:
        content = _buildDeleteAccountConfirmModalCard();
        break;
      case _PhoneModal.qiblaFinder:
        content = _buildQiblaFinderModalCard();
        break;
      case _PhoneModal.prayerSettings:
        content = _buildPrayerSettingsModalCard();
        break;
      case _PhoneModal.lunarMonthGuide:
        content = _buildLunarMonthGuideModalCard();
        break;
      case _PhoneModal.hilalCamera:
        content = WeerWiHilalCameraModal(
          city: _city,
          date: _date,
          lang: _lang,
          reporterName: (_userFullName ?? '').isNotEmpty ? _userFullName! : _tr('Observateur', 'Observer'),
          isPro: _isProUnlocked,
          moonAzDeg: toD(_eveningData?['moon_azimuth_deg']),
          moonAltDeg: toD(_eveningData?['altitude_deg']),
          onClose: () => setState(() => _modal = _PhoneModal.none),
          onBroadcastSuccess: (rec) {
            if (!mounted) return;
            setState(() {
              _activeHilalPhotoRecord = rec;
              final cur = List<Map<String, dynamic>>.from(
                ((_eveningData?['country_hilal_photos'] as List?) ?? const []).cast<Map<String, dynamic>>(),
              );
              cur.insert(0, rec);
              if (_eveningData != null) {
                _eveningData = {..._eveningData!, 'country_hilal_photos': cur};
              }
            });
          },
        );
        break;
      case _PhoneModal.hilalPhotoViewer:
        content = _activeHilalPhotoRecord != null
            ? WeerWiHilalPhotoViewerModal(
                photoRecord: _activeHilalPhotoRecord!,
                lang: _lang,
                onClose: () => setState(() => _modal = _PhoneModal.none),
              )
            : const SizedBox.shrink();
        break;
      case _PhoneModal.smartAlertDetail:
        final sa = _smartAlertsData ?? (_eveningData?['smart_alerts'] as Map<String, dynamic>?);
        content = sa != null
            ? WeerWiSmartAlertDetailModal(
                alertKind: _activeSmartAlertKind,
                smartAlerts: sa,
                cityName: _city.name,
                lang: _lang,
                onClose: () => setState(() => _modal = _PhoneModal.none),
                onOpenTelescope: _isHilalCameraAvailable(_eveningData)
                    ? () => setState(() => _modal = _PhoneModal.hilalCamera)
                    : null,
              )
            : const SizedBox.shrink();
        break;
      case _PhoneModal.proPaywall:
        return Positioned.fill(
          child: Directionality(
            textDirection: isRtlLang(_lang) ? TextDirection.rtl : TextDirection.ltr,
            child: WeerWiProPaywallModal(
              lang: _lang,
              isLaunchOffer: _isLaunchProOffer,
              onClose: () => setState(() {
                _isLaunchProOffer = false;
                _modal = _PhoneModal.none;
              }),
              onOpenLegal: () => setState(() {
                _isLaunchProOffer = false;
                _modal = _PhoneModal.legalInfo;
              }),
              onProChanged: () {
                if (mounted) {
                  setState(() => _isProUnlocked = WeerWiProBillingService.isPro);
                }
              },
            ),
          ),
        );
      case _PhoneModal.qiblaMapFullScreen:
        return Positioned.fill(
          child: Directionality(
            textDirection: isRtlLang(_lang) ? TextDirection.rtl : TextDirection.ltr,
            child: _buildQiblaFullScreenMapOverlay(),
          ),
        );
      case _PhoneModal.none:
        return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: GestureDetector(
        onTap: () {
          WeerWiAdhanPlayer.stop();
          setState(() => _modal = _PhoneModal.none);
        },
        child: Container(
          color: Colors.black.withOpacity(0.72),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () {}, // Empêche la fermeture au clic sur la carte
            child: Directionality(
              textDirection: isRtlLang(_lang) ? TextDirection.rtl : TextDirection.ltr,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLangPickerModalCard() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 540),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kCyan.withOpacity(0.5), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.translate_rounded, color: kCyan, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('Sélectionner la langue', 'Select Language'),
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const Divider(height: 12, color: Colors.white12),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: kSupportedLanguages.length,
              separatorBuilder: (_, __) => const SizedBox(height: 7),
              itemBuilder: (context, idx) {
                final item = kSupportedLanguages[idx];
                final sel = _lang == item.code;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    setState(() => _modal = _PhoneModal.none);
                    _setLanguage(item.code);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: sel ? kCyan.withOpacity(0.16) : Colors.white.withOpacity(0.04),
                      border: Border.all(color: sel ? kCyan : Colors.white12, width: sel ? 1.4 : 1),
                    ),
                    child: Row(
                      children: [
                        Text(item.flag, style: const TextStyle(fontSize: 19)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.nativeName,
                            style: TextStyle(
                              color: sel ? kCyan : Colors.white,
                              fontWeight: sel ? FontWeight.w900 : FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: sel ? kCyan.withOpacity(0.22) : Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            item.shortCode,
                            style: TextStyle(
                              color: sel ? kCyan : Colors.white70,
                              fontWeight: FontWeight.w900,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                        if (sel) ...[
                          const SizedBox(width: 8),
                          const Icon(Icons.check_circle_rounded, color: kCyan, size: 17),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalitySearchModalCard() {
    final ev = _evaluatedLocality;
    final evCol = ev != null ? verdictColor(ev['verdict_code'] as String?) : kGold;
    return Container(
      constraints: const BoxConstraints(maxHeight: 620),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kCyan.withOpacity(0.55), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.65), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.travel_explore_rounded, color: kCyan, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(
                    'Rechercher un village, quartier ou commune',
                    'Search any village, district or commune',
                  ),
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: TextField(
              controller: _localitySearchCtrl,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onLocalitySearchChanged,
              onSubmitted: _onLocalitySearchSubmitted,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: _tr(
                  'Ex : ${_city.name}, village ou quartier de $_countryLabel…',
                  'E.g. ${_city.name}, any village or district in $_countryLabel…',
                ),
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                prefixIcon: const Icon(Icons.place_rounded, color: kGold, size: 17),
                suffixIcon: _localitySearchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.cancel_rounded, color: Colors.white54, size: 16),
                        onPressed: () {
                          _localitySearchCtrl.clear();
                          _runLocalitySearch('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.16)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kCyan, width: 1.4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _tr(
              '${_city.flag} Base complète ($_countryLabel) + recherche en direct sur tous les villages & quartiers',
              '${_city.flag} Full database ($_countryLabel) + live search across all villages & districts',
            ),
            style: const TextStyle(color: Colors.white54, fontSize: 10.5),
          ),
          if (_evaluatingLocality) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kGold.withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kGold.withOpacity(0.45)),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: kGold, strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _tr('Calcul NASA JPL DE421 (Yallop & Odeh) sur cette localité…',
                          'Computing NASA JPL DE421 (Yallop & Odeh) for this locality…'),
                      style: const TextStyle(color: kGold, fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (ev != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: evCol.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: evCol.withOpacity(0.7), width: 1.3),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${ev['flag']} ${ev['name']} (${ev['type']})',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                        ),
                      ),
                      Pill((ev['verdict_text'] as String?) ?? '', evCol),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ev['department']} • ${ev['region']}  |  ${ev['date_label']} (${ev['hijri_target']})',
                    style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '🌅 ${_tr('Soleil', 'Sun')} : ${ev['sunset']}  •  🌙 ${_tr('Lune', 'Moon')} : ${ev['moonset']} '
                    '(Lag ${ev['lag_minutes']}m)  •  Odeh V=${ev['odeh_v'] ?? '—'}  •  Yallop=${ev['yallop_code']}',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kGold,
                        foregroundColor: kInk,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _jumpToLocalityInObservatory(ev),
                      icon: const Icon(Icons.visibility_rounded, size: 14),
                      label: Text(
                        _tr('Ouvrir dans l’Observatoire', 'Open in Observatory'),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 16, color: Colors.white12),
          if (_searchingLocalities)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(color: kCyan, strokeWidth: 2.2)),
            )
          else if (_searchResults.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                _tr('Aucune localité trouvée pour cette recherche.', 'No locality found for this search.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _searchResults.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: Colors.white.withOpacity(0.06)),
                itemBuilder: (context, i) {
                  final loc = _searchResults[i];
                  final isLive = loc['source'] == 'geonames_live';
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openLocalityWithAd(loc),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                      child: Row(
                        children: [
                          Icon(
                            isLive ? Icons.public_rounded : Icons.place_rounded,
                            color: isLive ? kCyan : kGold,
                            size: 17,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (loc['name'] as String?) ?? '',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                                ),
                                Text(
                                  '${loc['type']} • ${loc['department']} (${loc['region']})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: kCyan.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: kCyan.withOpacity(0.45)),
                            ),
                            child: Text(
                              _tr('Calculer', 'Check'),
                              style: const TextStyle(color: kCyan, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRegionExplorerModalCard() {
    final reg = _exploringRegion;
    if (reg == null) return const SizedBox.shrink();
    final r = _regionsData;
    final flag = (r?['flag'] as String?) ?? _city.flag;
    final dateIso = (r?['date'] as String?) ?? isoDate(_date);
    final depts = ((reg['departments'] as List?) ?? []).cast<Map<String, dynamic>>();
    final allLocs = ((reg['localities'] as List?) ?? []).cast<Map<String, dynamic>>();
    final q = _regionFilterCtrl.text.trim().toLowerCase();

    final kindFilters = [
      ('ALL', _tr('Tous', 'All')),
      ('Quartier', _tr('Quartiers', 'Districts')),
      ('Village', _tr('Villages', 'Villages')),
      ('Commune', _tr('Communes', 'Communes')),
    ];

    final filtered = allLocs.where((l) {
      if (_selectedDeptFilter != 'ALL' && (l['department'] as String? ?? '') != _selectedDeptFilter) {
        return false;
      }
      if (_selectedKindFilter != 'ALL') {
        final rawType = (l['raw_type'] as String? ?? l['type'] as String? ?? '').toLowerCase();
        if (!rawType.contains(_selectedKindFilter.toLowerCase())) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final hay = '${l['name']} ${l['department']} ${l['type']}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return Container(
      constraints: const BoxConstraints(maxHeight: 620),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.55), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.65), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(flag, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isEn ? '${reg['region']} Region' : 'Région de ${reg['region']}',
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      _loadingRegionExplore
                          ? _tr('Découverte & calcul des quartiers et villages en direct…',
                              'Discovering & calculating districts and villages live…')
                          : _tr(
                              '${allLocs.length} quartiers, communes & villages calculés individuellement',
                              '${allLocs.length} districts, communes & villages individually calculated',
                            ),
                      style: TextStyle(
                        color: _loadingRegionExplore ? kCyan : Colors.white60,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: TextField(
              controller: _regionFilterCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
              decoration: InputDecoration(
                hintText: _tr('Filtrer un village, quartier ou commune…', 'Filter a village, district or commune…'),
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 11.5),
                prefixIcon: const Icon(Icons.travel_explore_rounded, color: kCyan, size: 16),
                filled: true,
                fillColor: Colors.white.withOpacity(0.05),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.14)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: const BorderSide(color: kGold, width: 1.3),
                ),
              ),
            ),
          ),
          if (depts.length > 1) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 28,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _miniChip(
                    _tr('Tous (${allLocs.length})', 'All (${allLocs.length})'),
                    _selectedDeptFilter == 'ALL',
                    kGold,
                    () => setState(() => _selectedDeptFilter = 'ALL'),
                  ),
                  ...depts.map((d) {
                    final dname = (d['department'] as String?) ?? '';
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _miniChip(
                        '$dname (${d['locality_count']})',
                        _selectedDeptFilter == dname,
                        kGold,
                        () => setState(() => _selectedDeptFilter = dname),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          SizedBox(
            height: 26,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kindFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final kf = kindFilters[idx];
                return _miniChip(
                  kf.$2,
                  _selectedKindFilter == kf.$1,
                  kCyan,
                  () => setState(() => _selectedKindFilter = kf.$1),
                );
              },
            ),
          ),
          const Divider(height: 14, color: Colors.white12),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  Text(
                    _tr('Aucune localité dans ce filtre.', 'No locality matches this filter.'),
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      _localitySearchCtrl.text = _regionFilterCtrl.text;
                      _openLocalitySearch();
                      _runLocalitySearch(_localitySearchCtrl.text);
                    },
                    icon: const Icon(Icons.travel_explore_rounded, color: kCyan, size: 15),
                    label: Text(
                      _tr('Rechercher dans tous les villages du pays', 'Search all villages nationwide'),
                      style: const TextStyle(color: kCyan, fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 7),
                itemBuilder: (context, i) {
                  final l = filtered[i];
                  final lCol = verdictColor(l['verdict_code'] as String?);
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _jumpToLocalityInObservatory(
                      l,
                      fallbackRegion: reg['region'] as String?,
                      overrideDateIso: dateIso,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                      decoration: BoxDecoration(
                        color: lCol.withOpacity(0.09),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: lCol.withOpacity(0.45)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            l['verdict_code'] == 'naked_eye'
                                ? Icons.check_circle_rounded
                                : l['verdict_code'] == 'not_visible'
                                    ? Icons.cancel_rounded
                                    : Icons.remove_red_eye_rounded,
                            size: 16,
                            color: lCol,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${l['name']}',
                                        style: const TextStyle(
                                            color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                                      ),
                                    ),
                                    Text(
                                      '${l['type']}',
                                      style: TextStyle(color: lCol, fontSize: 10, fontWeight: FontWeight.w800),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${l['department']}  •  🌅 ${l['sunset']}  •  🌙 ${l['moonset']} '
                                  '(Lag ${l['lag_minutes']}m)${l['odeh_v'] != null ? '  •  V=${l['odeh_v']}' : ''}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 17),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _miniChip(String label, bool active, Color col, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? col : Colors.white.withOpacity(0.06),
          border: Border.all(color: active ? col : Colors.white12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? kInk : Colors.white70,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationsModalCard() {
    final alerts = _notifFeed;
    return Container(
      constraints: const BoxConstraints(maxHeight: 610),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.55), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.65), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_rounded, color: kGold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('Alertes Hilal Mondiales • Top 5', 'Global Hilal Alerts • Top 5'),
                  style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _notifSubscribed ? kGreen.withOpacity(0.12) : Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _notifSubscribed ? kGreen.withOpacity(0.55) : Colors.white12),
            ),
            child: Row(
              children: [
                Icon(
                  _notifSubscribed ? Icons.check_circle_rounded : Icons.notifications_off_rounded,
                  color: _notifSubscribed ? kGreen : Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Notifications Abonnés (5 Continents)', 'Subscriber Notifications (5 Continents)'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        _tr(
                          'Recevoir les 5 pays les plus favorables pour chaque lune',
                          'Receive the Top 5 most favorable countries for every crescent',
                        ),
                        style: const TextStyle(color: Colors.white60, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _notifSubscribed,
                  activeColor: kGreen,
                  onChanged: _toggleNotificationSubscription,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _weatherNotifSubscribed ? kCyan.withOpacity(0.35) : Colors.white12),
            ),
            child: Row(
              children: [
                Icon(
                  _weatherNotifSubscribed ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                  color: _weatherNotifSubscribed ? kCyan : Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Alertes Météo par Pays', 'Country Weather Alerts'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _tr(
                          'Météo en direct & vigilances ($_countryLabel · ${_notifLangLabel.isNotEmpty ? _notifLangLabel : '195 pays'})',
                          'Live weather & warnings ($_countryLabel · ${_notifLangLabel.isNotEmpty ? _notifLangLabel : '195 countries'})',
                        ),
                        style: const TextStyle(color: Colors.white54, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _weatherNotifSubscribed,
                  activeColor: kCyan,
                  onChanged: _notifSubscribed ? _toggleWeatherNotificationSubscription : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _nightVisionMode ? kRed.withOpacity(0.55) : Colors.white12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.remove_red_eye_rounded,
                  color: _nightVisionMode ? kRed : Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Mode Vision Nocturne (Rouge)', 'Red Night-Vision Mode'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _tr('Préserve la vue sur le terrain à l’observation', 'Preserves dark adaptation during sighting'),
                        style: const TextStyle(color: Colors.white54, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _nightVisionMode,
                  activeColor: kRed,
                  onChanged: (v) => setState(() => _nightVisionMode = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: kViolet.withOpacity(0.55)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onPressed: () {
                _countrySearchCtrl.clear();
                setState(() {
                  _continentFilter = 'ALL';
                  _switchingCountryFromProfile = true;
                  _modal = _PhoneModal.dialPicker;
                });
              },
              icon: const Icon(Icons.public_rounded, size: 15, color: kViolet),
              label: Text(
                '${_tr('Changer de pays', 'Switch Country')} (${_city.flag} $_countryLabel · 195)',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_loadingNotifFeed && alerts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(color: kGold, strokeWidth: 2.4),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _tr('Scan mondial des 195 pays sur les 5 continents…', 'Scanning 195 countries across 5 continents…'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: alerts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final a = alerts[i];
                  final col = levelColor(a['level'] as String?);
                  final cat = (a['category'] as String?) ?? '';
                  final isObs3d = cat == 'observatory_3d_invite' || a['action_tab'] == 4;
                  final top5Flags = ((a['top5_flags'] as List?) ?? []).cast<String>();
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      setState(() => _modal = _PhoneModal.none);
                      if (isObs3d) {
                        _switchTab(4);
                      } else if (cat == 'prayer_times_change' || cat.startsWith('country_weather') || cat == 'weather_turbulence') {
                        _switchTab(0);
                      } else {
                        _switchTab(2);
                      }
                    },
                    child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isObs3d ? kCyan.withOpacity(0.09) : Colors.white.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isObs3d ? kCyan.withOpacity(0.65) : col.withOpacity(0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                (a['title'] as String?) ?? '',
                                style: TextStyle(color: isObs3d ? kCyan : col, fontWeight: FontWeight.w900, fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _triggerPushPreview(a),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: kGold.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: kGold.withOpacity(0.6)),
                                ),
                                child: Text(
                                  _tr('Push', 'Push'),
                                  style: const TextStyle(color: kGold, fontSize: 10, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          (a['body'] as String?) ?? '',
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.4),
                        ),
                        if (isObs3d) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [kGoldDeep, kGold]),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.public_rounded, color: kInk, size: 14),
                                const SizedBox(width: 5),
                                Text(
                                  _tr('Ouvrir l’Observatoire 3D', 'Open 3D Observatory'),
                                  style: const TextStyle(color: kInk, fontSize: 10.5, fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (top5Flags.isNotEmpty) ...[
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: List.generate(
                              top5Flags.length,
                              (idx) => Pill('#${idx + 1} ${top5Flags[idx]}', idx == 0 ? kGold : kCyan),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDialPickerModalCard() {
    final q = _countrySearchCtrl.text.trim().toLowerCase();
    final continentTabs = [
      ('ALL', _tr('Monde', 'World')),
      ('AF', _tr('Afrique', 'Africa')),
      ('EU', 'Europe'),
      ('AS', _tr('Asie', 'Asia')),
      ('AM', _tr('Amériques', 'Americas')),
      ('OC', _tr('Océanie', 'Oceania')),
    ];
    final filtered = _worldCountries.where((c) {
      if (_continentFilter != 'ALL' && c.continent.toUpperCase() != _continentFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.nameEn.toLowerCase().contains(q) ||
          c.dial.toLowerCase().contains(q) ||
          c.code.toLowerCase().contains(q);
    }).toList();

    return Container(
      constraints: const BoxConstraints(maxHeight: 590),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.5), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.public_rounded, color: kGold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(
                    'Pays du Monde (${_worldCountries.length}) • 5 Continents',
                    'World Countries (${_worldCountries.length}) • 5 Continents',
                  ),
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: TextField(
              controller: _countrySearchCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: _tr('Rechercher un pays ou indicatif (+33, +1…)', 'Search country or dial code (+1, +44…)'),
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                prefixIcon: const Icon(Icons.travel_explore_rounded, color: kCyan, size: 17),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.15)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kGold, width: 1.3),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: continentTabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final t = continentTabs[idx];
                final active = _continentFilter == t.$1;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _continentFilter = t.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: active ? kGold : Colors.white.withOpacity(0.06),
                      border: Border.all(color: active ? kGold : Colors.white12),
                    ),
                    child: Text(
                      t.$2,
                      style: TextStyle(
                        color: active ? kInk : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 14, color: Colors.white12),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: filtered.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: Colors.white.withOpacity(0.06)),
              itemBuilder: (context, i) {
                final item = filtered[i];
                final sel = item.code == _dialCountry.code;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    final fromProfile = _switchingCountryFromProfile;
                    setState(() {
                      _dialCountry = item;
                      _preferredCountryCode = item.code;
                      _lang = langForCountry(item.code);
                      _langManuallyChosen = false;
                      _switchingCountryFromProfile = false;
                      _modal = _PhoneModal.none;
                    });
                    if (fromProfile && _stage == _AppStage.ready) {
                      _authorizeAndDetectGps();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: sel ? kGold.withOpacity(0.18) : Colors.transparent,
                    ),
                    child: Row(
                      children: [
                        Text(item.flag, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.label(_lang),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: sel ? kGold : Colors.white,
                              fontWeight: sel ? FontWeight.w900 : FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          item.dial,
                          style: TextStyle(
                            color: sel ? kGold : kCyan,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileModalCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.5), width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [Color(0xFF252D63), Color(0xFF121636)]),
                  border: Border.all(color: kGold, width: 1.8),
                ),
                child: const Icon(Icons.person_rounded, color: kGold, size: 32),
              ),
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kGreen,
                    border: Border.all(color: const Color(0xFF101432), width: 2.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _userFullName ?? _tr('Compte connecté', 'Connected Account'),
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            _maskedIdentity(_authIdentity),
            style: const TextStyle(color: Colors.white60, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() {
              _isLaunchProOffer = false;
              _modal = _PhoneModal.proPaywall;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [kGold.withOpacity(0.22), kGoldDeep.withOpacity(0.14)],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kGold.withOpacity(0.65)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.workspace_premium_rounded, color: kGold, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _isProUnlocked
                          ? _tr('WeerWi Pro actif (Sans publicité)', 'WeerWi Pro Active (Ad-Free)')
                          : _tr('Passer à WeerWi Pro (Sans publicité)', 'Upgrade to WeerWi Pro (Ad-Free)'),
                      style: const TextStyle(color: kGold, fontSize: 12.2, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: kGold, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                const Icon(Icons.my_location_rounded, color: kCyan, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${_tr('Zone GPS', 'GPS Zone')} : ${_city.flag} ${_city.name} ($_countryLabel)',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                Icon(
                  _notifSubscribed ? Icons.notifications_active_rounded : Icons.notifications_off_rounded,
                  color: _notifSubscribed ? kGreen : Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Notifications Push Abonnés', 'Subscriber Push Notifications'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _tr('Top 5 mondial, Hilal, Météo, Jours Blancs', 'Global Top 5, Hilal, Weather, White Days'),
                        style: const TextStyle(color: Colors.white54, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _notifSubscribed,
                  activeColor: kGreen,
                  onChanged: _toggleNotificationSubscription,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _weatherNotifSubscribed ? kCyan.withOpacity(0.35) : Colors.white12),
            ),
            child: Row(
              children: [
                Icon(
                  _weatherNotifSubscribed ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                  color: _weatherNotifSubscribed ? kCyan : Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Alertes Météo par Pays', 'Country Weather Alerts'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _tr(
                          'Météo en direct & vigilances ($_countryLabel · ${_notifLangLabel.isNotEmpty ? _notifLangLabel : '195 pays'})',
                          'Live weather & warnings ($_countryLabel · ${_notifLangLabel.isNotEmpty ? _notifLangLabel : '195 countries'})',
                        ),
                        style: const TextStyle(color: Colors.white54, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _weatherNotifSubscribed,
                  activeColor: kCyan,
                  onChanged: _notifSubscribed ? _toggleWeatherNotificationSubscription : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _nightVisionMode ? kRed.withOpacity(0.55) : Colors.white12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.remove_red_eye_rounded,
                  color: _nightVisionMode ? kRed : Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Mode Vision Nocturne (Rouge)', 'Red Night-Vision Mode'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _tr('Préserve la vue sur le terrain à l’observation', 'Preserves dark adaptation during sighting'),
                        style: const TextStyle(color: Colors.white54, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _nightVisionMode,
                  activeColor: kRed,
                  onChanged: (v) => setState(() => _nightVisionMode = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: kViolet.withOpacity(0.55)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onPressed: () {
                _countrySearchCtrl.clear();
                setState(() {
                  _continentFilter = 'ALL';
                  _switchingCountryFromProfile = true;
                  _modal = _PhoneModal.dialPicker;
                });
              },
              icon: const Icon(Icons.public_rounded, size: 15, color: kViolet),
              label: Text(
                '${_tr('Changer de pays', 'Switch Country')} (${_city.flag} $_countryLabel · 195)',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kCyan,
                    side: BorderSide(color: kCyan.withOpacity(0.5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: _gpsLoading
                      ? null
                      : () {
                          setState(() => _modal = _PhoneModal.none);
                          _authorizeAndDetectGps();
                        },
                  icon: const Icon(Icons.my_location_rounded, size: 14),
                  label: Text(_tr('Actualiser GPS', 'Refresh GPS'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kGold,
                    side: BorderSide(color: kGold.withOpacity(0.5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: () => setState(() => _modal = _PhoneModal.bulletin),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 14),
                  label: Text(_tr('Bulletin PDF', 'PDF Bulletin'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _modal = _PhoneModal.none),
                  child: Text(_tr('Fermer', 'Close'), style: const TextStyle(color: Colors.white70)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kRed.withOpacity(0.2),
                    foregroundColor: kRed,
                    side: BorderSide(color: kRed.withOpacity(0.6)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    try {
                      FirebaseAuth.instance.signOut();
                    } catch (_) {}
                    LocalCache.clearSession();
                    setState(() {
                      _modal = _PhoneModal.none;
                      _authIdentity = null;
                      _userFullName = null;
                      _isGuest = false;
                      _stage = _AppStage.login;
                    });
                  },
                  icon: const Icon(Icons.logout_rounded, size: 15),
                  label: Text(_tr('Déconnexion', 'Sign Out'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => setState(() {
                  _legalMode = 'privacy';
                  _modal = _PhoneModal.legalInfo;
                }),
                child: Text(_tr('Confidentialité', 'Privacy Policy'),
                    style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
              ),
              const Text('·', style: TextStyle(color: Colors.white30)),
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => setState(() {
                  _legalMode = 'terms';
                  _modal = _PhoneModal.legalInfo;
                }),
                child: Text(_tr('Conditions', 'Terms of Service'),
                    style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
              ),
              const Text('·', style: TextStyle(color: Colors.white30)),
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => AdMobService.showPrivacyOptionsForm(context, lang: _lang),
                child: Text(_tr('Préférences pub (RGPD)', 'Ad Privacy (GDPR)'),
                    style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w700)),
              ),
              const Text('·', style: TextStyle(color: Colors.white30)),
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => setState(() => _modal = _PhoneModal.deleteAccountConfirm),
                child: Text(_tr('Supprimer mon compte', 'Delete My Account'),
                    style: TextStyle(color: kRed.withOpacity(0.85), fontSize: 10.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeleteAccountConfirmModalCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kRed.withOpacity(0.65), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.7), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.delete_forever_rounded, color: kRed, size: 36),
          const SizedBox(height: 10),
          Text(
            _tr('Supprimer mon compte', 'Delete My Account'),
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            _tr(
              'Cette action supprime définitivement votre compte, vos préférences et vos abonnements aux notifications (conformité App Store & Play Store).',
              'This permanently deletes your account, preferences, and notification subscriptions (App Store & Play Store compliance).',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _modal = _PhoneModal.profile),
                  child: Text(_tr('Fermer', 'Close'), style: const TextStyle(color: Colors.white70)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kRed,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _deleteCurrentAccount,
                  child: Text(_tr('Supprimer', 'Delete'), style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegalInfoModalCard() {
    final isPriv = _legalMode == 'privacy';
    return Container(
      constraints: const BoxConstraints(maxHeight: 520),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kCyan.withOpacity(0.5), width: 1.3),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(isPriv ? Icons.shield_rounded : Icons.gavel_rounded, color: kCyan, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isPriv ? _tr('Politique de Confidentialité', 'Privacy Policy') : _tr('Conditions d’Utilisation', 'Terms of Service'),
                  style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const Divider(height: 12, color: Colors.white12),
          Flexible(
            child: SingleChildScrollView(
              child: Text(
                isPriv
                    ? _tr(
                        '• Localisation GPS : utilisée uniquement pour vos éphémérides NASA JPL DE421, les régions de votre pays et vos alertes météo en direct. Jamais revendue.\n\n'
                        '• Compte facultatif : vous pouvez utiliser WeerWi sans compte. Les comptes enregistrés sont stockés de manière sécurisée.\n\n'
                        '• Suppression : vous pouvez supprimer votre compte et vos abonnements push à tout moment depuis votre Profil.\n\n'
                        '• Version web : ${Api.privacyUrl(_lang)}',
                        '• GPS Location: used solely for NASA JPL DE421 ephemerides, country regions, and live weather alerts. Never sold.\n\n'
                        '• Optional Account: WeerWi can be used without an account. Registered accounts are stored securely.\n\n'
                        '• Deletion: you may permanently delete your account and push subscriptions anytime from Profile.\n\n'
                        '• Web URL: ${Api.privacyUrl(_lang)}',
                      )
                    : _tr(
                        '• Vocation scientifique : calculs basés sur NASA JPL DE421 et critères internationaux de Yallop (1997) & Odeh (2004).\n\n'
                        '• Annonces officielles : les débuts des mois lunaires (Ramadan, Aïd) relèvent des autorités religieuses officielles de chaque pays.\n\n'
                        '• Signalements communautaires : chaque observation déclarée est automatiquement vérifiée par nos algorithmes astronomiques.\n\n'
                        '• Version web : ${Api.termsUrl(_lang)}',
                        '• Scientific Purpose: based on NASA JPL DE421 ephemerides and international Yallop (1997) & Odeh (2004) criteria.\n\n'
                        '• Official Announcements: official starts of lunar months remain under each country’s religious committees.\n\n'
                        '• Community Sightings: every submitted sighting is automatically cross-checked against astronomical physics.\n\n'
                        '• Web URL: ${Api.termsUrl(_lang)}',
                      ),
                style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShareCardModalCard() {
    final d = _eveningData;
    final illum = toD(d?['illumination']) ?? 0;
    final waxing = (d?['waxing'] as bool?) ?? true;
    final phase = _tx(d?['phase']);
    final badge = _tx(d?['badge_text']);
    final col = levelColor(d?['badge_level'] as String?);
    final wx = d?['weather_current'] as Map<String, dynamic>?;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E122E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.55), width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.share_rounded, color: kGold, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('Partager la carte visuelle', 'Share Visual Card'),
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          RepaintBoundary(
            key: _shareCardKey,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF0B0F2C), Color(0xFF1A1645), Color(0xFF0A0D22)],
                ),
                border: Border.all(color: kGold.withOpacity(0.65), width: 1.5),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('🌙 WeerWi', style: TextStyle(color: kGold, fontWeight: FontWeight.w900, fontSize: 14)),
                      Text('${_city.flag} ${_city.name}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CustomPaint(size: const Size(86, 86), painter: MoonPainter(illumination: illum, waxing: waxing, glow: 0.9)),
                  const SizedBox(height: 10),
                  Text(phase, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text(frDate(_date, weekday: true, lang: _lang),
                      style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  const SizedBox(height: 8),
                  Pill(badge, col),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      Text('🌅 ${d?['sunset'] ?? '—'}', style: const TextStyle(color: kGold, fontSize: 12, fontWeight: FontWeight.bold)),
                      Text('🌙 ${d?['moonset'] ?? '—'}', style: const TextStyle(color: kCyan, fontSize: 12, fontWeight: FontWeight.bold)),
                      if (wx != null && wx['temp'] != null)
                        Text('${wx['icon'] ?? '🌤️'} ${(wx['temp'] as num).toStringAsFixed(0)}°C',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text('NASA JPL DE421 · Yallop & Odeh · 195 Countries',
                      style: TextStyle(color: Colors.white38, fontSize: 9.5)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: kInk,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _shareVisualCard,
              icon: const Icon(Icons.send_rounded, size: 16),
              label: Text(_tr('Partager (WhatsApp / Réseaux)', 'Share (WhatsApp / Social)'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportSightingModalCard() {
    final res = _lastSightingResult;
    final plausible = (res?['scientifically_plausible'] as bool?) ?? false;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.55), width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.visibility_rounded, color: kGold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('Déclarer une observation', 'Report Crescent Sighting'),
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          Text(
            '${_city.flag} ${_city.name}, $_countryLabel • ${frDate(_date, lang: _lang)}',
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _miniChip(
                  _tr('Œil nu', 'Naked eye'),
                  _sightingMethod == 'naked_eye',
                  kGold,
                  () => setState(() => _sightingMethod = 'naked_eye'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _miniChip(
                  _tr('Jumelles', 'Binoculars'),
                  _sightingMethod == 'binoculars',
                  kCyan,
                  () => setState(() => _sightingMethod = 'binoculars'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _miniChip(
                  _tr('Télescope', 'Telescope'),
                  _sightingMethod == 'telescope',
                  kViolet,
                  () => setState(() => _sightingMethod = 'telescope'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _sightingNoteCtrl,
            maxLines: 2,
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
            decoration: InputDecoration(
              hintText: _tr('Note d’observation (ex : ciel dégagé à l’ouest)…', 'Sighting note (e.g. clear western horizon)…'),
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 11.5),
              filled: true,
              fillColor: Colors.white.withOpacity(0.05),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          if (res != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (plausible ? kGreen : kRed).withOpacity(0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (plausible ? kGreen : kRed).withOpacity(0.6)),
              ),
              child: Text(
                plausible
                    ? _tr('✅ Observation cohérente avec NASA JPL DE421 (${res['astro_verdict']}).',
                        '✅ Sighting consistent with NASA JPL DE421 (${res['astro_verdict']}).')
                    : _tr('⚠️ Alerte scientifique : le croissant est calculé invisible à cette position (${res['astro_verdict']}).',
                        '⚠️ Scientific alert: crescent is calculated invisible at this location (${res['astro_verdict']}).'),
                style: TextStyle(color: plausible ? kGreen : kRed, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: kInk,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _submittingSighting ? null : _submitCommunitySighting,
              icon: _submittingSighting
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: kInk))
                  : const Icon(Icons.verified_rounded, size: 17),
              label: Text(
                _tr('Vérifier & Publier (NASA DE421)', 'Verify & Submit (NASA DE421)'),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _qiblaRelativeHint(double relDelta, {required bool isSun}) {
    final d = ((relDelta + 540) % 360) - 180;
    if (isSun) {
      if (d.abs() <= 22) return _tr('Face au Soleil (☀️) : la Kaaba est droit devant vous\u00A0!', 'Face the Sun (☀️): the Kaaba is straight ahead!');
      if (d > 22 && d <= 68) return _tr('Face au Soleil (☀️) : la Kaaba est légèrement sur votre droite', 'Face the Sun (☀️): the Kaaba is slightly to your right');
      if (d > 68 && d <= 112) return _tr('Face au Soleil (☀️) : la Kaaba est sur votre droite', 'Face the Sun (☀️): the Kaaba is to your right');
      if (d > 112 && d <= 158) return _tr('Face au Soleil (☀️) : la Kaaba est derrière vous à droite', 'Face the Sun (☀️): the Kaaba is behind you to the right');
      if (d.abs() > 158) return _tr('Dos au Soleil (☀️) : la Kaaba est droit devant vous\u00A0!', 'Turn your back to the Sun (☀️): the Kaaba is straight ahead!');
      if (d < -112) return _tr('Face au Soleil (☀️) : la Kaaba est derrière vous à gauche', 'Face the Sun (☀️): the Kaaba is behind you to the left');
      if (d < -68) return _tr('Face au Soleil (☀️) : la Kaaba est sur votre gauche', 'Face the Sun (☀️): the Kaaba is to your left');
      return _tr('Face au Soleil (☀️) : la Kaaba est légèrement sur votre gauche', 'Face the Sun (☀️): the Kaaba is slightly to your left');
    } else {
      if (d.abs() <= 25) return _tr('Face à la Lune (🌙) : la Kaaba est droit devant vous\u00A0!', 'Face the Moon (🌙): the Kaaba is straight ahead!');
      if (d.abs() > 155) return _tr('Dos à la Lune (🌙) : la Kaaba est droit devant vous\u00A0!', 'Turn your back to the Moon (🌙): the Kaaba is straight ahead!');
      if (d > 0) return _tr('Face à la Lune (🌙) : la Kaaba est sur votre droite', 'Face the Moon (🌙): the Kaaba is to your right');
      return _tr('Face à la Lune (🌙) : la Kaaba est sur votre gauche', 'Face the Moon (🌙): the Kaaba is to your left');
    }
  }

  double _computeQiblaDeg(double lat, double lon) {
    const kaabaLat = 21.4225 * math.pi / 180.0;
    const kaabaLon = 39.8262 * math.pi / 180.0;
    final latR = lat * math.pi / 180.0;
    final lonR = lon * math.pi / 180.0;
    final dlon = kaabaLon - lonR;
    final y = math.sin(dlon) * math.cos(kaabaLat);
    final x = math.cos(latR) * math.sin(kaabaLat) - math.sin(latR) * math.cos(kaabaLat) * math.cos(dlon);
    return (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;
  }

  Future<void> _loadQiblaLandmarks(double lat, double lon) async {
    if (_loadingQiblaLandmarks) return;
    setState(() => _loadingQiblaLandmarks = true);
    try {
      final data = await Api.qiblaLandmarks(lat, lon, lang: _lang);
      if (mounted) {
        setState(() => _qiblaLandmarksData = data);
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingQiblaLandmarks = false);
    }
  }

  Future<void> _locateForQiblaMap() async {
    if (_qiblaLocating) return;
    setState(() => _qiblaLocating = true);
    double targetLat = _qiblaLiveLat ?? _city.lat;
    double targetLon = _qiblaLiveLon ?? _city.lon;
    try {
      double? lat;
      double? lon;
      if (kIsWeb) {
        final res = await QiblaWebSensor.locateBrowser();
        if (res != null) {
          lat = res.$1;
          lon = res.$2;
        }
      } else {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
          ).timeout(const Duration(seconds: 8));
          lat = pos.latitude;
          lon = pos.longitude;
        }
      }
      if (mounted && lat != null && lon != null) {
        targetLat = lat;
        targetLon = lon;
        setState(() {
          _qiblaLiveLat = lat;
          _qiblaLiveLon = lon;
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _qiblaLocating = false);
      _loadQiblaLandmarks(targetLat, targetLon);
    }
  }

  Color _poiHexColor(String? hex) {
    final clean = (hex ?? '#3B82F6').replaceAll('#', '');
    final val = int.tryParse('FF$clean', radix: 16) ?? 0xFF3B82F6;
    return Color(val);
  }

  Widget _buildOsmTileCanvas({
    required double lat,
    required double lon,
    required double qiblaDeg,
    required int zoom,
    required bool fullScreen,
    bool satellite = false,
    List<Map<String, dynamic>> landmarks = const [],
    String? bestLandmarkName,
  }) {
    final n = math.pow(2.0, zoom);
    final latRad = lat * math.pi / 180.0;
    final fx = (lon + 180.0) / 360.0 * n;
    final fy = (1.0 - math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) / 2.0 * n;
    final tx = fx.floor();
    final ty = fy.floor();
    final subX = (fx - tx) * 256.0;
    final subY = (fy - ty) * 256.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewW = constraints.maxWidth.isFinite ? constraints.maxWidth : 236.0;
        final viewH = constraints.maxHeight.isFinite ? constraints.maxHeight : 236.0;
        final halfCols = ((viewW / 2.0) / 256.0).ceil() + 1;
        final halfRows = ((viewH / 2.0) / 256.0).ceil() + 1;
        final totalW = (2 * halfCols + 1) * 256.0;
        final totalH = (2 * halfRows + 1) * 256.0;
        final leftOffset = (viewW / 2.0) - (halfCols * 256.0 + subX);
        final topOffset = (viewH / 2.0) - (halfRows * 256.0 + subY);

        // Projection Web Mercator exacte des lieux du quartier (zéro chevauchement + bascule gauche/droite près du bord !)
        final List<Widget> poiPins = [];
        if (fullScreen && landmarks.isNotEmpty) {
          // Place toujours le repère sélectionné / optimal en premier pour garantir sa visibilité parfaite
          final ordered = List<Map<String, dynamic>>.from(landmarks)
            ..sort((a, b) {
              final aBest = bestLandmarkName != null && a['name'] == bestLandmarkName;
              final bBest = bestLandmarkName != null && b['name'] == bestLandmarkName;
              if (aBest != bBest) return aBest ? -1 : 1;
              return ((a['distance_m'] as num?) ?? 999).compareTo((b['distance_m'] as num?) ?? 999);
            });
          final List<Rect> placedRects = [
            Rect.fromCenter(center: Offset(viewW / 2.0, viewH / 2.0), width: 58, height: 58),
          ];
          for (final lm in ordered) {
            final pLat = toD(lm['lat']);
            final pLon = toD(lm['lon']);
            if (pLat == null || pLon == null) continue;
            final pLatRad = pLat * math.pi / 180.0;
            final pFx = (pLon + 180.0) / 360.0 * n;
            final pFy = (1.0 - math.log(math.tan(pLatRad) + 1.0 / math.cos(pLatRad)) / math.pi) / 2.0 * n;
            final px = (viewW / 2.0) + (pFx - fx) * 256.0;
            final py = (viewH / 2.0) + (pFy - fy) * 256.0;
            if (px < 24 || px > viewW - 24 || py < 88 || py > viewH - 142) continue;

            final isBest = bestLandmarkName != null && lm['name'] == bestLandmarkName;
            final labelOnLeft = px > viewW - 146;
            const double pillW = 112.0;
            const double badgeD = 24.0;
            final double widgetW = badgeD + 4 + pillW;
            final double leftPos = (labelOnLeft ? (px - widgetW + badgeD / 2) : (px - badgeD / 2))
                .clamp(8.0, math.max(8.0, viewW - widgetW - 8.0));
            final double topPos = (py - badgeD / 2).clamp(80.0, math.max(80.0, viewH - 146.0));
            final candidateRect = Rect.fromLTWH(leftPos - 4, topPos - 3, widgetW + 8, badgeD + 6);

            final overlaps = placedRects.any((r) => r.overlaps(candidateRect));
            if (overlaps && !isBest) continue;
            placedRects.add(candidateRect);

            final pinCol = isBest ? kGreen : _poiHexColor(lm['color'] as String?);
            final icon = (lm['icon'] as String?) ?? '📍';
            final name = (lm['name'] as String?) ?? '';
            final pinBadge = Container(
              width: isBest ? 25 : 22,
              height: isBest ? 25 : 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: pinCol,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: isBest ? 2.2 : 1.6),
                boxShadow: [
                  BoxShadow(
                    color: isBest ? kGreen.withOpacity(0.8) : Colors.black.withOpacity(0.45),
                    blurRadius: isBest ? 10 : 5,
                  ),
                ],
              ),
              child: Text(icon, style: TextStyle(fontSize: isBest ? 11.5 : 10)),
            );
            final pinLabel = Container(
              constraints: const BoxConstraints(maxWidth: pillW),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
              decoration: BoxDecoration(
                color: isBest ? const Color(0xF20B4D32) : const Color(0xEEFFFFFF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isBest ? kGreen : pinCol.withOpacity(0.85),
                  width: isBest ? 1.5 : 1.0,
                ),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.28), blurRadius: 4)],
              ),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isBest ? Colors.white : const Color(0xFF111827),
                  fontSize: isBest ? 9.8 : 9.0,
                  fontWeight: FontWeight.w900,
                ),
              ),
            );
            poiPins.add(
              Positioned(
                left: leftPos,
                top: topPos,
                child: GestureDetector(
                  onTap: () => setState(() => _selectedQiblaPoiName = name),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: labelOnLeft
                        ? [pinLabel, const SizedBox(width: 4), pinBadge]
                        : [pinBadge, const SizedBox(width: 4), pinLabel],
                  ),
                ),
              ),
            );
          }
        }

        return Stack(
          children: [
            Positioned(
              left: leftOffset,
              top: topOffset,
              width: totalW,
              height: totalH,
              child: Column(
                children: [
                  for (int dy = -halfRows; dy <= halfRows; dy++)
                    Row(
                      children: [
                        for (int dx = -halfCols; dx <= halfCols; dx++)
                          Image.network(
                            (satellite ? Api.satTileTemplate : Api.planTileTemplate)
                                .replaceAll('{z}', '$zoom')
                                .replaceAll('{x}', '${tx + dx}')
                                .replaceAll('{y}', '${ty + dy}'),
                            width: 256,
                            height: 256,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Image.network(
                              'https://tile.openstreetmap.org/$zoom/${tx + dx}/${ty + dy}.png',
                              width: 256,
                              height: 256,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 256,
                                height: 256,
                                color: const Color(0xFF151E3F),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: QiblaMapOverlayPainter(
                  qiblaDeg: qiblaDeg,
                  westLabel: const ['fr', 'es', 'pt', 'it'].contains(_lang) ? 'O' : 'W',
                  fullScreen: fullScreen,
                ),
              ),
            ),
            ...poiPins,
          ],
        );
      },
    );
  }

  Widget _buildQiblaStreetMapWidget(double lat, double lon, double qiblaDeg) {
    final mapLat = _qiblaLiveLat ?? lat;
    final mapLon = _qiblaLiveLon ?? lon;
    final mapQDeg = _qiblaLiveLat != null ? _computeQiblaDeg(mapLat, mapLon) : qiblaDeg;
    const double viewSize = 236.0;

    return GestureDetector(
      onTap: () {
        setState(() => _modal = _PhoneModal.qiblaMapFullScreen);
        if (_qiblaLandmarksData == null) {
          _loadQiblaLandmarks(mapLat, mapLon);
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: viewSize,
          height: viewSize,
          decoration: BoxDecoration(
            color: const Color(0xFF0E1630),
            border: Border.all(color: kGreen.withOpacity(0.8), width: 1.8),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: _buildOsmTileCanvas(
                  lat: mapLat,
                  lon: mapLon,
                  qiblaDeg: mapQDeg,
                  zoom: 16,
                  fullScreen: false,
                ),
              ),
              // Badge cliquable « Plein écran » en haut à droite
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xDD0A0E26),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kGreen.withOpacity(0.85), width: 1.1),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 8)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.open_in_full_rounded, color: kGreen, size: 12),
                      const SizedBox(width: 4),
                      Text(
                        _tr('Plein écran', 'Full Screen'),
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xCC07091C),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('© OpenStreetMap', style: TextStyle(color: Colors.white60, fontSize: 8.5)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQiblaFullScreenMapOverlay() {
    final mapLat = _qiblaLiveLat ?? _city.lat;
    final mapLon = _qiblaLiveLon ?? _city.lon;
    final qDeg = _qiblaLiveLat != null
        ? _computeQiblaDeg(mapLat, mapLon)
        : (toD((_eveningData?['qibla'] as Map<String, dynamic>?)?['bearing_deg']) ?? _computeQiblaDeg(mapLat, mapLon));
    final hasExactGps = _qiblaLiveLat != null;
    final lmList = ((_qiblaLandmarksData?['landmarks'] as List?) ?? []).cast<Map<String, dynamic>>();
    final defaultBestLm = _qiblaLandmarksData?['qibla_landmark'] as Map<String, dynamic>?;
    final activeLm = _selectedQiblaPoiName != null
        ? lmList.cast<Map<String, dynamic>?>().firstWhere(
              (x) => x?['name'] == _selectedQiblaPoiName,
              orElse: () => defaultBestLm,
            )
        : defaultBestLm;
    final bestLmName = activeLm?['name'] as String?;
    final streetLabel = (_qiblaLandmarksData?['street'] as String?) ?? '';
    String guidanceLabel;
    if (activeLm != null && _selectedQiblaPoiName != null && activeLm['name'] == _selectedQiblaPoiName) {
      final d = toD(activeLm['qibla_delta_deg']) ?? 0.0;
      final ic = (activeLm['icon'] as String?) ?? '📍';
      final nm = (activeLm['name'] as String?) ?? '';
      final dm = ((activeLm['distance_m'] as num?) ?? 0).toInt();
      guidanceLabel = translateQiblaPoiGuidance(_lang, ic, nm, dm, d);
    } else {
      guidanceLabel = (_qiblaLandmarksData?['qibla_guidance'] as String?) ??
          _tr(
            'Votre rue exacte au centre — suivez le trait vert directement vers la Kaaba (La Mecque).',
            'Your exact street at center — follow the green line straight to the Kaaba (Makkah).',
          );
    }

    return Material(
      color: const Color(0xFF0A0E26),
      child: Stack(
        children: [
          // Carte plein écran bord-à-bord façon Google Maps + lieux proches (pharmacies, mosquées, boulangeries, restos)
          Positioned.fill(
            child: _buildOsmTileCanvas(
              lat: mapLat,
              lon: mapLon,
              qiblaDeg: qDeg,
              zoom: _qiblaMapZoom,
              fullScreen: true,
              satellite: _qiblaSatellite,
              landmarks: lmList,
              bestLandmarkName: bestLmName,
            ),
          ),
          // Barre flottante supérieure (rue exacte + badge GPS précis)
          Positioned(
            left: 12,
            right: 12,
            top: 10,
            child: SafeArea(
              bottom: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xEC0C122D),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: kGreen.withOpacity(0.8), width: 1.4),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.55), blurRadius: 16)],
                ),
                child: Row(
                  children: [
                    const Text('🕋', style: TextStyle(fontSize: 19)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _tr('Direction Qibla • La Mecque', 'Qibla Direction • Makkah'),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                                ),
                              ),
                              if (hasExactGps) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: kGreen.withOpacity(0.22),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: kGreen),
                                  ),
                                  child: Text(
                                    _tr('GPS précis', 'Exact GPS'),
                                    style: const TextStyle(color: kGreen, fontSize: 9, fontWeight: FontWeight.w900),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            streetLabel.isNotEmpty
                                ? '📍 $streetLabel'
                                : '${_city.flag} ${_city.name}, $_countryLabel',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _modal = _PhoneModal.qiblaFinder),
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Contrôles Satellite/Plan, Zoom (+/-) et bouton GPS « Me localiser »
          Positioned(
            right: 10,
            bottom: lmList.isNotEmpty ? 128 : 88,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => setState(() => _qiblaSatellite = !_qiblaSatellite),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xEC0C122D),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _qiblaSatellite ? kCyan : kGold.withOpacity(0.75), width: 1.2),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 8)],
                    ),
                    child: Text(
                      _qiblaSatellite ? '🗺️ ${_tr('Plan', 'Map')}' : '🛰️ ${_tr('Satellite', 'Satellite')}',
                      style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _mapRoundBtn(
                  icon: Icons.add_rounded,
                  enabled: _qiblaMapZoom < 18,
                  onTap: () => setState(() => _qiblaMapZoom = (_qiblaMapZoom + 1).clamp(15, 18)),
                ),
                const SizedBox(height: 7),
                _mapRoundBtn(
                  icon: Icons.remove_rounded,
                  enabled: _qiblaMapZoom > 15,
                  onTap: () => setState(() => _qiblaMapZoom = (_qiblaMapZoom - 1).clamp(15, 18)),
                ),
                const SizedBox(height: 9),
                InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: _locateForQiblaMap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF0E7C52), kGreen]),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [BoxShadow(color: kGreen.withOpacity(0.45), blurRadius: 12)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _qiblaLocating
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: kInk),
                              )
                            : const Icon(Icons.my_location_rounded, size: 15, color: kInk),
                        const SizedBox(width: 5),
                        Text(
                          _tr('Me localiser', 'Locate Me'),
                          style: const TextStyle(color: kInk, fontSize: 11, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Bandeau bas : lieux proches du quartier (pharmacies, mosquées, boulangeries, restos) + guidage Qibla par repère
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (lmList.isNotEmpty) ...[
                    SizedBox(
                      height: 30,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: math.min(lmList.length, 10),
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (_, idx) {
                          final item = lmList[idx];
                          final itemName = (item['name'] as String?) ?? '';
                          final isBest = bestLmName != null && itemName == bestLmName;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() => _selectedQiblaPoiName = itemName),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: isBest ? const Color(0xF20D5838) : const Color(0xE80C122D),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isBest ? kGreen : Colors.white24,
                                  width: isBest ? 1.5 : 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${item['icon'] ?? '📍'} ', style: const TextStyle(fontSize: 11)),
                                  Text(
                                    '$itemName · ${item['distance_m']} m',
                                    style: TextStyle(
                                      color: isBest ? Colors.white : Colors.white.withOpacity(0.9),
                                      fontSize: 10,
                                      fontWeight: isBest ? FontWeight.w900 : FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xF20B4830), Color(0xF20C122D)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kGreen.withOpacity(0.85), width: 1.4),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 12)],
                    ),
                    child: Row(
                      children: [
                        _loadingQiblaLandmarks
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: kGreen),
                              )
                            : const Icon(Icons.navigation_rounded, color: kGreen, size: 19),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _loadingQiblaLandmarks && lmList.isEmpty
                                ? _tr(
                                    'Recherche des mosquées, pharmacies, boulangeries et restaurants proches…',
                                    'Finding nearby mosques, pharmacies, bakeries & restaurants…',
                                  )
                                : guidanceLabel,
                            style: const TextStyle(color: Colors.white, fontSize: 11.2, fontWeight: FontWeight.w800, height: 1.28),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapRoundBtn({required IconData icon, required bool enabled, required VoidCallback onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: enabled ? onTap : null,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0xE60C122D),
          shape: BoxShape.circle,
          border: Border.all(color: enabled ? kGold.withOpacity(0.75) : Colors.white12, width: 1.2),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 8)],
        ),
        child: Icon(icon, color: enabled ? Colors.white : Colors.white30, size: 20),
      ),
    );
  }

  Widget _buildQiblaFinderModalCard() {
    final q = (_eveningData?['qibla'] as Map<String, dynamic>?) ?? {};
    final qDeg = toD(q['bearing_deg']) ?? 74.0;
    final sunNowAz = toD(q['sun_now_az']) ?? toD(_eveningData?['sun_azimuth_deg']) ?? 255.0;
    final sunNowAlt = toD(q['sun_now_alt']) ?? -10.0;
    final moonNowAz = toD(q['moon_now_az']) ?? toD(_eveningData?['moon_azimuth_deg']) ?? 260.0;
    final moonNowAlt = toD(q['moon_now_alt']) ?? -10.0;
    final useSunRef = sunNowAlt > -4.0 || moonNowAlt <= 0.0;
    final refAz = useSunRef ? sunNowAz : moonNowAz;

    final hasLiveSensor = _compassHeading != null;
    final heading = _compassHeading;
    final delta = heading != null ? (((qDeg - heading + 540) % 360) - 180) : 0.0;
    final aligned = _qiblaMode == 0 && hasLiveSensor && delta.abs() <= 6.0;
    final needsIosPerm = kIsWeb && !hasLiveSensor && !_compassPermissionRequested && QiblaWebSensor.needsPermission();
    final isSecure = !kIsWeb || QiblaWebSensor.isSecureContext();

    final String statusText;
    final Color statusCol;
    final IconData statusIcon;
    if (_qiblaMode == 1) {
      statusText = _qiblaRelativeHint(qDeg - refAz, isSun: useSunRef);
      statusCol = kGreen;
      statusIcon = useSunRef ? Icons.wb_sunny_rounded : Icons.nightlight_round;
    } else if (_qiblaMode == 2) {
      statusText = (_qiblaLandmarksData?['qibla_guidance'] as String?) ??
          _tr(
            'Flèche verte depuis votre rue vers La Mecque (sans boussole)',
            'Green arrow from your exact street toward Makkah (no compass needed)',
          );
      statusCol = kGreen;
      statusIcon = Icons.map_rounded;
    } else if (aligned) {
      statusText = _tr('Vous êtes face à la Qibla (La Mecque) !', 'You are facing the Qibla (Makkah)!');
      statusCol = kGreen;
      statusIcon = Icons.check_circle_rounded;
    } else if (!hasLiveSensor) {
      statusText = _tr('Tournez votre appareil vers la Kaaba', 'Turn your device toward the Kaaba');
      statusCol = kGold;
      statusIcon = Icons.explore_rounded;
    } else if (delta > 0) {
      statusText = _tr('Tournez à droite vers la Kaaba', 'Turn right toward the Kaaba');
      statusCol = kGold;
      statusIcon = Icons.rotate_right_rounded;
    } else {
      statusText = _tr('Tournez à gauche vers la Kaaba', 'Turn left toward the Kaaba');
      statusCol = kGold;
      statusIcon = Icons.rotate_left_rounded;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: aligned
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0E5A3B), Color(0xFF083523)],
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF12183C), Color(0xFF0B1028)],
              ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: aligned ? kGreen : kGold.withOpacity(0.55),
          width: aligned ? 2.4 : 1.4,
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.72), blurRadius: 28),
          if (aligned) BoxShadow(color: kGreen.withOpacity(0.55), blurRadius: 34, spreadRadius: 2),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text('🕋', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr('Direction Qibla • La Mecque', 'Qibla Direction • Makkah'),
                      style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      '${_city.flag} ${_city.name}, $_countryLabel',
                      style: TextStyle(color: aligned ? Colors.white70 : Colors.white60, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 3 modes intégrés : fonctionne sur 100% des téléphones & ordinateurs (avec ou sans puce boussole !)
          Row(
            children: [
              Expanded(
                child: _miniChip(
                  '🧭 ${_tr('Boussole', 'Compass')}',
                  _qiblaMode == 0,
                  aligned ? kGreen : kCyan,
                  () => setState(() => _qiblaMode = 0),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _miniChip(
                  '☀️ ${_tr('Soleil / Lune', 'Sun / Moon')}',
                  _qiblaMode == 1,
                  kGold,
                  () => setState(() => _qiblaMode = 1),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _miniChip(
                  '🗺️ ${_tr('Carte', 'Street Map')}',
                  _qiblaMode == 2,
                  kGreen,
                  () {
                    setState(() => _qiblaMode = 2);
                    if (_qiblaLandmarksData == null) {
                      _loadQiblaLandmarks(_qiblaLiveLat ?? _city.lat, _qiblaLiveLon ?? _city.lon);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Bandeau de posture clair (aucun chiffre technique)
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: aligned ? kGreen.withOpacity(0.28) : statusCol.withOpacity(0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: aligned ? kGreen : statusCol.withOpacity(0.75), width: aligned ? 1.8 : 1.3),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(statusIcon, color: aligned ? Colors.white : statusCol, size: 17),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    statusText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: aligned ? Colors.white : statusCol,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Visualisation selon le mode actif
          if (_qiblaMode == 0)
            SizedBox(
              width: 232,
              height: 232,
              child: CustomPaint(
                painter: QiblaWatchPainter(
                  qiblaDeg: qDeg,
                  headingDeg: heading,
                  westLabel: const ['fr', 'es', 'pt', 'it'].contains(_lang) ? 'O' : 'W',
                ),
              ),
            )
          else if (_qiblaMode == 1)
            SizedBox(
              width: 232,
              height: 232,
              child: CustomPaint(
                painter: QiblaSunMoonPainter(
                  qiblaDeg: qDeg,
                  refAzimuthDeg: refAz,
                  isSun: useSunRef,
                ),
              ),
            )
          else
            _buildQiblaStreetMapWidget(_city.lat, _city.lon, qDeg),
          const SizedBox(height: 9),
          if (_qiblaMode == 0) ...[
            Text(
              _tr(
                'Tenez votre appareil à plat et tournez jusqu’à ce que l’aiguille rejoigne la Kaaba. Tout le bloc passe en vert une fois aligné.',
                'Hold your device flat and rotate until the needle reaches the Kaaba. The entire card turns green when aligned.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: aligned ? Colors.white : Colors.white70, fontSize: 10.8, height: 1.32),
            ),
            const SizedBox(height: 9),
            if (hasLiveSensor)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (aligned ? Colors.white : kCyan).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: (aligned ? kGreen : kCyan).withOpacity(0.55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sensors_rounded, size: 14, color: aligned ? Colors.white : kCyan),
                    const SizedBox(width: 6),
                    Text(
                      _tr('Capteur boussole actif en direct', 'Live compass sensor active'),
                      style: TextStyle(
                        color: aligned ? Colors.white : kCyan,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              )
            else if (needsIosPerm)
              SizedBox(
                height: 36,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kGold,
                    foregroundColor: kInk,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: () async {
                    await QiblaWebSensor.requestPermission();
                    QiblaWebSensor.start(_onCompassHeading);
                    if (mounted) setState(() => _compassPermissionRequested = true);
                  },
                  icon: const Icon(Icons.explore_rounded, size: 16),
                  label: Text(
                    _tr('Activer le capteur boussole', 'Enable Compass Sensor'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kGold.withOpacity(0.32)),
                ),
                child: Column(
                  children: [
                    Text(
                      !isSecure
                          ? _tr(
                              'Navigateur en HTTP : les téléphones exigent HTTPS ou l’app mobile pour la boussole. Utilisez dès maintenant Soleil/Lune ou la Carte ci-dessous (sans boussole) !',
                              'No compass chip detected (or HTTP browser). No need to install another app — use Sun/Moon or Street Map right here!',
                            )
                          : _tr(
                              'Aucune puce boussole détectée sur cet appareil. Pas besoin de télécharger une autre app : utilisez Soleil/Lune ou la Carte ci-dessous !',
                              'No compass chip detected (or HTTP browser). No need to install another app — use Sun/Moon or Street Map right here!',
                            ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 10.2, height: 1.3),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _qiblaMode = 1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: kGold.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: kGold.withOpacity(0.65)),
                              ),
                              child: Text(
                                '☀️ ${_tr('Soleil / Lune', 'Sun / Moon')}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _qiblaMode = 2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: kGreen.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: kGreen.withOpacity(0.65)),
                              ),
                              child: Text(
                                '🗺️ ${_tr('Carte', 'Street Map')}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: kGreen, fontSize: 10.5, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ] else if (_qiblaMode == 1)
            Text(
              _tr(
                '100 % autonome (NASA JPL DE421) — fonctionne sur tous les téléphones même sans capteur boussole.',
                '100% self-contained (NASA JPL DE421) — works on every phone even without a compass chip.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 10.5, height: 1.3),
            )
          else
            Text(
              _tr(
                'Touchez la carte pour l’agrandir en plein écran, vous localiser précisément et voir votre rue avec le trait vert vers La Mecque.',
                'Tap map for full screen',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 10.5, height: 1.3),
            ),
        ],
      ),
    );
  }

  Widget _buildPrayerSettingsModalCard() {
    final methods = [
      ('auto', _tr('Auto (Pays)', 'Auto (Country)')),
      ('mwl', 'MWL (18°/17°)'),
      ('umm_al_qura', 'Umm al-Qura'),
      ('isna', 'ISNA (15°)'),
      ('egypt', _tr('Égypte', 'Egypt')),
      ('karachi', 'Karachi'),
      ('uoif', 'UOIF (12°)'),
    ];
    final p = (_eveningData?['prayers'] as Map<String, dynamic>?) ?? {};
    final prayerRows = [
      ('fajr', 'Fajr', (p['fajr'] as String?) ?? '—', Icons.bedtime_rounded),
      ('dhuhr', 'Dhuhr', (p['dhuhr'] as String?) ?? '—', Icons.wb_sunny_rounded),
      ('asr', 'Asr', (p['asr'] as String?) ?? '—', Icons.sunny_snowing),
      ('maghrib', 'Maghrib', (p['maghrib'] as String?) ?? '—', Icons.nights_stay_rounded),
      ('isha', 'Isha', (p['isha'] as String?) ?? '—', Icons.dark_mode_rounded),
    ];

    return Container(
      constraints: const BoxConstraints(maxHeight: 610),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGreen.withOpacity(0.6), width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.7), blurRadius: 28)],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.notifications_active_rounded, color: kGreen, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('Adhan, Muezzins & Alertes Prières', 'Adhan, Muezzins & Prayer Alarms'),
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    WeerWiAdhanPlayer.stop();
                    setState(() => _modal = _PhoneModal.none);
                  },
                  icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 1. Catalogue des Muezzins authentiques avec bouton Écouter / Stop
            Row(
              children: [
                const Icon(Icons.record_voice_over_rounded, color: kGold, size: 15),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _tr('Choisir votre Muezzin (Sonnerie Adhan)', 'Choose Your Muezzin (Adhan Voice)'),
                    style: const TextStyle(color: kGold, fontSize: 11.5, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...kWeerWiMuezzins.map((m) {
              final selected = normalizeMuezzinId(_prayerSound) == m.id;
              final isPlayingThis = WeerWiAdhanPlayer.playingId == m.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: selected ? kGold.withOpacity(0.14) : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: selected ? kGold : (isPlayingThis ? kCyan : Colors.white12),
                    width: selected ? 1.4 : 1.0,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: () {
                    setState(() => _prayerSound = m.id);
                    _saveAndSyncPrayerSettings();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Row(
                      children: [
                        Icon(
                          selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          color: selected ? kGold : Colors.white38,
                          size: 17,
                        ),
                        const SizedBox(width: 7),
                        Text(m.icon, style: const TextStyle(fontSize: 17)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.title(_lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: selected ? kGold : Colors.white,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                m.subtitle(_lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white54, fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                        if (m.id != 'silent') ...[
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () async {
                              if (isPlayingThis) {
                                await WeerWiAdhanPlayer.stop();
                                if (mounted) setState(() {});
                              } else {
                                await WeerWiAdhanPlayer.play(
                                  m.id,
                                  onStateChanged: () {
                                    if (mounted) setState(() {});
                                  },
                                );
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: isPlayingThis ? kRed.withOpacity(0.22) : kCyan.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: isPlayingThis ? kRed : kCyan.withOpacity(0.6)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isPlayingThis ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                    color: isPlayingThis ? kRed : kCyan,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    isPlayingThis ? _tr('Stop', 'Stop') : _tr('Écouter', 'Listen'),
                                    style: TextStyle(
                                      color: isPlayingThis ? kRed : kCyan,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
            if (findMuezzinById(_prayerSound).isAdhanVoice) ...[
              Container(
                margin: const EdgeInsets.only(top: 2, bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: kCyan.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kCyan.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.wb_twilight_rounded, color: kCyan, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr('Adhan spécial Fajr (La Mecque)', 'Special Fajr Adhan (Makkah)'),
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '« As-salatu khayrun min an-nawm »',
                            style: TextStyle(color: kCyan.withOpacity(0.85), fontSize: 9.8, fontStyle: FontStyle.italic),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () async {
                        if (WeerWiAdhanPlayer.playingId == 'fajr_preview') {
                          await WeerWiAdhanPlayer.stop();
                        } else {
                          await WeerWiAdhanPlayer.play(
                            'adhan_makkah',
                            isFajrPrayer: true,
                            fajrSpecial: true,
                            onStateChanged: () {
                              if (mounted) setState(() {});
                            },
                          );
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        child: Icon(Icons.volume_up_rounded, color: kCyan.withOpacity(0.9), size: 16),
                      ),
                    ),
                    Switch(
                      value: _prayerFajrSpecial,
                      activeColor: kCyan,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (v) {
                        setState(() => _prayerFajrSpecial = v);
                        _saveAndSyncPrayerSettings();
                      },
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            // 2. Prières activées & Délai
            Row(
              children: [
                Expanded(
                  child: Text(
                    _tr('Alarmes prières (7 jours)', 'Prayer Alarms (7 days)'),
                    style: const TextStyle(color: kGreen, fontSize: 11.5, fontWeight: FontWeight.w900),
                  ),
                ),
                _miniChip(
                  _tr('À l’heure', 'At exact time'),
                  _prayerLeadMin == 0,
                  kGreen,
                  () {
                    setState(() => _prayerLeadMin = 0);
                    _saveAndSyncPrayerSettings();
                  },
                ),
                const SizedBox(width: 5),
                _miniChip(
                  _tr('10 min avant', '10 min before'),
                  _prayerLeadMin == 10,
                  kGold,
                  () {
                    setState(() => _prayerLeadMin = 10);
                    _saveAndSyncPrayerSettings();
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...prayerRows.map((row) {
              final on = _prayerAlarms[row.$1] == true;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: on ? kGreen.withOpacity(0.11) : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: on ? kGreen.withOpacity(0.5) : Colors.white10),
                ),
                child: Row(
                  children: [
                    Icon(row.$4, size: 16, color: on ? kGreen : Colors.white54),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        row.$2,
                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    Text(
                      row.$3,
                      style: TextStyle(color: on ? kGold : Colors.white60, fontSize: 12.5, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(width: 6),
                    Switch(
                      value: on,
                      activeColor: kGreen,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (v) {
                        setState(() => _prayerAlarms[row.$1] = v);
                        _saveAndSyncPrayerSettings();
                      },
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            // 3. Méthode de calcul officielle
            Text(
              _tr('Méthode de calcul officielle', 'Calculation Method'),
              style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: methods.map((m) {
                final active = _prayerMethod == m.$1;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    setState(() => _prayerMethod = m.$1);
                    _saveAndSyncPrayerSettings(reloadEvening: true);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: active ? kGold.withOpacity(0.22) : Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: active ? kGold : Colors.white12, width: active ? 1.4 : 1.0),
                    ),
                    child: Text(
                      m.$2,
                      style: TextStyle(
                        color: active ? kGold : Colors.white70,
                        fontSize: 10.5,
                        fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuestRestrictionModalCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.5), width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: kGold.withOpacity(0.14),
              border: Border.all(color: kGold),
            ),
            child: const Icon(Icons.lock_person_rounded, color: kGold, size: 28),
          ),
          const SizedBox(height: 12),
          Text(
            _tr('Réservé aux membres inscrits', 'Registered Members Only'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          Text(
            _tr(
              'En mode Invité, vous avez accès librement à l’observatoire du soir, à la boussole, au calendrier et aux régions de votre pays.\n\n'
              'L’export du Bulletin Scientifique Officiel PDF certifié nécessite la création gratuite d’un compte WeerWi.',
              'In Guest Mode, you have free access to the evening observatory, compass, calendar, and regions of your country.\n\n'
              'Exporting the certified Official Scientific PDF Bulletin requires creating a free WeerWi account.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _modal = _PhoneModal.none),
                  child: Text(_tr('Plus tard', 'Later'), style: const TextStyle(color: Colors.white60)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kGold,
                    foregroundColor: kInk,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    setState(() {
                      _modal = _PhoneModal.none;
                      _isSignUp = true;
                      _stage = _AppStage.login;
                    });
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                  label: Text(_tr('Créer un compte', 'Create Account'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBulletinModalCard() {
    final d = _eveningData;
    final r = _regionsData;
    final sen = (r?['sentinel'] as Map<String, dynamic>?) ?? {};
    final url = Api.bulletinUrl(_city, _date, _regionHijriMonth, lang: _lang);

    final reportText = _isEn
        ? '''
🌙 WEERWI OFFICIAL ASTRONOMICAL BULLETIN
📍 Locality: ${_city.flag} ${_city.name} ($_countryLabel)
📅 Evening: ${d?['date_label'] ?? frDate(_date, weekday: true, lang: _lang)}
🔭 Verdict: ${d?['badge_text'] ?? '—'}

🌅 Sunset: ${d?['sunset'] ?? '—'} | 🌙 Moonset: ${d?['moonset'] ?? '—'} (Lag: ${d?['lag_minutes'] ?? '—'} min)
🧭 Sighting: Azimuth ${d?['moon_azimuth_deg'] ?? '—'}° (${d?['cardinal_direction'] ?? 'W'}) • Altitude ${d?['altitude_deg'] ?? '—'}°
🌓 Phase: ${d?['phase'] ?? '—'} (${d?['illumination'] ?? '—'}%) • Age: ${d?['age_hours'] ?? '—'} h
🌪️ Atmosphere: ${d?['turbulence_level'] ?? '—'}

🏆 Sentinel Point ($_countryLabel): ${sen['name'] ?? _city.name} (${sen['region'] ?? ''}) — Odeh V = ${sen['odeh_v'] ?? '—'}
📌 Summary: ${d?['observation_tip'] ?? ''}
🕌 Context: ${d?['ramadan_status'] ?? ''}
(Source: WeerWi • NASA JPL DE421 Ephemeris • Yallop & Odeh Criteria)'''
        : '''
🌙 BULLETIN ASTRONOMIQUE OFFICIEL WEERWI
📍 Localité : ${_city.flag} ${_city.name} ($_countryLabel)
📅 Soirée : ${d?['date_label'] ?? frDate(_date, weekday: true, lang: _lang)}
🔭 Verdict : ${d?['badge_text'] ?? '—'}

🌅 Coucher Soleil : ${d?['sunset'] ?? '—'} | 🌙 Coucher Lune : ${d?['moonset'] ?? '—'} (Lag : ${d?['lag_minutes'] ?? '—'} min)
🧭 Visée : Azimut ${d?['moon_azimuth_deg'] ?? '—'}° (${d?['cardinal_direction'] ?? 'O'}) • Hauteur ${d?['altitude_deg'] ?? '—'}°
🌓 Phase : ${d?['phase'] ?? '—'} (${d?['illumination'] ?? '—'}%) • Âge : ${d?['age_hours'] ?? '—'} h
🌪️ Atmosphère : ${d?['turbulence_level'] ?? '—'}

🏆 Point Sentinelle ($_countryLabel) : ${sen['name'] ?? _city.name} (${sen['region'] ?? ''}) — Odeh V = ${sen['odeh_v'] ?? '—'}
📌 Synthèse : ${d?['observation_tip'] ?? ''}
🕌 Contexte : ${d?['ramadan_status'] ?? ''}
(Source : WeerWi • Éphémérides NASA JPL DE421 • Critères de Yallop & Odeh)''';

    return Container(
      constraints: const BoxConstraints(maxHeight: 560),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF101432),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withOpacity(0.5), width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.picture_as_pdf_rounded, color: kGold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('Bulletin Scientifique Officiel', 'Official Scientific Bulletin'),
                  style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _modal = _PhoneModal.none),
                icon: const Icon(Icons.cancel_rounded, color: Colors.white70, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SingleChildScrollView(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: SelectableText(
                  reportText,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.45),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kCyan,
                    foregroundColor: kInk,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(_tr('Lien du Bulletin PDF copié !', 'PDF Bulletin link copied!'))),
                    );
                  },
                  icon: const Icon(Icons.link_rounded, size: 15),
                  label: Text(_tr('Lien PDF', 'PDF Link'),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kGold,
                    foregroundColor: kInk,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: reportText));
                    setState(() => _modal = _PhoneModal.none);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(_tr('📋 Bulletin copié pour WhatsApp !', '📋 Bulletin copied for WhatsApp!')),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: Text(_tr('Copier texte', 'Copy Text'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════ ÉCRAN 4 : OBSERVATOIRE DU PAYS DÉTECTÉ ═══════════════════════════
  Widget _buildAndroidStatusBar() {
    final now = TimeOfDay.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      color: Colors.black.withOpacity(0.28),
      child: Row(
        children: [
          Text('$hh:$mm', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          const Icon(Icons.nightlight_round, color: kGold, size: 12),
          const Spacer(),
          Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF05060C),
              border: Border.all(color: Colors.white24, width: 0.8),
            ),
          ),
          const Spacer(),
          const Text('5G', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(width: 5),
          const Icon(Icons.signal_cellular_4_bar_rounded, color: Colors.white, size: 13),
          const SizedBox(width: 5),
          const Icon(Icons.wifi_rounded, color: Colors.white, size: 14),
          const SizedBox(width: 5),
          const Icon(Icons.battery_full_rounded, color: kGreen, size: 15),
        ],
      ),
    );
  }

  Widget _buildAndroidBottomNav() {
    final items = [
      (0, Icons.nightlight_round, _tr('Ce soir', 'Tonight')),
      (1, Icons.calendar_month_rounded, _tr('Calendrier', 'Calendar')),
      (2, Icons.mosque_rounded, 'Ramadan'),
      (3, Icons.map_rounded, _tr('Régions', 'Regions')),
      (4, Icons.public_rounded, _tr('Globe 3D', '3D Globe')),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_modal == _PhoneModal.none) WeerWiAdBanner(lang: _lang),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0A0D22).withOpacity(0.96),
            border: Border(top: BorderSide(color: Colors.white.withOpacity(0.12))),
          ),
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Directionality(
            textDirection: isRtlLang(_lang) ? TextDirection.rtl : TextDirection.ltr,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: items.map((item) {
              final sel = _tab == item.$1;
              return Expanded(
                child: InkWell(
                  onTap: () => _switchTab(item.$1),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: sel ? kGold.withOpacity(0.22) : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(item.$2, size: 18, color: sel ? kGold : Colors.white60),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: sel ? kGold : Colors.white60,
                          fontSize: 9.5,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Container(
            width: 115,
            height: 4,
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.45), borderRadius: BorderRadius.circular(4)),
          ),
        ],
      ),
      ),
        ),
      ],
    );
  }

  Widget _buildAppScrollContent({required bool inPhone}) {
    return RefreshIndicator(
      color: kGold,
      backgroundColor: const Color(0xFF101432),
      onRefresh: () async {
        _loadAllForCurrentCity();
        await Future.delayed(const Duration(milliseconds: 600));
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _mainScrollCtrl,
        padding: EdgeInsets.fromLTRB(inPhone ? 14 : 18, 10, inPhone ? 14 : 18, inPhone ? 44 : 210),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                const SizedBox(height: 10),
                _buildHadithMarqueeBanner(),
                if (_tab != 3 && _tab != 4) ...[
                  const SizedBox(height: 12),
                  _buildLocalCountryCitiesBar(),
                ],
                if (!inPhone) ...[
                  const SizedBox(height: 16),
                  _buildNavigationTabs(),
                ],
                SizedBox(height: (_tab == 3 || _tab == 4) ? 12 : 16),
                if (_tab == 0) _buildEveningTab(),
                if (_tab == 1) _buildCalendarTab(),
                if (_tab == 2) _buildHilalTab(),
                if (_tab == 3) _buildRegionsTab(),
                if (_tab == 4)
                  WeerWiObservatory3DScreen(
                    initialCity: _city,
                    lang: _lang,
                    modalOccluded: _modal != _PhoneModal.none,
                    onApplyCityToApp: _selectCity,
                  ),
                const SizedBox(height: 24),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(colors: [Color(0xFFFFF4C2), kGoldDeep]),
            boxShadow: [BoxShadow(color: kGold.withOpacity(0.55), blurRadius: 16, spreadRadius: 1)],
          ),
          child: const Icon(Icons.nightlight_round, color: Color(0xFF14102A), size: 21),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShaderMask(
                shaderCallback: (b) => const LinearGradient(colors: [kGold, Colors.white, kCyan]).createShader(b),
                child: const Text(
                  'WeerWi',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1.8),
                ),
              ),
              Text(
                '${_city.flag} $_countryLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildLangSwitchBadge(),
            const SizedBox(width: 6),
            if (_isGuest)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _stage = _AppStage.login),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: kGold.withOpacity(0.55)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_add_alt_1_rounded, size: 13, color: kGold),
                      const SizedBox(width: 4),
                      Text(
                        _tr('Connexion', 'Sign In'),
                        style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              )
            else
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _modal = _PhoneModal.profile),
                child: Tooltip(
                  message: _tr('Mon profil', 'My Profile'),
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Stack(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF22295A), Color(0xFF121636)],
                            ),
                            border: Border.all(color: kGold.withOpacity(0.55), width: 1.4),
                            boxShadow: [BoxShadow(color: kGold.withOpacity(0.18), blurRadius: 12)],
                          ),
                          child: const Icon(Icons.person_rounded, color: kGold, size: 19),
                        ),
                        Positioned(
                          right: 1,
                          bottom: 1,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: kGreen,
                              border: Border.all(color: const Color(0xFF0A0D22), width: 2),
                              boxShadow: [BoxShadow(color: kGreen.withOpacity(0.8), blurRadius: 6)],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  String _maskedIdentity(String? raw) {
    if (raw == null || raw.isEmpty) return _tr('Session active', 'Active Session');
    if (raw == 'Compte Apple') return _tr('Identifiant Apple vérifié', 'Verified Apple ID');
    if (raw.contains('@')) {
      final parts = raw.split('@');
      final u = parts.first;
      final visible = u.length <= 2 ? u : '${u.substring(0, 2)}••••';
      return '$visible@${parts.last}';
    }
    if (raw.length > 6) {
      return '${raw.substring(0, 4)} ••• •• ${raw.substring(raw.length - 2)}';
    }
    return _tr('Compte vérifié', 'Verified Account');
  }

  Widget _buildHadithTickerUnit(String translation) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'صُومُوا لِرُؤْيَتِهِ وَأَفْطِرُوا لِرُؤْيَتِهِ',
          textDirection: TextDirection.rtl,
          style: TextStyle(
            color: kGold,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            fontFamilyFallback: ['Amiri', 'Traditional Arabic', 'Scheherazade New', 'Geeza Pro', 'serif'],
            shadows: [Shadow(color: kGold, blurRadius: 10)],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Icon(Icons.nightlight_round, size: 13, color: kCyan),
        ),
        Text(
          translation,
          style: TextStyle(
            color: Colors.white.withOpacity(0.95),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            fontStyle: FontStyle.italic,
            letterSpacing: 0.2,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Icon(Icons.nightlight_round, size: 13, color: kGold),
        ),
      ],
    );
  }

  Widget _buildHadithMarqueeBanner() {
    final translation = hadithTranslationForLang(_lang);

    final unit = _buildHadithTickerUnit(translation);

    return Container(
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1A1F46).withOpacity(0.92),
            const Color(0xFF0E122E).withOpacity(0.92),
          ],
        ),
        border: Border.all(color: kGold.withOpacity(0.55), width: 1.2),
        boxShadow: [
          BoxShadow(color: kGold.withOpacity(0.14), blurRadius: 14, spreadRadius: 0.5),
        ],
      ),
      child: Row(
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(19)),
              gradient: LinearGradient(
                colors: [
                  kGold.withOpacity(0.24),
                  kGold.withOpacity(0.08),
                ],
              ),
              border: Border(right: BorderSide(color: kGold.withOpacity(0.35), width: 1)),
            ),
            child: const Center(
              child: Icon(
                Icons.nightlight_round,
                size: 16,
                color: kGold,
                shadows: [Shadow(color: kGold, blurRadius: 8)],
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(19)),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: AnimatedBuilder(
                  animation: _marqueeCtrl,
                  builder: (context, child) {
                    double unitW = 640.0;
                    final ctx = _tickerUnitKey.currentContext;
                    if (ctx != null) {
                      final box = ctx.findRenderObject() as RenderBox?;
                      if (box != null && box.hasSize && box.size.width > 50) {
                        unitW = box.size.width;
                      }
                    }
                    return Transform.translate(
                      offset: Offset(-_marqueeCtrl.value * unitW, 0),
                      child: child,
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KeyedSubtree(key: _tickerUnitKey, child: unit),
                        unit,
                        unit,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalCountryCitiesBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          '${_tr('RÉGIONS DE VOTRE PAYS', 'REGIONS IN YOUR COUNTRY')} • ${_countryLabel.toUpperCase()} (${_city.flag} • ${_countryCities.isNotEmpty ? _countryCities.length : _regionCount})',
          icon: Icons.place_rounded,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _countryCities.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final c = _countryCities[i];
              final sel = c.name == _city.name || (c.region.isNotEmpty && c.region == _city.region);
              return InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () => _selectCity(c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: sel
                        ? const LinearGradient(colors: [kGoldDeep, kGold])
                        : LinearGradient(colors: [
                            const Color(0xFF1A1F45).withOpacity(0.75),
                            const Color(0xFF0C0F2A).withOpacity(0.6),
                          ]),
                    border: Border.all(color: sel ? kGold : Colors.white.withOpacity(0.14)),
                  ),
                  child: Text(
                    c.name,
                    style: TextStyle(
                      color: sel ? kInk : Colors.white,
                      fontWeight: sel ? FontWeight.w900 : FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNavigationTabs() {
    final items = [
      (0, Icons.nightlight_round, _tr('Ce soir • Observatoire', 'Tonight • Observatory')),
      (1, Icons.calendar_month_rounded, _tr('Calendrier Mensuel', 'Monthly Calendar')),
      (2, Icons.mosque_rounded, 'Hilal & Ramadan'),
      (3, Icons.map_rounded, _tr('Régions', 'Regions')),
      (4, Icons.public_rounded, _tr('Observatoire 3D', '3D Observatory')),
    ];
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF0E122E).withOpacity(0.85),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Row(
        children: items.map((item) {
          final sel = _tab == item.$1;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _switchTab(item.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: sel ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(item.$2, size: 17, color: sel ? kInk : Colors.white70),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        item.$3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: sel ? kInk : Colors.white,
                          fontWeight: sel ? FontWeight.w900 : FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildObservatory3DHomePromoBanner(double illum) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _switchTab(4),
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final glowAlpha = 0.22 + 0.16 * _pulse.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF152052), Color(0xFF0B1233)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kCyan.withOpacity(0.55), width: 1.2),
              boxShadow: [
                BoxShadow(color: kCyan.withOpacity(glowAlpha * 0.6), blurRadius: 16),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [kCyan.withOpacity(0.32), const Color(0xFF0A1438)],
                    ),
                    border: Border.all(color: kCyan.withOpacity(0.65)),
                  ),
                  child: const Icon(Icons.public_rounded, color: kCyan, size: 21),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('OBSERVATOIRE ASTRONOMIQUE 3D', '3D ASTRONOMICAL OBSERVATORY'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _tr(
                          'Explorez Soleil–Terre–Lune en 3D & visibilité mondiale (195 pays)',
                          'Explore Sun–Earth–Moon in 3D & global crescent visibility (195 countries)',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 10.5, height: 1.25),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [kGoldDeep, kGold]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _tr('Vue 3D', '3D View'),
                        style: const TextStyle(color: kInk, fontSize: 11, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(width: 3),
                      const Icon(Icons.arrow_forward_rounded, color: kInk, size: 14),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ═══════════════════════════ ONGLET 0 : CE SOIR ═══════════════════════════
  Widget _buildEveningTab() {
    final d = _eveningData;
    final illum = toD(d?['illumination']) ?? 50.0;
    final waxing = (d?['waxing'] as bool?) ?? true;
    final phase = (d?['phase'] as String?) ?? _tr('Scan du ciel…', 'Scanning the sky…');
    final badgeText = (d?['badge_text'] as String?) ?? _tr('ANALYSE EN COURS', 'ANALYZING');
    final badgeLevel = (d?['badge_level'] as String?) ?? 'maybe';
    final badgeCol = levelColor(badgeLevel);

    final ew = _city.lon >= 0 ? 'E' : (_isEn ? 'W' : 'O');
    final coords =
        '${_city.lat.abs().toStringAsFixed(2)}°${_city.lat >= 0 ? 'N' : 'S'} · ${_city.lon.abs().toStringAsFixed(2)}°$ew · UTC${_city.tz >= 0 ? '+${_city.tz.toInt()}' : '${_city.tz.toInt()}'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_offlineMode || (d?['offline_mode'] == true))
          WeerWiOfflineBanner(
            lang: _lang,
            onRetry: _loadAllForCurrentCity,
          ),
        _buildObservatory3DHomePromoBanner(illum),
        const SizedBox(height: 10),
        Column(
          children: [
            SizedBox(
              height: 236,
              child: AnimatedBuilder(
                animation: Listenable.merge([_float, _orbit, _pulse]),
                builder: (context, _) {
                  final dy = math.sin(_float.value * 2 * math.pi) * 6;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(size: const Size(320, 236), painter: OrbitPainter(_orbit.value)),
                      Transform.translate(
                        offset: Offset(0, dy),
                        child: CustomPaint(
                          size: const Size(176, 176),
                          painter: MoonPainter(
                            illumination: illum,
                            waxing: waxing,
                            glow: 0.65 + 0.35 * _pulse.value,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Text(
              _tx(phase),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                shadows: [Shadow(color: kGold, blurRadius: 18)],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${_city.flag}  ${_city.name}, $_countryLabel  •  ${frDate(_date, weekday: true, lang: _lang)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 3),
            Text('📡 $coords', style: TextStyle(color: kCyan.withOpacity(0.75), fontSize: 11, letterSpacing: 1.2)),
            const SizedBox(height: 12),
            if (_loadingEvening)
              LoadingBlock(_tr(
                'Calcul topocentrique au coucher du Soleil…',
                'Topocentric calculation at sunset…',
              ))
            else if (d != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(40),
                  gradient: LinearGradient(colors: [badgeCol.withOpacity(0.24), badgeCol.withOpacity(0.06)]),
                  border: Border.all(color: badgeCol.withOpacity(0.85), width: 1.4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      badgeLevel == 'good'
                          ? Icons.visibility_rounded
                          : badgeLevel == 'bad'
                              ? Icons.visibility_off_rounded
                              : Icons.travel_explore_rounded,
                      color: badgeCol,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _tx(badgeText),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: badgeCol, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 1.0),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _buildDateControlBar(),
        if (_errorEvening != null) ...[
          const SizedBox(height: 14),
          ErrorBlock(_errorEvening!, onRetry: _loadEvening),
        ],
        if (d != null && !_loadingEvening) ...[
          if (_offlineMode) ...[
            const SizedBox(height: 10),
            Center(
              child: Pill(
                _tr('Mode hors-ligne (données en cache)', 'Offline Mode (Cached Data)'),
                kOrange,
                icon: Icons.cloud_off_rounded,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildSunsetCountdownPill(d),
          if (d['country_hilal_photos'] is List && (d['country_hilal_photos'] as List).isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildCountryHilalPhotoBanner(
              ((d['country_hilal_photos'] as List).first as Map<String, dynamic>),
            ),
          ],
          if (_isHilalCameraAvailable(d)) ...[
            const SizedBox(height: 12),
            _buildHilalCameraLauncherCard(d, inRamadanTab: false),
          ],
          if (d['lunar_month_guide'] is Map<String, dynamic>) ...[
            const SizedBox(height: 12),
            _buildLunarMonthNotificationTeaserCard(d['lunar_month_guide'] as Map<String, dynamic>),
          ],
          if (d['smart_alerts'] is Map<String, dynamic>) ...[
            const SizedBox(height: 9),
            WeerWiSmartAlertChipsBar(
              smartAlerts: d['smart_alerts'] as Map<String, dynamic>,
              lang: _lang,
              onSelectAlert: _openSmartAlertWithAd,
            ),
          ],
          const SizedBox(height: 14),
          _buildSunMoonTimesBar(d),
          if (d['prayers'] != null) ...[
            const SizedBox(height: 14),
            _buildPrayerTimesAndQiblaCard(d),
          ],
          if (d['weather_current'] != null) ...[
            const SizedBox(height: 14),
            _buildLiveWeatherCard(d['weather_current'] as Map<String, dynamic>),
          ],
          const SizedBox(height: 14),
          WeerWiInlineAdCard(lang: _lang, placementTag: 'evening'),
          const SizedBox(height: 14),
          _buildHorizonSimulatorCard(d),
          const SizedBox(height: 14),
          _buildCompassAndTurbulenceCard(d),
          const SizedBox(height: 14),
          _buildAstronautReportCard(d),
          if (d['crescent'] != null) ...[
            const SizedBox(height: 14),
            _buildScientificCriteriaCard(d['crescent'] as Map<String, dynamic>),
          ],
          const SizedBox(height: 14),
          _buildLunarMonthContextCard(d),
          const SizedBox(height: 18),
          SectionTitle(
            _tr(
              'INSTRUMENTS DE BORD AU COUCHER DU SOLEIL • NASA JPL DE421',
              'INSTRUMENTS AT SUNSET • NASA JPL DE421',
            ),
            icon: Icons.speed_rounded,
          ),
          const SizedBox(height: 10),
          _buildEveningGauges(d),
        ],
      ],
    );
  }

  bool _isHilalCameraAvailable(Map<String, dynamic>? d) {
    if (_isProUnlocked) return true;
    final win = d?['hilal_camera_window'] as Map<String, dynamic>?;
    return win?['in_window'] == true;
  }

  Future<void> _openHilalPhotoViewerWithAd(Map<String, dynamic> photoRec) async {
    final city = (photoRec['city'] as String?) ?? _city.name;
    await AdMobService.showInterstitialThen(
      context,
      lang: _lang,
      nextLabel: '📸 $city',
      bypassCooldown: true,
      onContinue: () {
        if (!mounted) return;
        setState(() {
          _activeHilalPhotoRecord = photoRec;
          _modal = _PhoneModal.hilalPhotoViewer;
        });
      },
    );
  }

  Widget _buildCountryHilalPhotoBanner(Map<String, dynamic> photoRec) {
    final photoUrl = (photoRec['photo_url'] as String?) ?? '';
    final fullUrl = photoUrl.startsWith('http') ? photoUrl : Api.buildUri(photoUrl).toString();
    final city = (photoRec['city'] as String?) ?? _city.name;
    final conf = (photoRec['ai_confidence'] as num?)?.toInt() ?? 88;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openHilalPhotoViewerWithAd(photoRec),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [kGreen.withOpacity(0.18), const Color(0xFF0B1536)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kGreen.withOpacity(0.60), width: 1.2),
          boxShadow: [BoxShadow(color: kGreen.withOpacity(0.15), blurRadius: 16)],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 54,
                height: 54,
                child: Image.network(
                  fullUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: Colors.black45,
                    alignment: Alignment.center,
                    child: const Text('🌙', style: TextStyle(fontSize: 22)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _tr('📸 ALERTE PHOTO HILAL • $_countryLabel', '📸 HILAL PHOTO ALERT • $_countryLabel'),
                    style: const TextStyle(color: kGreen, fontSize: 9.8, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _tr(
                      'Croissant photographié en direct à $city (IA $conf%)',
                      'Crescent photographed live in $city (AI $conf%)',
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _tr('Touchez pour voir la photo vérifiée et le rapport →', 'Tap to view the verified photo and report →'),
                    style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHilalCameraLauncherCard(Map<String, dynamic> d, {required bool inRamadanTab}) {
    final win = (d['hilal_camera_window'] as Map<String, dynamic>?) ?? const {};
    final inWindow = win['in_window'] == true;
    final unlocked = inWindow || _isProUnlocked;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: unlocked
              ? [const Color(0xFF1A224F), const Color(0xFF0A102B)]
              : [const Color(0xFF11183A), const Color(0xFF080C22)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: unlocked ? kGold.withOpacity(0.65) : Colors.white24,
          width: 1.25,
        ),
        boxShadow: unlocked ? [BoxShadow(color: kGold.withOpacity(0.16), blurRadius: 18)] : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: unlocked ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                  color: unlocked ? null : Colors.white.withOpacity(0.08),
                  boxShadow: unlocked ? [BoxShadow(color: kGold.withOpacity(0.35), blurRadius: 12)] : null,
                ),
                child: Icon(
                  Icons.camera_enhance_rounded,
                  color: unlocked ? kInk : Colors.white60,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _tr('CAMÉRA TÉLESCOPE HILAL', 'HILAL TELESCOPE CAMERA'),
                  style: TextStyle(
                    color: unlocked ? kGold : Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: unlocked ? kGold : Colors.white12,
                    foregroundColor: unlocked ? kInk : Colors.white54,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: unlocked ? () => setState(() => _modal = _PhoneModal.hilalCamera) : null,
                  icon: const Icon(Icons.camera_alt_rounded, size: 17),
                  label: Text(
                    unlocked
                        ? _tr('Capturer la Lune', 'Capture Moon')
                        : _tr('Verrouillé', 'Locked'),
                    style: const TextStyle(fontSize: 11.8, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              if (inRamadanTab && !inWindow) ...[
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _modal = _PhoneModal.proPaywall),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                    decoration: BoxDecoration(
                      color: _isProUnlocked ? kGreen.withOpacity(0.18) : kGold.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _isProUnlocked ? kGreen : kGold.withOpacity(0.65)),
                    ),
                    child: Text(
                      _isProUnlocked ? '⭐ Pro ON' : '⭐ WeerWi Pro',
                      style: TextStyle(
                        color: _isProUnlocked ? kGreen : kGold,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLunarMonthNotificationTeaserCard(Map<String, dynamic> guide) {
    final notif = (guide['notification'] as Map<String, dynamic>?) ?? const {};
    final isSacred = guide['is_sacred'] == true;
    final title = (notif['short_title'] as String?) ??
        '🌙 ${_tr('Mois de', 'Month of')} ${guide['hijri_month_name'] ?? ''}';
    final body = (notif['short_body'] as String?) ?? '';
    final accent = isSacred ? kGold : kCyan;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openLunarMonthGuideWithAd(guide),
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withOpacity(0.16),
              const Color(0xFF0E163A).withOpacity(0.92),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withOpacity(0.55), width: 1.15),
          boxShadow: [BoxShadow(color: accent.withOpacity(0.14), blurRadius: 16)],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [accent.withOpacity(0.32), accent.withOpacity(0.10)]),
                border: Border.all(color: accent.withOpacity(0.6)),
              ),
              child: Icon(Icons.auto_awesome_rounded, color: accent, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.22),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isSacred
                              ? _tr('MOIS SACRÉ • ALERTE AUTO', 'SACRED MONTH • AUTO ALERT')
                              : _tr('MOIS LUNAIRE • RAPPEL AUTO', 'LUNAR MONTH • AUTO ALERT'),
                          style: TextStyle(color: accent, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 10.8, height: 1.28),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [kGoldDeep, kGold]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _tr('Lire →', 'Read →'),
                style: const TextStyle(color: kInk, fontSize: 10.8, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLunarMonthGuideModalCard() {
    final g = _lunarMonthGuideData ?? (_eveningData?['lunar_month_guide'] as Map<String, dynamic>?);
    if (g == null) {
      return const SizedBox.shrink();
    }
    final nextM = (g['next_month'] as Map<String, dynamic>?) ?? const {};
    final showingNext = _showNextLunarMonthInGuide && nextM.isNotEmpty;

    final monthName = ((showingNext ? nextM['hijri_month_name'] : g['hijri_month_name']) as String?) ?? '';
    final hijriYear = (showingNext ? nextM['hijri_year'] : g['hijri_year']) ?? '';
    final isSacred = (showingNext ? nextM['is_sacred'] : g['is_sacred']) == true;
    final rankBadge = ((showingNext ? nextM['rank_badge'] : g['rank_badge']) as String?) ?? '';
    final hadithText = ((showingNext ? nextM['hadith_text'] : g['hadith_text']) as String?) ?? '';
    final hadithSource = ((showingNext ? nextM['hadith_source'] : g['hadith_source']) as String?) ?? '';
    final virtuesText = ((showingNext ? nextM['virtues_text'] : g['virtues_text']) as String?) ?? '';
    final fastingGuidance = ((showingNext ? nextM['fasting_guidance'] : g['fasting_guidance']) as String?) ?? '';

    final whiteDays = ((g['white_days'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final monThuDays = ((g['monday_thursday_days'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final specialEvents = ((g['special_events'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final whiteHadith = (g['white_days_hadith'] as String?) ?? '';
    final monThuHadith = (g['monday_thursday_hadith'] as String?) ?? '';
    final daysUntilNext = (nextM['days_until'] as num?)?.toInt();
    final accent = isSacred ? kGold : kCyan;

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
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.75), blurRadius: 28)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // En-tête de la fiche spirituelle
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withOpacity(0.18),
                    border: Border.all(color: accent.withOpacity(0.6)),
                  ),
                  child: const Text('🌙', style: TextStyle(fontSize: 19)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_tr('Mois de', 'Month of')} $monthName $hijriYear ${_tr('H', 'AH')}',
                        style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        showingNext
                            ? '${_tr('Début estimé :', 'Expected start:')} ${nextM['start_label'] ?? ''}'
                            : '${g['hijri_label'] ?? ''} • ${_tr('Notification automatique', 'Automatic alert')}',
                        style: TextStyle(color: accent, fontSize: 10.8, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _tr('Partager sur WhatsApp', 'Share on WhatsApp'),
                  onPressed: () => WeerWiViralShare.shareLunarMonthGuide(g, lang: _lang),
                  icon: const Icon(Icons.share_rounded, color: kGold, size: 20),
                ),
                IconButton(
                  onPressed: () => setState(() => _modal = _PhoneModal.none),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
          ),

          // Sélecteur Mois en cours / Mois prochain
          if (nextM.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.32),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _showNextLunarMonthInGuide = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: !showingNext ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${g['hijri_month_name'] ?? ''} (${_tr('En cours', 'Current')})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: !showingNext ? kInk : Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _showNextLunarMonthInGuide = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: showingNext ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${nextM['hijri_month_name'] ?? ''}${daysUntilNext != null ? ' (J-$daysUntilNext)' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: showingNext ? kInk : Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Rang / Grade du mois en Islam
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withOpacity(0.5)),
                    ),
                    child: Row(
                      children: [
                        Icon(isSacred ? Icons.verified_rounded : Icons.stars_rounded, color: accent, size: 19),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _tr('RANG DU MOIS EN ISLAM', 'STATUS OF THIS MONTH IN ISLAM'),
                                style: TextStyle(color: accent, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                rankBadge,
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 2. Hadith authentique du Prophète ﷺ
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kGold.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: kGold.withOpacity(0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '📜 ${_tr('PAROLE DU PROPHÈTE ﷺ', 'PROPHETIC HADITH ﷺ')}',
                          style: const TextStyle(color: kGold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          hadithText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.2,
                            fontStyle: FontStyle.italic,
                            height: 1.42,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '— $hadithSource',
                          style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Mérites & Histoire religieuse du mois
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.045),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '🕌 ${_tr('MÉRITES & ENSEIGNEMENTS', 'VIRTUES & TEACHINGS')}',
                          style: const TextStyle(color: kCyan, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          virtuesText,
                          style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.42),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 4. Règle de jeûne du mois
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kGreen.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: kGreen.withOpacity(0.42)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '🌙 ${_tr('JEÛNES RECOMMANDÉS CE MOIS-CI', 'RECOMMENDED FASTS THIS MONTH')}',
                          style: const TextStyle(color: kGreen, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          fastingGuidance,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, height: 1.4),
                        ),
                      ],
                    ),
                  ),

                  if (!showingNext) ...[
                    if (specialEvents.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.045),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: kGold.withOpacity(0.32)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '✨ ${_tr('JOURS CLÉS DU MOIS', 'KEY DAYS THIS MONTH')}',
                              style: const TextStyle(color: kGold, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 6),
                            for (final ev in specialEvents)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Text(
                                  '• ${ev['title']} — ${ev['date_label']}',
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],

                    // 5. Les 3 Jours Blancs avec dates grégoriennes exactes
                    if (whiteDays.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.045),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '🌕 ${_tr('LES 3 JOURS BLANCS (AYYAM AL-BID)', 'THE 3 WHITE DAYS (AYYAM AL-BID)')}',
                              style: const TextStyle(color: kGold, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: whiteDays.map((w) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: kGold.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: kGold.withOpacity(0.45)),
                                  ),
                                  child: Text(
                                    '${w['hijri_day']}e j • ${w['label']}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10.8, fontWeight: FontWeight.w800),
                                  ),
                                );
                              }).toList(),
                            ),
                            if (whiteHadith.isNotEmpty) ...[
                              const SizedBox(height: 7),
                              Text(
                                whiteHadith,
                                style: const TextStyle(color: Colors.white60, fontSize: 10.6, fontStyle: FontStyle.italic, height: 1.35),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    // 6. Prochains Lundis & Jeudis
                    if (monThuDays.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.045),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '📅 ${_tr('SUNNA DES LUNDIS & JEUDIS À VENIR', 'UPCOMING MONDAYS & THURSDAYS')}',
                              style: const TextStyle(color: kCyan, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: monThuDays.map((mt) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: kCyan.withOpacity(0.13),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: kCyan.withOpacity(0.42)),
                                  ),
                                  child: Text(
                                    '${mt['label']}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10.8, fontWeight: FontWeight.w700),
                                  ),
                                );
                              }).toList(),
                            ),
                            if (monThuHadith.isNotEmpty) ...[
                              const SizedBox(height: 7),
                              Text(
                                monThuHadith,
                                style: const TextStyle(color: Colors.white60, fontSize: 10.6, fontStyle: FontStyle.italic, height: 1.35),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],

                  const SizedBox(height: 10),
                  WeerWiInlineAdCard(lang: _lang, placementTag: 'lunar_month_guide'),
                  const SizedBox(height: 8),
                  Text(
                    _tr(
                      '🔔 Rappels automatiques actifs : début du prochain mois lunaire, 3 Jours Blancs et lundis/jeudis.',
                      '🔔 Automatic reminders active: next lunar month start, 3 White Days, and Mondays/Thursdays.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white54, fontSize: 10.2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSunsetCountdownPill(Map<String, dynamic> d) {
    final sUtc = (d['sunset_utc'] as String?) ?? '';
    final parsed = DateTime.tryParse('${sUtc}Z');
    if (parsed == null) return const SizedBox.shrink();
    final diff = parsed.difference(_nowUtc);
    String label;
    Color col;
    if (diff.isNegative) {
      final passedMin = diff.inMinutes.abs();
      final lag = (d['lag_minutes'] as num?)?.toInt() ?? 0;
      if (lag > 0 && passedMin <= lag) {
        final left = lag - passedMin;
        label = _tr(
          '🔭 Fenêtre d’observation OUVERTE (${left}m avant le coucher de la Lune)',
          '🔭 Sighting Window OPEN (${left}m before Moonset)',
        );
        col = kGreen;
      } else {
        label = _tr(
          '🌅 Maghrib / Coucher du Soleil passé (${d['sunset'] ?? '—'})',
          '🌅 Sunset / Maghrib passed (${d['sunset'] ?? '—'})',
        );
        col = kCyan;
      }
    } else {
      final hrs = diff.inHours;
      final mins = diff.inMinutes % 60;
      final secs = diff.inSeconds % 60;
      final hh = hrs.toString().padLeft(2, '0');
      final mm = mins.toString().padLeft(2, '0');
      final ss = secs.toString().padLeft(2, '0');
      label = _tr(
        '⏳ Coucher du Soleil / Maghrib dans $hh h $mm m $ss s',
        '⏳ Sunset / Maghrib in ${hh}h ${mm}m ${ss}s',
      );
      col = kGold;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: col.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: col.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadPrayersPdf() async {
    if (_downloadingPrayerPdf) return;
    setState(() => _downloadingPrayerPdf = true);
    try {
      final safeCity = _city.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final filename = 'WeerWi_Prieres_${safeCity}_${_date.year}-${_date.month.toString().padLeft(2, '0')}.pdf';
      final url = Api.prayersPdfUrl(_city, _date, lang: _lang, prayerMethod: _prayerMethod);
      final ok = await WeerWiPdfExporter.downloadOrSharePdf(
        url: url,
        filename: filename,
        shareSubject: _tr('WeerWi — Horaires de Prière (${_city.name})', 'WeerWi — Prayer Times (${_city.name})'),
      );
      if (!ok) {
        throw Exception('PDF export failed');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF0E5A3B),
            content: Text(
              _tr(
                '📄 PDF coloré des horaires de prière téléchargé (${_city.name}) !',
                '📄 Colorful Prayer Times PDF downloaded (${_city.name})!',
              ),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      AdMobService.maybeShowInterstitial();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: kRed,
            content: Text(_tr('Impossible de télécharger le PDF.', 'Unable to download PDF.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingPrayerPdf = false);
    }
  }

  Widget _buildPrayerTimesAndQiblaCard(Map<String, dynamic> d) {
    final p = (d['prayers'] as Map<String, dynamic>?) ?? {};
    final q = (d['qibla'] as Map<String, dynamic>?) ?? {};
    final qDeg = toD(q['bearing_deg']);

    final slots = [
      ('Fajr', (p['fajr'] as String?) ?? '—'),
      (_tr('Lever', 'Sunrise'), (p['sunrise'] as String?) ?? '—'),
      ('Dhuhr', (p['dhuhr'] as String?) ?? '—'),
      ('Asr', (p['asr'] as String?) ?? '—'),
      ('Maghrib', (p['maghrib'] as String?) ?? '—'),
      ('Isha', (p['isha'] as String?) ?? '—'),
    ];

    return Glass(
      accent: kGreen,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('HORAIRES DE PRIÈRE & QIBLA', 'SCIENTIFIC PRAYER TIMES & QIBLA'),
            icon: Icons.mosque_rounded,
            color: kGreen,
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 2.05,
            children: slots.map((s) {
              final isMaghrib = s.$1 == 'Maghrib';
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: isMaghrib ? kGold.withOpacity(0.16) : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: isMaghrib ? kGold.withOpacity(0.65) : Colors.white12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      s.$1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isMaghrib ? kGold : Colors.white60,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.$2,
                      style: TextStyle(
                        color: isMaghrib ? kGold : Colors.white,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Builder(builder: (_) {
            Widget goldPill({
              required String tooltip,
              required VoidCallback? onTap,
              required Widget leading,
              required String label,
            }) {
              return Tooltip(
                message: tooltip,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: onTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [kGoldDeep, kGold]),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: kGold.withOpacity(0.32), blurRadius: 10)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        leading,
                        const SizedBox(width: 4),
                        Text(
                          label,
                          style: const TextStyle(color: kInk, fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Gauche : Téléchargement du PDF coloré des horaires de prière
                goldPill(
                  tooltip: _tr('Télécharger le PDF des horaires de prière', 'Download Prayer Times PDF'),
                  onTap: _downloadingPrayerPdf ? null : _downloadPrayersPdf,
                  leading: _downloadingPrayerPdf
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 1.8, color: kInk),
                        )
                      : const Icon(Icons.download_rounded, size: 15, color: kInk),
                  label: _tr('Téléchargement', 'Download'),
                ),
                // Milieu : Méthode (rappels & méthode de calcul)
                goldPill(
                  tooltip: _tr('Rappels Prières & Méthode', 'Prayer Alarms & Method'),
                  onTap: () => setState(() => _modal = _PhoneModal.prayerSettings),
                  leading: const Icon(Icons.notifications_active_rounded, size: 15, color: kInk),
                  label: _tr('Méthode', 'Method'),
                ),
                // Droite : Qibla
                if (qDeg != null)
                  goldPill(
                    tooltip: 'Qibla',
                    onTap: () {
                      if (kIsWeb) {
                        QiblaWebSensor.start(_onCompassHeading);
                      }
                      setState(() => _modal = _PhoneModal.qiblaFinder);
                    },
                    leading: const Text('🕋', style: TextStyle(fontSize: 13)),
                    label: 'Qibla',
                  )
                else
                  const SizedBox(width: 1),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildHorizonSimulatorCard(Map<String, dynamic> d) {
    final moonAz = toD(d['moon_azimuth_deg']) ?? 270.0;
    final sunAz = toD(d['sun_azimuth_deg']) ?? 270.0;
    final moonAlt = toD(d['altitude_deg']) ?? 0.0;
    final illum = toD(d['illumination']) ?? 1.0;
    final waxing = (d['waxing'] as bool?) ?? true;
    final signedDaz = ((moonAz - sunAz + 540) % 360) - 180;
    final hands = (moonAlt / 10.0).clamp(0.0, 4.0);

    String guideText;
    if (moonAlt <= 0) {
      guideText = _tr(
        'La Lune est sous l’horizon au coucher du Soleil : aucun repère visuel dans le ciel crépusculaire.',
        'The Moon is below the horizon at sunset: no crescent visible in the twilight sky.',
      );
    } else {
      final sideFr = signedDaz.abs() < 2 ? 'juste au-dessus du' : (signedDaz < 0 ? 'légèrement à gauche du' : 'légèrement à droite du');
      final sideEn = signedDaz.abs() < 2 ? 'directly above' : (signedDaz < 0 ? 'slightly left of' : 'slightly right of');
      guideText = _tr(
        'Repère visuel : regardez $sideFr coucher du Soleil, à ~${hands.toStringAsFixed(1)} largeur(s) de poing (${moonAlt.toStringAsFixed(1)}°) au-dessus de l’horizon.',
        'Sighting cue: look $sideEn sunset, ~${hands.toStringAsFixed(1)} fist-width(s) (${moonAlt.toStringAsFixed(1)}°) above the horizon.',
      );
    }

    return Glass(
      accent: kOrange,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('VUE DE L’HORIZON OUEST (OÙ REGARDER CE SOIR)', 'WESTERN HORIZON SKY VIEW (WHERE TO LOOK)'),
            icon: Icons.landscape_rounded,
            color: kOrange,
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 142,
              width: double.infinity,
              child: CustomPaint(
                painter: HorizonSkyPainter(
                  moonAz: moonAz,
                  sunAz: sunAz,
                  moonAlt: moonAlt,
                  illumination: illum,
                  waxing: waxing,
                  westLabel: const ['fr', 'es', 'pt', 'it'].contains(_lang) ? 'O' : 'W',
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(guideText, style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.4)),
        ],
      ),
    );
  }

  Widget _buildLiveWeatherCard(Map<String, dynamic> wx) {
    final temp = wx['temp'] as num?;
    final tMin = wx['temp_min'] as num?;
    final tMax = wx['temp_max'] as num?;
    final wind = wx['wind_speed'] as num?;
    final hum = wx['humidity'] as num?;
    final rain = wx['precip_prob'] as num?;
    final uv = wx['uv_max'] as num?;
    final icon = (wx['icon'] as String?) ?? '🌤️';
    final cond = (wx['condition'] as String?) ?? '';

    return Glass(
      accent: kCyan,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            '${_tr('MÉTÉO LOCALE EN DIRECT', 'LIVE LOCAL WEATHER')} • ${_city.name.toUpperCase()}',
            icon: Icons.wb_cloudy_rounded,
            color: kCyan,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${temp != null ? '${temp.toStringAsFixed(0)}°C' : '—'}  •  $cond',
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${tMin != null && tMax != null ? '${tMin.toStringAsFixed(0)}° / ${tMax.toStringAsFixed(0)}°C  •  ' : ''}'
                      '${_tr('Pluie', 'Rain')}: ${rain != null ? '${rain.toStringAsFixed(0)}%' : '—'}',
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Pill('${_tr('Vent', 'Wind')}: ${wind != null ? '${wind.toStringAsFixed(0)} km/h' : '—'}', kCyan, icon: Icons.air_rounded),
              Pill('${_tr('Humidité', 'Humidity')}: ${hum != null ? '${hum.toStringAsFixed(0)}%' : '—'}', kViolet, icon: Icons.water_drop_rounded),
              if (uv != null) Pill('UV ${uv.toStringAsFixed(1)}', uv >= 8 ? kOrange : kGold, icon: Icons.wb_sunny_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompassAndTurbulenceCard(Map<String, dynamic> d) {
    final moonAz = toD(d['moon_azimuth_deg']) ?? 270.0;
    final sunAz = toD(d['sun_azimuth_deg']) ?? 270.0;
    final moonAlt = toD(d['altitude_deg']) ?? 0.0;
    final daz = toD(d['daz_deg']) ?? 0.0;
    final cardinal = (d['cardinal_direction'] as String?) ?? (_isEn ? 'W' : 'O');
    final turbLevel = (d['turbulence_level'] as String?) ?? 'Stable';
    final turbNote = (d['turbulence_note'] as String?) ?? '';
    final airmass = d['airmass'];

    return Glass(
      accent: kGold,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SectionTitle(
                  _tr(
                    'BOUSSOLE DE VISÉE & TURBULENCE ATMOSPHÉRIQUE',
                    'SIGHTING COMPASS & ATMOSPHERIC TURBULENCE',
                  ),
                  icon: Icons.explore_rounded,
                  color: kGold,
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _nightVisionMode = !_nightVisionMode),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _nightVisionMode ? kRed.withOpacity(0.24) : Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _nightVisionMode ? kRed : Colors.white24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.remove_red_eye_rounded, size: 12, color: _nightVisionMode ? kRed : Colors.white70),
                      const SizedBox(width: 4),
                      Text(
                        _tr('Nuit', 'Night'),
                        style: TextStyle(
                          color: _nightVisionMode ? kRed : Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              CustomPaint(
                size: const Size(110, 110),
                painter: CompassPainter(
                  moonAz: moonAz,
                  sunAz: sunAz,
                  moonAlt: moonAlt,
                  westLabel: const ['fr', 'es', 'pt', 'it'].contains(_lang) ? 'O' : 'W',
                  deviceHeadingDeg: _compassHeading,
                  qiblaDeg: toD((d['qibla'] as Map<String, dynamic>?)?['bearing_deg']),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_tr('Direction Lune', 'Moon Direction')} : ${moonAz.toStringAsFixed(1)}° ($cardinal)',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_tr('Hauteur sur l’horizon', 'Altitude above horizon')} : ${moonAlt.toStringAsFixed(1)}°',
                      style: TextStyle(
                        color: moonAlt > 0 ? kGreen : kRed,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_tr('Soleil', 'Sun')} : ${sunAz.toStringAsFixed(1)}°  •  ${_tr('Écart DAZ', 'DAZ Offset')} : ${daz.toStringAsFixed(1)}°',
                      style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                    ),
                    const SizedBox(height: 8),
                    Pill(
                      '$turbLevel${airmass != null ? ' ($airmass×)' : ''}',
                      moonAlt < 6 ? kOrange : kCyan,
                      icon: Icons.air_rounded,
                    ),
                    if (_compassHeading != null) ...[
                      const SizedBox(height: 6),
                      Pill(
                        '${_tr('Boussole directe', 'Live Magnetic Compass')}: ${_compassHeading!.toStringAsFixed(0)}°',
                        kGreen,
                        icon: Icons.explore_rounded,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (turbNote.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(turbNote, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4)),
          ],
        ],
      ),
    );
  }

  Widget _buildDateControlBar() {
    return Glass(
      accent: kGold,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
            onPressed: () {
              setState(() => _date = _date.subtract(const Duration(days: 1)));
              _loadEvening();
            },
            icon: const Icon(Icons.chevron_left_rounded, color: kGold),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickEveningDate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.white.withOpacity(0.05),
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.event_rounded, color: kGold, size: 15),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        frDate(_date, lang: _lang),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
            onPressed: () {
              setState(() => _date = _date.add(const Duration(days: 1)));
              _loadEvening();
            },
            icon: const Icon(Icons.chevron_right_rounded, color: kGold),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              setState(() => _date = DateTime.now());
              _loadEvening();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: kCyan.withOpacity(0.14),
                border: Border.all(color: kCyan.withOpacity(0.45)),
              ),
              child: Text(
                _tr("Aujourd'hui", 'Today'),
                style: const TextStyle(color: kCyan, fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Grille 2×2 parfaitement symétrique pour les 4 éphémérides du soir
  Widget _buildSunMoonTimesBar(Map<String, dynamic> d) {
    final sunset = (d['sunset'] as String?) ?? '—';
    final moonset = (d['moonset'] as String?) ?? '—';
    final moonriseTonight = d['moonrise_tonight'] as String?;
    final lag = d['lag_minutes'] as num?;
    final presence = (d['moon_presence'] as String?) ?? '';
    final presentTonight = (d['present_tonight'] as bool?) ?? false;

    String thirdLabel;
    String thirdValue;
    Color thirdColor;
    IconData thirdIcon;
    if (lag != null && lag > 0) {
      thirdLabel = _tr('Décalage (Lag)', 'Sunset-Moonset Lag');
      thirdValue = '+$lag min';
      thirdColor = kGreen;
      thirdIcon = Icons.timelapse_rounded;
    } else if (moonriseTonight != null) {
      thirdLabel = _tr('Lever Lune (Nuit)', 'Moonrise (Night)');
      thirdValue = moonriseTonight;
      thirdColor = kGold;
      thirdIcon = Icons.light_mode_rounded;
    } else {
      thirdLabel = _tr('Au coucher Soleil', 'At Sunset');
      thirdValue = _tr('Sous l’horizon', 'Below horizon');
      thirdColor = kOrange;
      thirdIcon = Icons.timelapse_rounded;
    }

    return Glass(
      accent: kCyan,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('ÉPHÉMÉRIDES DU CRÉPUSCULE & DE LA NUIT', 'TWILIGHT & NIGHT EPHEMERIS'),
            icon: Icons.schedule_rounded,
            color: kCyan,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _timeStat(Icons.wb_twilight_rounded, _tr('Coucher Soleil', 'Sunset'), sunset, kGold)),
              const SizedBox(width: 10),
              Expanded(child: _timeStat(Icons.nights_stay_rounded, _tr('Coucher Lune', 'Moonset'), moonset, kCyan)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _timeStat(thirdIcon, thirdLabel, thirdValue, thirdColor)),
              const SizedBox(width: 10),
              Expanded(
                child: _timeStat(
                  presentTonight ? Icons.check_circle_outline_rounded : Icons.highlight_off_rounded,
                  _tr('Présence Nuit', 'Night Presence'),
                  presentTonight ? _tr('Présente', 'Present') : _tr('Absente', 'Absent'),
                  presentTonight ? kGreen : kRed,
                ),
              ),
            ],
          ),
          if (presence.isNotEmpty) ...[
            const Divider(height: 18, color: Colors.white12),
            Text(presence, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }

  Widget _timeStat(IconData icon, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAstronautReportCard(Map<String, dynamic> d) {
    final tip = (d['observation_tip'] as String?) ?? '';
    final weatherNote = (d['weather_note'] as String?) ?? '';
    final col = levelColor(d['badge_level'] as String?);

    return Glass(
      accent: col,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('DIAGNOSTIC SCIENTIFIQUE DE L’OBSERVATOIRE', 'OBSERVATORY SCIENTIFIC DIAGNOSTIC'),
            icon: Icons.auto_awesome_rounded,
            color: col,
          ),
          const SizedBox(height: 8),
          Text(tip, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.45)),
          if (weatherNote.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.cloud_queue_rounded, color: Color(0xFF8EC5FF), size: 17),
                  const SizedBox(width: 8),
                  Expanded(child: Text(weatherNote, style: const TextStyle(color: Colors.white70, fontSize: 12))),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _gpsLoading ? null : _authorizeAndDetectGps,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: kCyan.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kCyan.withOpacity(0.45)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_gpsLoading)
                          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: kCyan))
                        else
                          const Icon(Icons.my_location_rounded, size: 13, color: kCyan),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'GPS : ${_city.name}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: kCyan, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _modal = _isGuest ? _PhoneModal.guestRestriction : _PhoneModal.bulletin),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: kGold.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kGold.withOpacity(0.45)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_isGuest ? Icons.lock_outline_rounded : Icons.picture_as_pdf_rounded, size: 13, color: kGold),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _tr('Bulletin PDF', 'PDF Bulletin'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: kGold, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _modal = _PhoneModal.shareCard),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: kViolet.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kViolet.withOpacity(0.5)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.share_rounded, size: 14, color: kViolet),
                    const SizedBox(width: 6),
                    Text(
                      _tr('Partager la carte visuelle', 'Share Visual Card'),
                      style: const TextStyle(color: kViolet, fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScientificCriteriaCard(Map<String, dynamic> c) {
    final possible = (c['possible'] as bool?) ?? false;
    final yallop = c['yallop'] as Map<String, dynamic>?;
    final odeh = c['odeh'] as Map<String, dynamic>?;
    final bestTime = (c['best_time'] as String?) ?? '—';

    return Glass(
      accent: kGold,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('CRITÈRES SCIENTIFIQUES (YALLOP 1997 & ODEH 2004)', 'SCIENTIFIC CRITERIA (YALLOP 1997 & ODEH 2004)'),
            icon: Icons.science_rounded,
            color: kGold,
          ),
          const SizedBox(height: 10),
          if (!possible)
            Text(
              (c['verdict_text'] as String?) ??
                  _tr(
                    'Croissant géométriquement impossible ce soir.',
                    'Crescent geometrically impossible tonight.',
                  ),
              style: const TextStyle(color: kRed, fontWeight: FontWeight.bold, fontSize: 13.5),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Pill('${_tr('Meilleur moment', 'Best time')}: $bestTime', kCyan, icon: Icons.access_time_filled_rounded),
                Pill('ARCV : ${c['arcv']}°', kGold),
                Pill('ARCL : ${c['arcl']}°', kGold),
                Pill("${_tr('Largeur', 'Width')}: ${c['width_arcmin']}'", kViolet),
              ],
            ),
            const SizedBox(height: 12),
            if (odeh != null)
              _criterionRow(
                _tr('Critère d’Odeh (2004)', 'Odeh Criterion (2004)'),
                'Zone ${odeh['code']} (V=${odeh['v']})',
                (odeh['text'] as String?) ?? '',
                verdictColor(c['verdict_code'] as String?),
              ),
            const SizedBox(height: 8),
            if (yallop != null)
              _criterionRow(
                _tr('Critère de Yallop (1997)', 'Yallop Criterion (1997)'),
                'Zone ${yallop['code']} (q=${yallop['q']})',
                (yallop['text'] as String?) ?? '',
                verdictColor(c['verdict_code'] as String?),
              ),
          ],
        ],
      ),
    );
  }

  Widget _criterionRow(String title, String code, String desc, Color col) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: col.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: col.withOpacity(0.18),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: col),
            ),
            child: Text(code, style: TextStyle(color: col, fontWeight: FontWeight.w900, fontSize: 11)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5)),
                Text(desc, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLunarMonthContextCard(Map<String, dynamic> d) {
    final ramadan = (d['ramadan_status'] as String?) ?? '';
    final sep = _isEn ? ' at ' : ' à ';
    final lastNm = (d['last_new_moon'] as String?)?.replaceAll('T', sep) ?? '—';
    final nextNm = (d['next_new_moon'] as String?)?.replaceAll('T', sep) ?? '—';

    return Glass(
      accent: kViolet,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('CONJONCTIONS & CONTEXTE DU MOIS LUNAIRE', 'CONJUNCTIONS & LUNAR MONTH CONTEXT'),
            icon: Icons.mosque_rounded,
            color: kViolet,
          ),
          const SizedBox(height: 8),
          Text(ramadan,
              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.4)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Pill('${_tr('Dernière conjonction', 'Last conjunction')}: $lastNm', kCyan),
              Pill('${_tr('Prochaine conjonction', 'Next conjunction')}: $nextNm', kGold),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEveningGauges(Map<String, dynamic> d) {
    final illum = toD(d['illumination']) ?? 0;
    final elong = toD(d['elongation_deg']) ?? 0;
    final alt = toD(d['altitude_deg']) ?? 0;
    final age = toD(d['age_days']) ?? 0;
    final cloud = toD(d['cloud_cover']);

    // Si la hauteur est négative (sous l'horizon), jauge orange/rouge avec faible arc
    final altFraction = alt > 0 ? (alt / 90.0).clamp(0.05, 1.0) : 0.06;
    final altColor = alt > 0 ? kGreen : kOrange;
    final altUnit = alt > 0 ? _tr('degrés', 'degrees') : _tr('sous horizon', 'below horizon');

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Gauge('ILLUMINATION', illum.toStringAsFixed(1), '%', illum / 100, kGold, Icons.light_mode_rounded),
        Gauge(_tr('ÉLONGATION', 'ELONGATION'), elong.toStringAsFixed(1), _tr('degrés', 'degrees'), elong / 180, kCyan,
            Icons.architecture_rounded),
        Gauge(_tr('HAUTEUR', 'ALTITUDE'), '${alt.toStringAsFixed(1)}°', altUnit, altFraction, altColor, Icons.height_rounded),
        Gauge(_tr('ÂGE EXACT', 'EXACT AGE'), age.toStringAsFixed(1), _tr('jours', 'days'), age / 29.53, kViolet,
            Icons.hourglass_bottom_rounded),
        Gauge(_tr('NUAGES', 'CLOUDS'), cloud == null ? '—' : cloud.toStringAsFixed(0), '%', (cloud ?? 0) / 100,
            const Color(0xFF8EC5FF), Icons.cloud_rounded),
      ],
    );
  }

  Future<void> _pickEveningDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2038),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: kGold,
            onPrimary: kInk,
            surface: Color(0xFF12153A),
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _date = picked);
      _loadEvening();
    }
  }

  // ═══════════════════════════ ONGLET 1 : CALENDRIER MENSUEL ═══════════════════════════
  Widget _buildCalendarTab() {
    final m = _monthData;
    final events = ((m?['events'] as List?) ?? []).cast<Map<String, dynamic>>();
    final days = ((m?['days'] as List?) ?? []).cast<Map<String, dynamic>>();
    final fallbackMonth = (_isEn ? kMonthsEn : kMonthsFr)[_calMonth - 1].toUpperCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Glass(
          accent: kGold,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  setState(() {
                    if (_calMonth == 1) {
                      _calMonth = 12;
                      _calYear--;
                    } else {
                      _calMonth--;
                    }
                  });
                  _loadMonth();
                },
                icon: const Icon(Icons.chevron_left_rounded, color: kGold),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      (m?['month_label'] as String?) ?? '$fallbackMonth $_calYear',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      '${_city.flag} ${_city.name} ($_countryLabel) • ${_tr('Présence nocturne & phases', 'Night presence & phases')}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() {
                    if (_calMonth == 12) {
                      _calMonth = 1;
                      _calYear++;
                    } else {
                      _calMonth++;
                    }
                  });
                  _loadMonth();
                },
                icon: const Icon(Icons.chevron_right_rounded, color: kGold),
              ),
            ],
          ),
        ),
        if (_errorMonth != null) ...[
          const SizedBox(height: 14),
          ErrorBlock(_errorMonth!, onRetry: _loadMonth),
        ],
        if (_loadingMonth)
          LoadingBlock(_tr('Calcul des éphémérides quotidiennes du mois…', 'Calculating daily monthly ephemeris…'))
        else if (m != null) ...[
          const SizedBox(height: 14),
          if (events.isNotEmpty)
            Glass(
              accent: kCyan,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(
                    _tr('INSTANTS EXACTS DES PHASES CE MOIS-CI', 'EXACT LUNAR PHASE TIMES THIS MONTH'),
                    icon: Icons.auto_awesome_rounded,
                    color: kCyan,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: events.map((e) {
                      final isNew = e['type'] == 0;
                      return Pill(
                        '${e['name']} : ${e['label']}',
                        isNew ? kGold : kCyan,
                        icon: isNew ? Icons.brightness_3_rounded : Icons.circle_outlined,
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              Pill(_tr('Point vert : Lune présente la nuit', 'Green dot: Moon present at night'), kGreen,
                  icon: Icons.circle),
              Pill(_tr('Contour doré : Soirée Hilal', 'Gold border: Hilal evening'), kGold,
                  icon: Icons.brightness_2_rounded),
            ],
          ),
          const SizedBox(height: 12),
          _buildMonthGrid(days),
          const SizedBox(height: 12),
          WeerWiInlineAdCard(lang: _lang, placementTag: 'calendar'),
          if (_selectedDayData != null) ...[
            const SizedBox(height: 14),
            _buildSelectedDayDetail(_selectedDayData!),
          ],
        ],
      ],
    );
  }

  Widget _buildMonthGrid(List<Map<String, dynamic>> days) {
    if (days.isEmpty) return const SizedBox.shrink();
    final firstWeekday = (days.first['weekday'] as int?) ?? 0;
    final headers = calHeadersForLang(_lang);

    final cells = <Widget>[];
    for (int i = 0; i < firstWeekday; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (final d in days) {
      final isSelected = _selectedDayData?['date'] == d['date'];
      final illum = toD(d['illumination']) ?? 0;
      final waxing = (d['waxing'] as bool?) ?? true;
      final present = (d['present_tonight'] as bool?) ?? false;
      final hasHilal = d['crescent'] != null;

      cells.add(
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _selectedDayData = d),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: isSelected ? kGold.withOpacity(0.22) : const Color(0xFF121636).withOpacity(0.75),
              border: Border.all(
                color: isSelected
                    ? kGold
                    : hasHilal
                        ? kGold.withOpacity(0.6)
                        : Colors.white.withOpacity(0.1),
                width: (isSelected || hasHilal) ? 1.5 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${d['day']}',
                      style: TextStyle(
                        color: isSelected ? kGold : Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: present ? kGreen : Colors.white24),
                    ),
                  ],
                ),
                CustomPaint(
                  size: const Size(22, 22),
                  painter: MoonPainter(illumination: illum, waxing: waxing, mini: true),
                ),
                Text('${illum.toStringAsFixed(0)}%', style: const TextStyle(color: Colors.white60, fontSize: 9.5)),
              ],
            ),
          ),
        ),
      );
    }

    return Glass(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Row(
            children: headers
                .map((h) => Expanded(
                      child: Center(
                        child: Text(h,
                            style: const TextStyle(color: kGold, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 0.72,
            children: cells,
          ),
        ],
      ),
    );
  }

  /// Carte de détail du jour sélectionné (sans aucun débordement horizontal)
  Widget _buildSelectedDayDetail(Map<String, dynamic> d) {
    final dateIso = (d['date'] as String?) ?? '';
    final dtParsed = DateTime.tryParse(dateIso);
    final present = (d['present_tonight'] as bool?) ?? false;
    final crescent = d['crescent'] as Map<String, dynamic>?;

    return Glass(
      accent: kGold,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size(42, 42),
                painter: MoonPainter(
                  illumination: toD(d['illumination']) ?? 0,
                  waxing: (d['waxing'] as bool?) ?? true,
                  mini: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dtParsed != null ? frDate(dtParsed, weekday: true, lang: _lang) : dateIso,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${d['phase']} (${d['illumination']}%) • ${d['hijri_estimate']}',
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Pill(present ? _tr('Présente cette nuit', 'Present tonight') : _tr('Absente cette nuit', 'Absent tonight'),
                  present ? kGreen : kRed),
              Pill('${_tr('Coucher Soleil', 'Sunset')}: ${d['sunset'] ?? '—'}', kGold),
              Pill('${_tr('Lever Lune', 'Moonrise')}: ${d['moonrise'] ?? '—'}', kCyan),
              Pill('${_tr('Coucher Lune', 'Moonset')}: ${d['moonset'] ?? '—'}', kCyan),
              Pill('${_tr('Hauteur', 'Altitude')}: ${d['moon_alt_at_sunset']}°', kViolet),
              if (crescent != null)
                Pill('Hilal : ${crescent['verdict_text']}', verdictColor(crescent['verdict_code'] as String?)),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 38,
            child: ElevatedButton.icon(
              onPressed: dtParsed == null
                  ? null
                  : () {
                      setState(() => _date = dtParsed);
                      _switchTab(0);
                      _loadEvening();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: kInk,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.visibility_rounded, size: 16),
              label: Text(
                _tr('Observer cette soirée dans l’Observatoire', 'Inspect this evening in Observatory'),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────── Grille 2×2 symétrique pour le choix du mois sacré ───────────────────────────
  Widget _buildSacredMonthGrid({required int selectedMonth, required ValueChanged<int> onSelect}) {
    final items = [
      (9, Icons.mosque_rounded, 'Ramadan'),
      (10, Icons.nightlight_round, _tr('Chawwal (Korité)', 'Shawwal (Eid al-Fitr)')),
      (12, Icons.star_rounded, _tr('Dhou al-Hijja (Tabaski)', 'Dhu al-Hijjah (Eid al-Adha)')),
      (0, Icons.travel_explore_rounded, _tr('Prochain Hilal', 'Next Hilal')),
    ];
    Widget pill((int, IconData, String) s) {
      final sel = selectedMonth == s.$1;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onSelect(s.$1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: sel ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
              color: sel ? null : const Color(0xFF14183A).withOpacity(0.85),
              border: Border.all(color: sel ? kGold : Colors.white24),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(s.$2, size: 14, color: sel ? kInk : kGold),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    s.$3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: sel ? kInk : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(children: [pill(items[0]), const SizedBox(width: 8), pill(items[1])]),
        const SizedBox(height: 8),
        Row(children: [pill(items[2]), const SizedBox(width: 8), pill(items[3])]),
      ],
    );
  }

  // ═══════════════════════════ ONGLET 2 : HILAL & RAMADAN ═══════════════════════════
  Widget _buildHilalTab() {
    final h = _hilalData;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHilalCameraLauncherCard(_eveningData ?? const {}, inRamadanTab: true),
        const SizedBox(height: 14),
        _buildSacredMonthGrid(
          selectedMonth: _targetHijriMonth,
          onSelect: (m) {
            setState(() => _targetHijriMonth = m);
            _loadHilal();
            _loadWorldTop5();
          },
        ),
        if (_errorHilal != null) ...[
          const SizedBox(height: 14),
          ErrorBlock(_errorHilal!, onRetry: _loadHilal),
        ],
        if (_loadingHilal)
          LoadingBlock(_tr(
            'Simulation astronomique pour $_countryLabel…',
            'Astronomical simulation for $_countryLabel…',
          ))
        else if (h != null) ...[
          const SizedBox(height: 16),
          _buildConjunctionBanner(h),
          const SizedBox(height: 16),
          _buildWorldTop5Card(),
          const SizedBox(height: 14),
          WeerWiInlineAdCard(lang: _lang, placementTag: 'ramadan'),
          const SizedBox(height: 16),
          _buildCityEveningsDetail(h),
          const SizedBox(height: 16),
          _buildCommunitySightingsCard(),
          const SizedBox(height: 16),
          _buildNationalCitiesComparisonTable(h),
        ],
      ],
    );
  }

  Widget _buildCommunitySightingsCard() {
    final verified = _sightings.where((s) => s['scientifically_plausible'] == true).length;
    return Glass(
      accent: kGreen,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr('SIGNALEMENTS COMMUNAUTAIRES (VÉRIFIÉS NASA DE421)', 'VERIFIED COMMUNITY SIGHTINGS (NASA DE421)'),
            icon: Icons.verified_user_rounded,
            color: kGreen,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  _tr(
                    '${_city.flag} $_countryLabel : $verified observation(s) scientifiquement cohérente(s)',
                    '${_city.flag} $_countryLabel: $verified scientifically plausible sighting(s)',
                  ),
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() {
                  _lastSightingResult = null;
                  _modal = _PhoneModal.reportSighting;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: kGold.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kGold.withOpacity(0.6)),
                  ),
                  child: Text(
                    _tr('+ Signaler', '+ Report'),
                    style: const TextStyle(color: kGold, fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
          if (_sightings.isNotEmpty) ...[
            const SizedBox(height: 10),
            ..._sightings.take(3).map((s) {
              final ok = s['scientifically_plausible'] == true;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: (ok ? kGreen : kRed).withOpacity(0.4)),
                ),
                child: Row(
                  children: [
                    Icon(ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                        color: ok ? kGreen : kRed, size: 15),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${s['city']} • ${s['reporter']} (${s['date_iso']}) — ${s['astro_verdict']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildWorldTop5Card() {
    final w = _worldTop5Data;
    final col = levelColor(w?['global_rule_level'] as String?);
    final top5 = ((w?['top5'] as List?) ?? []).cast<Map<String, dynamic>>();
    final mapPoints = ((w?['map_points'] as List?) ?? []).cast<Map<String, dynamic>>();
    final continents = ((w?['continents'] as List?) ?? []).cast<Map<String, dynamic>>();
    final evenings = ((w?['evenings'] as List?) ?? []).cast<Map<String, dynamic>>();

    return Glass(
      accent: col,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr(
              'TOP 5 PAYS LES PLUS FAVORABLES AU MONDE • 5 CONTINENTS',
              'TOP 5 MOST FAVORABLE COUNTRIES WORLDWIDE • 5 CONTINENTS',
            ),
            icon: Icons.public_rounded,
            color: kGold,
          ),
          const SizedBox(height: 10),
          if (evenings.isNotEmpty) ...[
            Row(
              children: List.generate(evenings.length, (i) {
                final ev = evenings[i];
                final idx = (ev['index'] as int?) ?? i;
                final sel = _worldDayOffset == idx;
                final dateShort = ((ev['date'] as String?) ?? '').length >= 10
                    ? (ev['date'] as String).substring(5)
                    : (ev['date'] as String? ?? '');
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        setState(() => _worldDayOffset = idx);
                        _loadWorldTop5();
                      },
                      child: Container(
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: sel ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                          color: sel ? null : Colors.white.withOpacity(0.05),
                          border: Border.all(color: sel ? kGold : Colors.white24),
                        ),
                        child: Text(
                          '${_tr('Soir', 'Night')} ${idx + 1} ($dateShort)',
                          style: TextStyle(
                            color: sel ? kInk : Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 10),
          ],
          if (_loadingWorldTop5)
            LoadingBlock(_tr(
              'Scan mondial des 195 pays (Afrique, Europe, Asie, Amériques, Océanie)…',
              'Global scan of 195 countries (Africa, Europe, Asia, Americas, Oceania)…',
            ))
          else if (w != null) ...[
            if (mapPoints.isNotEmpty) ...[
              Text(
                _tr('CARTE MONDIALE DE VISIBILITÉ (COURBES D’ODEH)', 'WORLD CRESCENT VISIBILITY MAP (ODEH CURVES)'),
                style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.6),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 158,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: WorldVisibilityMapPainter(
                      mapPoints: mapPoints,
                      top5: top5,
                      userLat: _city.lat,
                      userLon: _city.lon,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Pill(_tr('Œil nu', 'Naked eye'), kGreen, icon: Icons.circle),
                  Pill(_tr('Jumelles', 'Binoculars'), kGold, icon: Icons.circle),
                  Pill(_tr('Votre pays', 'Your Country'), kCyan, icon: Icons.my_location_rounded),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: col.withOpacity(0.11),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: col.withOpacity(0.55)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (w['global_rule_title'] as String?) ?? '',
                    style: TextStyle(color: col, fontWeight: FontWeight.w900, fontSize: 13),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    (w['global_rule_text'] as String?) ?? '',
                    style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ...top5.map((c) {
              final cCol = verdictColor(c['verdict_code'] as String?);
              final rank = c['rank'] ?? 1;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: rank == 1 ? kGold.withOpacity(0.65) : cCol.withOpacity(0.4)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: rank == 1 ? kGold : Colors.white.withOpacity(0.10),
                      ),
                      child: Text(
                        '#$rank',
                        style: TextStyle(
                          color: rank == 1 ? kInk : Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${c['flag']} ${c['country_name']} (${c['city']})',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                              ),
                              Pill((c['verdict_text'] as String?) ?? '', cCol),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${c['continent_icon']} ${c['continent_name']}  •  🌅 ${c['sunset']}  •  🌙 ${c['moonset']} '
                            '(Lag ${c['lag_minutes']}m)  •  Odeh V=${c['odeh_v'] ?? '—'}  •  Yallop=${c['yallop_code']}',
                            style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (continents.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _tr('BILAN PAR CONTINENT (195 PAYS ANALYSÉS) :', 'CONTINENT SUMMARY (195 COUNTRIES SCANNED):'),
                style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: continents.map((ct) {
                  final best = ct['best_country'] as Map<String, dynamic>?;
                  final bCol = best != null ? verdictColor(best['verdict_code'] as String?) : Colors.white54;
                  final bestLabel = best != null ? '${best['flag']} ${best['country_name']}' : '—';
                  return Pill('${ct['icon']} ${ct['name']} (${ct['country_count']}): $bestLabel', bCol);
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildConjunctionBanner(Map<String, dynamic> h) {
    final loc = (h['location'] as Map<String, dynamic>?) ?? {};
    final hMonth = h['hijri_month'] ?? '';
    final hYear = h['hijri_year'] ?? '';
    final era = _isEn ? 'AH' : 'H';

    return Glass(
      accent: kGold,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            '${_tr('DÉBUT DE', 'START OF')} ${hMonth.toString().toUpperCase()} $hYear $era • ${_city.name.toUpperCase()} (${_countryLabel.toUpperCase()})',
            icon: Icons.mosque_rounded,
            color: kGold,
          ),
          const SizedBox(height: 10),
          Text(
            '${_tr('Conjonction exacte (Nouvelle Lune)', 'Exact Conjunction (New Moon)')} : ${h['conjunction_label']}',
            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          Builder(builder: (_) {
            final cUtc = (h['conjunction_utc'] as String?) ?? '';
            final dtC = DateTime.tryParse('${cUtc}Z');
            if (dtC == null) return const SizedBox.shrink();
            final diff = dtC.difference(_nowUtc);
            if (diff.isNegative) return const SizedBox.shrink();
            final days = diff.inDays;
            final hrs = diff.inHours % 24;
            final mins = diff.inMinutes % 60;
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Pill(
                _tr('Dans $days j • $hrs h $mins min', 'In ${days}d • ${hrs}h ${mins}m'),
                kGold,
                icon: Icons.hourglass_bottom_rounded,
              ),
            );
          }),
          const SizedBox(height: 12),
          _startCard(
            _tr('1er $hMonth (Visibilité à l’œil nu)', '1st $hMonth (Naked-Eye Visibility)'),
            (loc['start_naked_eye_label'] as String?) ?? '—',
            _tr('Critère scientifique à l’œil nu (Odeh Zone A)', 'Scientific naked-eye criterion (Odeh Zone A)'),
            kGreen,
            Icons.visibility_rounded,
          ),
          const SizedBox(height: 10),
          _startCard(
            _tr('1er $hMonth (Avec instruments optiques)', '1st $hMonth (With Optical Instruments)'),
            (loc['start_with_instruments_label'] as String?) ?? '—',
            _tr('Si l’observation aux jumelles / télescope est retenue', 'If binoculars / telescope sighting is adopted'),
            kCyan,
            Icons.biotech_rounded,
          ),
        ],
      ),
    );
  }

  Widget _startCard(String title, String dateLabel, String subtitle, Color col, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: col.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: col.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, color: col, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(dateLabel,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 10.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityEveningsDetail(Map<String, dynamic> h) {
    final loc = (h['location'] as Map<String, dynamic>?) ?? {};
    final evenings = ((loc['evenings'] as List?) ?? []).cast<Map<String, dynamic>>();

    return Glass(
      accent: kCyan,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _tr(
              'LES 3 SOIRÉES D’OBSERVATION À ${_city.name.toUpperCase()}',
              'THE 3 SIGHTING EVENINGS IN ${_city.name.toUpperCase()}',
            ),
            icon: Icons.insights_rounded,
            color: kCyan,
          ),
          const SizedBox(height: 10),
          ...evenings.map((e) {
            final col = verdictColor(e['verdict_code'] as String?);
            final possible = (e['possible'] as bool?) ?? false;
            final odeh = e['odeh'] as Map<String, dynamic>?;
            final yallop = e['yallop'] as Map<String, dynamic>?;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: col.withOpacity(0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        '${_tr('Soir du', 'Evening of')} ${e['date_label']}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                      Pill((e['verdict_text'] as String?) ?? '', col),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 5,
                    children: [
                      Text('🌅 ${_tr('Soleil', 'Sun')} : ${e['sunset'] ?? '—'}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      Text('🌙 ${_tr('Lune', 'Moon')} : ${e['moonset'] ?? '—'}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      Text('⏱️ Lag : ${e['lag_minutes'] ?? '—'} min',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      Text('🕰️ ${_tr('Âge', 'Age')} : ${e['age_hours']} h',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      if (possible && odeh != null)
                        Text('📐 Odeh : ${odeh['code']} (V=${odeh['v']})',
                            style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.bold)),
                      if (possible && yallop != null)
                        Text('📏 Yallop : ${yallop['code']} (q=${yallop['q']})',
                            style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildNationalCitiesComparisonTable(Map<String, dynamic> h) {
    final cities = ((h['cities'] as List?) ?? []).cast<Map<String, dynamic>>();
    final evHeaders = ((h['evenings'] as List?) ?? []).cast<Map<String, dynamic>>();

    return Glass(
      accent: kViolet,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            '${_tr('SYNTHÈSE NATIONALE • VILLES DE', 'NATIONAL SUMMARY • CITIES OF')} ${_countryLabel.toUpperCase()} (${_city.flag})',
            icon: Icons.location_city_rounded,
            color: kViolet,
          ),
          const SizedBox(height: 10),
          ...cities.map((c) {
            final evs = ((c['evenings'] as List?) ?? []).cast<Map<String, dynamic>>();
            final regLabel = (c['region'] as String?)?.isNotEmpty == true ? ' (${c['region']})' : '';
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.03),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        '${c['flag']}  ${c['name']}$regLabel',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      Pill('${_tr('1er jour', '1st day')} : ${c['start_naked_eye_label']}', kGreen),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(evs.length, (i) {
                      final e = evs[i];
                      final col = verdictColor(e['verdict_code'] as String?);
                      final label = i < evHeaders.length ? evHeaders[i]['date'] : e['date'];
                      return Pill('$label : ${e['verdict_text']}', col);
                    }),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ═══════════════════════════ ONGLET 3 : RÉGIONS DU PAYS DE L'UTILISATEUR UNIQUEMENT ═══════════════════════════
  Widget _buildRegionsTab() {
    final r = _regionsData;
    final eveningsList = ((r?['evenings'] as List?) ?? []).cast<Map<String, dynamic>>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barre de recherche remontée tout en haut de l'onglet Régions (remplace la bande des régions)
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openLocalitySearch,
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF161D45).withOpacity(0.92),
                  const Color(0xFF0E1330).withOpacity(0.92),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kCyan.withOpacity(0.6), width: 1.3),
              boxShadow: [
                BoxShadow(color: kCyan.withOpacity(0.14), blurRadius: 14, spreadRadius: 0.5),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kCyan.withOpacity(0.16),
                  ),
                  child: const Icon(Icons.search_rounded, color: kCyan, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _tr(
                      'Rechercher un village, quartier, commune…',
                      'Search any village, district, commune…',
                    ),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: kGold.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kGold.withOpacity(0.55)),
                  ),
                  child: Text(
                    _tr('Villages', 'Villages'),
                    style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        WeerWiInlineAdCard(lang: _lang, placementTag: 'regions'),
        const SizedBox(height: 12),
        Glass(
          accent: kCyan,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle(
                '${_tr('OBSERVATOIRE DES RÉGIONS', 'REGIONAL OBSERVATORY')} • ${_countryLabel.toUpperCase()} (${_city.flag})',
                icon: Icons.map_rounded,
                color: kCyan,
              ),
              const SizedBox(height: 10),
              _buildSacredMonthGrid(
                selectedMonth: _regionHijriMonth,
                onSelect: (m) {
                  setState(() => _regionHijriMonth = m);
                  _loadRegions();
                },
              ),
              if (eveningsList.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  _tr('Soirée après la conjonction :', 'Evening after conjunction:'),
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Row(
                  children: List.generate(eveningsList.length, (i) {
                    final ev = eveningsList[i];
                    final idx = (ev['index'] as int?) ?? i;
                    final sel = _regionDayOffset == idx;
                    final dateShort = ((ev['date'] as String?) ?? '').length >= 10
                        ? (ev['date'] as String).substring(5)
                        : (ev['date'] as String? ?? '');
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() => _regionDayOffset = idx);
                            _loadRegions();
                          },
                          child: Container(
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              gradient: sel ? const LinearGradient(colors: [kGoldDeep, kGold]) : null,
                              color: sel ? null : Colors.white.withOpacity(0.05),
                              border: Border.all(color: sel ? kGold : Colors.white24),
                            ),
                            child: Text(
                              '${_tr('Soir', 'Night')} ${idx + 1} ($dateShort)',
                              style: TextStyle(
                                color: sel ? kInk : Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ],
          ),
        ),

        if (_errorRegions != null) ...[
          const SizedBox(height: 14),
          ErrorBlock(_errorRegions!, onRetry: _loadRegions),
        ],

        if (_loadingRegions)
          LoadingBlock(_tr(
            'Scan astronomique des régions de $_countryLabel…',
            'Astronomical scan of $_countryLabel regions…',
          ))
        else if (r != null) ...[
          const SizedBox(height: 16),
          _buildSentinelRuleCard(r),
          const SizedBox(height: 16),
          _buildRegionsBreakdown(r),
        ],
      ],
    );
  }

  Widget _buildSentinelRuleCard(Map<String, dynamic> r) {
    final sen = (r['sentinel'] as Map<String, dynamic>?) ?? {};
    final counts = (r['counts'] as Map<String, dynamic>?) ?? {};
    final col = levelColor(r['rule_level'] as String?);

    return Glass(
      accent: col,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            '${_tr('RÈGLE D’OR ASTRONOMIQUE & POINT SENTINELLE', 'ASTRONOMICAL GOLDEN RULE & SENTINEL POINT')} (${_countryLabel.toUpperCase()})',
            icon: Icons.emoji_events_rounded,
            color: col,
          ),
          const SizedBox(height: 8),
          Text(
            (r['rule_title'] as String?) ?? '',
            style: TextStyle(color: col, fontSize: 15, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            '${_tr('Mois visé', 'Target month')} : ${r['hijri_target']}  •  ${_tr('Conjonction', 'Conjunction')} : ${r['conjunction_label']}',
            style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kGold.withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: kGold, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isEn
                            ? 'Sentinel Point #1 (Most Favorable Location): ${sen['name']} — ${sen['region']} Region'
                            : 'Point Sentinelle #1 (Lieu le plus favorable) : ${sen['name']} — Région de ${sen['region']}',
                        style: const TextStyle(color: kGold, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '🌅 ${_tr('Soleil', 'Sun')} : ${sen['sunset']}  •  🌙 ${_tr('Lune', 'Moon')} : ${sen['moonset']} (Lag : ${sen['lag_minutes']} min)  •  '
                  'Odeh V = ${sen['odeh_v'] ?? '—'} (Zone ${sen['odeh_code']})  •  Yallop = ${sen['yallop_code']}',
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            (r['rule_text'] as String?) ?? '',
            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Pill('${_tr('Œil nu', 'Naked eye')} : ${counts['naked_eye']}/${counts['total']}', kGreen,
                  icon: Icons.visibility_rounded),
              Pill('${_tr('Jumelles / Œil nu possible', 'Binoculars / Naked eye possible')} : ${counts['naked_eye_possible']}',
                  kGold),
              Pill('${_tr('Instruments seuls', 'Instruments only')} : ${counts['optical_only']}', kOrange),
              Pill('Impossible : ${counts['not_visible']}', kRed, icon: Icons.visibility_off_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRegionsBreakdown(Map<String, dynamic> r) {
    final regs = ((r['regions'] as List?) ?? []).cast<Map<String, dynamic>>();
    final flag = (r['flag'] as String?) ?? _city.flag;
    final cname = _countryLabel;
    final counts = (r['counts'] as Map<String, dynamic>?) ?? {};
    final totalLocs = counts['total'] ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          '${_tr('RÉGIONS, DÉPARTEMENTS & VILLAGES', 'REGIONS, DEPARTMENTS & VILLAGES')} ($flag $cname • $totalLocs)',
          icon: Icons.location_city_rounded,
          color: kGold,
        ),
        const SizedBox(height: 10),
        ...regs.map((reg) {
          final col = verdictColor(reg['verdict_code'] as String?);
          final depts = ((reg['departments'] as List?) ?? []).cast<Map<String, dynamic>>();
          final locCount = (reg['locality_count'] as int?) ?? ((reg['localities'] as List?)?.length ?? 0);
          final deptCount = (reg['department_count'] as int?) ?? depts.length;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            child: Glass(
              accent: col,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isEn ? '$flag  ${reg['region']} Region' : '$flag  Région de ${reg['region']}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isEn
                                  ? '$deptCount dept(s) • $locCount districts, communes & villages'
                                  : '$deptCount dép. • $locCount quartiers, communes & villages',
                              style: const TextStyle(color: Colors.white60, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Pill((reg['verdict_text'] as String?) ?? '', col),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Départements cliquables (sans polluer avec les centaines de villages directement)
                  if (depts.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: depts.map((d) {
                        final dCol = verdictColor(d['verdict_code'] as String?);
                        final dName = (d['department'] as String?) ?? '';
                        final dCnt = d['locality_count'] ?? 0;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _openRegionExplorer(reg, deptFilter: dName),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: dCol.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: dCol.withOpacity(0.45)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.place_rounded, size: 12, color: dCol),
                                const SizedBox(width: 4),
                                Text(
                                  '$dName ($dCnt)',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '⭐ ${_tr('Point optimal', 'Best point')} : ${reg['best_locality']}'
                          '${reg['odeh_v'] != null ? ' (V=${reg['odeh_v']})' : ''}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openRegionExplorer(reg),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: kGold.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: kGold.withOpacity(0.55)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.explore_rounded, size: 13, color: kGold),
                              const SizedBox(width: 5),
                              Text(
                                _tr('Villages & quartiers', 'Villages & districts'),
                                style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildFooter() {
    return Column(
      children: [
        Text('✦  ✦  ✦', style: TextStyle(color: kGold.withOpacity(0.6), letterSpacing: 6)),
        const SizedBox(height: 6),
        Text(
          'WeerWi • ${_tr('Observatoire astronomique national', 'National Astronomical Observatory')} ($_countryLabel)',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 3),
        Text(
          _tr(
            'Éphémérides NASA JPL DE421 · Critères de Yallop (1997) & Odeh (2004) · Météo Open-Meteo',
            'NASA JPL DE421 Ephemeris · Yallop (1997) & Odeh (2004) Criteria · Open-Meteo Weather',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white38, fontSize: 10),
        ),
      ],
    );
  }
}
