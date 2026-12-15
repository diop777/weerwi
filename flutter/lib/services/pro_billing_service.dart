import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service d'abonnement WeerWi Pro prêt pour Google Play Billing & Apple StoreKit.
///
/// Avantages débloqués dès que `isPro == true` :
///  1. Suppression totale des bannières & interstitiels AdMob
///  2. Accès illimité toute l'année à la Caméra Télescope Hilal (Zoom 30×)
///  3. Cache hors-ligne 30 jours & exports PDF illimités
class WeerWiProBillingService {
  static const String skuMonthly = 'weerwi_pro_monthly';
  static const String skuYearly = 'weerwi_pro_yearly';
  static const _kProActiveKey = 'weerwi_pro_active_v1';
  static const _kProPlanKey = 'weerwi_pro_plan_v1';

  static final ValueNotifier<bool> proNotifier = ValueNotifier<bool>(false);
  static String _activePlan = '';

  static bool get isPro => proNotifier.value;
  static String get activePlan => _activePlan;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final active = prefs.getBool(_kProActiveKey) ?? false;
      _activePlan = prefs.getString(_kProPlanKey) ?? '';
      proNotifier.value = active;
    } catch (_) {}
  }

  static Future<void> activatePlan(String planSku) async {
    _activePlan = planSku;
    proNotifier.value = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kProActiveKey, true);
      await prefs.setString(_kProPlanKey, planSku);
    } catch (_) {}
  }

  static Future<bool> restorePurchases() async {
    await init();
    return isPro;
  }

  static Future<void> deactivate() async {
    _activePlan = '';
    proNotifier.value = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kProActiveKey, false);
      await prefs.remove(_kProPlanKey);
    } catch (_) {}
  }
}
