import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';

/// Configuration centralisée des IDs AdMob
///
/// ✅ IDs de PRODUCTION pour Mind Bloom
/// Les IDs Android sont configurés pour la production.
/// Les IDs iOS utilisent des IDs de test (à remplacer lors de la configuration iOS).
class AdMobConfig {
  // Bidding: laisser false tant que les unités bidding ne sont pas
  // visibles/actives dans la console AdMob (sinon fill rate ↓).
  // Priorité AdMob console: ajouter la médiation sur interstitial + rewarded.
  static const bool useBiddingAdsByDefault = false;

  // IDs d'application AdMob (Production IDs)
  static String get appId {
    if (kIsWeb) return 'ca-app-pub-3940256099942544~1458002511'; // Web test ID
    return Platform.isAndroid
        ? 'ca-app-pub-7487587531173203~1678854300' // Production ID Android (Email AdMob)
        : 'ca-app-pub-3940256099942544~1458002511'; // Test ID iOS (à remplacer)
  }

  // IDs des bannières publicitaires (Production IDs - CORRIGÉS ✅)
  static String get bannerAdUnitId =>
      getBannerAdUnitId(useBidding: useBiddingAdsByDefault);

  static String getBannerAdUnitId({bool useBidding = false}) {
    if (kIsWeb) return 'ca-app-pub-3940256099942544/2934735716'; // Web test ID
    if (!Platform.isAndroid) {
      return 'ca-app-pub-3940256099942544/2934735716'; // Test ID iOS (à remplacer)
    }
    if (useBidding) {
      return _androidBannerBiddingAdUnitId;
    }
    return 'ca-app-pub-7487587531173203/4186803428'; // ✅ CORRECT: Bannière Mind Bloom
  }

  // IDs des publicités interstitielles (Production IDs - CORRIGÉS ✅)
  static String get interstitialAdUnitId =>
      getInterstitialAdUnitId(useBidding: useBiddingAdsByDefault);

  static String getInterstitialAdUnitId({bool useBidding = false}) {
    if (kIsWeb) return 'ca-app-pub-3940256099942544/4411468910'; // Web test ID
    if (!Platform.isAndroid) {
      return 'ca-app-pub-3940256099942544/4411468910'; // Test ID iOS (à remplacer)
    }
    if (useBidding) {
      return _androidInterstitialBiddingAdUnitId;
    }
    return 'ca-app-pub-7487587531173203/5723693480'; // ✅ CORRECT: Interstitiel Mind Bloom
  }

  // IDs des publicités récompensées (Production IDs - CORRIGÉS ✅)
  static String get rewardedAdUnitId =>
      getRewardedAdUnitId(useBidding: useBiddingAdsByDefault);

  static String getRewardedAdUnitId({bool useBidding = false}) {
    if (kIsWeb) return 'ca-app-pub-3940256099942544/1712485313'; // Web test ID
    if (!Platform.isAndroid) {
      return 'ca-app-pub-3940256099942544/1712485313'; // Test ID iOS (à remplacer)
    }
    if (useBidding) {
      return _androidRewardedBiddingAdUnitId;
    }
    return 'ca-app-pub-7487587531173203/3097530149'; // ✅ CORRECT: rewared_mind bloom
  }

  // Configuration des publicités
  static const bool isTestMode = false; // Production mode activé

  // 🔧 Fréquence : tous les 4 niveaux (équilibre UX / revenu)
  static const int interstitialFrequency = 4;

  // 🔧 OPTIMISÉ: Délai augmenté pour laisser le joueur savourer sa victoire
  static const int interstitialDelay =
      3; // 3 secondes - Assez court pour ne pas perdre l'utilisateur

  // Configuration des bannières
  static const bool showBanners = true;
  static const bool showInterstitials = true;
  static const bool showRewardedAds = true;

  // IDs spécifiques pour les blocs d'enchères (bidding) - Android
  static const String _androidBannerBiddingAdUnitId =
      'ca-app-pub-7487587531173203/2853987568';
  static const String _androidInterstitialBiddingAdUnitId =
      'ca-app-pub-7487587531173203/5002137161';
  static const String _androidRewardedBiddingAdUnitId =
      'ca-app-pub-7487587531173203/2480641958';
}
