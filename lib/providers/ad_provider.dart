import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/admob_config.dart';
import '../services/ecpm_manager.dart';

class AdProvider extends ChangeNotifier {
  // IDs des publicités (utilise la configuration centralisée)
  String get _bannerAdUnitId =>
      AdMobConfig.getBannerAdUnitId(useBidding: _useBiddingAds);
  String get _interstitialAdUnitId =>
      AdMobConfig.getInterstitialAdUnitId(useBidding: _useBiddingAds);
  String get _rewardedAdUnitId =>
      AdMobConfig.getRewardedAdUnitId(useBidding: _useBiddingAds);

  // Variables d'état
  bool _isInitialized = false;
  bool _adsEnabled = true;
  int _adFreePurchased = 0; // 0 = pas acheté, 1 = acheté
  int _interstitialCounter = 0;
  int _lastAdShownLevel = 0;
  int _rewardedAdsWatched = 0;
  int _totalAdsWatched = 0;
  int _consecutiveRewardedAds = 0;
  DateTime? _lastRewardedAdTime;
  bool _useBiddingAds = AdMobConfig.useBiddingAdsByDefault;

  // 🔧 OPTIMISÉ: Suivi des défaites consécutives pour éviter les pubs intrusives
  int _consecutiveLosses = 0;

  // 🔧 OPTIMISÉ: Cooldown après une session intensive
  DateTime? _lastInterstitialTime;
  static const Duration _minTimeBetweenInterstitials = Duration(minutes: 2);

  // Cache pubs plein écran (évite load-au-show → meilleur show rate)
  InterstitialAd? _cachedInterstitialAd;
  RewardedAd? _cachedRewardedAd;
  bool _isLoadingInterstitial = false;
  bool _isLoadingRewarded = false;
  bool _isShowingInterstitial = false;
  bool _isShowingRewarded = false;

  // Constructeur avec initialisation automatique
  AdProvider() {
    initialize();
  }

  // Getters
  bool get isInitialized => _isInitialized;
  bool get adsEnabled => _adsEnabled; // ✅ Réactiver les publicités
  int get interstitialCounter => _interstitialCounter;
  int get lastAdShownLevel => _lastAdShownLevel;
  int get rewardedAdsWatched => _rewardedAdsWatched;
  int get totalAdsWatched => _totalAdsWatched;
  int get consecutiveRewardedAds => _consecutiveRewardedAds;
  bool get useBiddingAds => _useBiddingAds;
  bool get isInterstitialReady => _cachedInterstitialAd != null;
  bool get isRewardedReady => _cachedRewardedAd != null;

  // Initialisation
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // ✅ Désactiver AdMob sur le web pour éviter les erreurs Platform
      if (kIsWeb) {
        _adsEnabled = false;
        _isInitialized = true;
        if (kDebugMode) {
          // debugPrint('🚀 AdProvider initialized successfully (ads disabled on web)');
        }
        return;
      }

      // ✅ Réactiver AdMob avec la configuration correcte pour mobile
      _adsEnabled = true;
      await _loadUserPreferences();

      // Attendre le SDK AdMob avant preload (évite race avec main.dart)
      try {
        await MobileAds.instance.initialize();
      } catch (_) {
        // Déjà initialisé ou échec — on tente le preload quand même
      }

      _isInitialized = true;

      // Précharger pour afficher sans délai (show rate ↑)
      if (_adsEnabled) {
        preloadFullScreenAds();
      }

      if (kDebugMode) {
        debugPrint('🚀 AdProvider initialized (ads enabled)');
        debugPrint('🎯 Banner: $_bannerAdUnitId');
        debugPrint('🎯 Interstitial: $_interstitialAdUnitId');
        debugPrint('🎯 Rewarded: $_rewardedAdUnitId');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error initializing AdProvider: $e');
      }
    }
  }

  /// Précharge interstitiel + rewarded (à appeler au démarrage et après dismiss).
  void preloadFullScreenAds() {
    if (!adsEnabled) return;
    preloadInterstitialAd();
    preloadRewardedAd();
  }

  // Charger les préférences utilisateur
  Future<void> _loadUserPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _adsEnabled = prefs.getBool('ads_enabled') ?? true;
    _adFreePurchased = prefs.getInt('ad_free_purchased') ?? 0;
    // Sans pub acheté → désactiver les pubs même si ads_enabled était true
    if (_adFreePurchased == 1) {
      _adsEnabled = false;
    }
    _interstitialCounter = prefs.getInt('interstitial_counter') ?? 0;
    _lastAdShownLevel = prefs.getInt('last_ad_shown_level') ?? 0;
    _rewardedAdsWatched = prefs.getInt('rewarded_ads_watched') ?? 0;
    _totalAdsWatched = prefs.getInt('total_ads_watched') ?? 0;
    _consecutiveRewardedAds = prefs.getInt('consecutive_rewarded_ads') ?? 0;
    _useBiddingAds =
        prefs.getBool('use_bidding_ads') ?? AdMobConfig.useBiddingAdsByDefault;

    final lastRewardedAdTimeString = prefs.getString('last_rewarded_ad_time');
    if (lastRewardedAdTimeString != null) {
      _lastRewardedAdTime = DateTime.parse(lastRewardedAdTimeString);
    }

    final lastInterstitialTimeString =
        prefs.getString('last_interstitial_time');
    if (lastInterstitialTimeString != null) {
      _lastInterstitialTime = DateTime.tryParse(lastInterstitialTimeString);
    }
  }

  // Sauvegarder les préférences utilisateur
  Future<void> _saveUserPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ads_enabled', _adsEnabled);
    await prefs.setInt('ad_free_purchased', _adFreePurchased);
    await prefs.setInt('interstitial_counter', _interstitialCounter);
    await prefs.setInt('last_ad_shown_level', _lastAdShownLevel);
    await prefs.setInt('rewarded_ads_watched', _rewardedAdsWatched);
    await prefs.setInt('total_ads_watched', _totalAdsWatched);
    await prefs.setInt('consecutive_rewarded_ads', _consecutiveRewardedAds);
    await prefs.setBool('use_bidding_ads', _useBiddingAds);

    if (_lastRewardedAdTime != null) {
      await prefs.setString(
          'last_rewarded_ad_time', _lastRewardedAdTime!.toIso8601String());
    }
    if (_lastInterstitialTime != null) {
      await prefs.setString(
          'last_interstitial_time', _lastInterstitialTime!.toIso8601String());
    }
  }

  // Créer une bannière (une seule instance à charger + afficher)
  BannerAd createBannerAd({
    VoidCallback? onLoaded,
    void Function(LoadAdError error)? onFailed,
    AdSize size = AdSize.banner,
  }) {
    return BannerAd(
      adUnitId: _bannerAdUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          onLoaded?.call();
          if (kDebugMode) {
            debugPrint('✅ Banner loaded - $_bannerAdUnitId');
          }
        },
        onAdFailedToLoad: (ad, error) {
          if (kDebugMode) {
            debugPrint('❌ Banner failed - $_bannerAdUnitId: ${error.message}');
          }
          ad.dispose();
          onFailed?.call(error);
        },
        onAdImpression: (ad) {
          EcpmManager.recordImpression(AdType.banner);
        },
        onPaidEvent: (ad, valueMicros, precision, currencyCode) {
          final revenue = valueMicros / 1000000.0;
          EcpmManager.recordRevenue(AdType.banner, revenue);
          if (kDebugMode) {
            debugPrint('💰 Banner revenue: \$${revenue.toStringAsFixed(4)}');
          }
        },
      ),
    );
  }

  /// Précharge une interstitielle (sans l’afficher).
  Future<void> preloadInterstitialAd() async {
    if (!adsEnabled || _isLoadingInterstitial || _cachedInterstitialAd != null) {
      return;
    }

    _isLoadingInterstitial = true;
    try {
      await InterstitialAd.load(
        adUnitId: _interstitialAdUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _cachedInterstitialAd = ad;
            _isLoadingInterstitial = false;
            ad.onPaidEvent = (adEvent, valueMicros, precision, currencyCode) {
              final revenue = valueMicros / 1000000.0;
              EcpmManager.recordRevenue(AdType.interstitial, revenue);
              if (kDebugMode) {
                debugPrint(
                    '💰 Interstitial revenue: \$${revenue.toStringAsFixed(4)}');
              }
            };
            if (kDebugMode) {
              debugPrint('✅ Interstitial preloaded - $_interstitialAdUnitId');
            }
          },
          onAdFailedToLoad: (error) {
            _cachedInterstitialAd = null;
            _isLoadingInterstitial = false;
            if (kDebugMode) {
              debugPrint(
                  '❌ Interstitial preload failed - $_interstitialAdUnitId: ${error.message}');
            }
          },
        ),
      );
    } catch (e) {
      _isLoadingInterstitial = false;
      if (kDebugMode) {
        debugPrint('Error preloading interstitial: $e');
      }
    }
  }

  /// @deprecated Préférer [preloadInterstitialAd] + [showInterstitialAd]
  Future<InterstitialAd?> loadInterstitialAd() async {
    if (_cachedInterstitialAd != null) return _cachedInterstitialAd;
    await preloadInterstitialAd();
    // Attendre brièvement le callback de load
    for (var i = 0; i < 20 && _isLoadingInterstitial; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    return _cachedInterstitialAd;
  }

  // Afficher une publicité interstitielle (depuis le cache si possible)
  Future<bool> showInterstitialAd({int? levelForFrequency}) async {
    if (!adsEnabled || _isShowingInterstitial) return false;

    // Si pas encore prête, tenter un load (max ~2s) puis abandonner
    if (_cachedInterstitialAd == null) {
      await preloadInterstitialAd();
      for (var i = 0; i < 20 && _isLoadingInterstitial; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }

    final ad = _cachedInterstitialAd;
    if (ad == null) {
      if (kDebugMode) {
        debugPrint('⏭️ Interstitial not ready — skip (évite match sans show)');
      }
      // Recharger pour la prochaine fois
      preloadInterstitialAd();
      return false;
    }

    _cachedInterstitialAd = null;
    _isShowingInterstitial = true;

    final shownCompleter = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {
        EcpmManager.recordImpression(AdType.interstitial);
        if (levelForFrequency != null) {
          _lastAdShownLevel = levelForFrequency;
          _lastInterstitialTime = DateTime.now();
          _saveUserPreferences();
        }
        if (!shownCompleter.isCompleted) shownCompleter.complete(true);
        if (kDebugMode) {
          debugPrint('📺 Interstitial shown');
        }
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isShowingInterstitial = false;
        _interstitialCounter = 0;
        _saveUserPreferences();
        preloadInterstitialAd();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isShowingInterstitial = false;
        if (!shownCompleter.isCompleted) shownCompleter.complete(false);
        preloadInterstitialAd();
        if (kDebugMode) {
          debugPrint('❌ Interstitial failed to show: $error');
        }
      },
    );

    try {
      await ad.show();
    } catch (e) {
      _isShowingInterstitial = false;
      ad.dispose();
      preloadInterstitialAd();
      if (kDebugMode) debugPrint('❌ Interstitial show error: $e');
      return false;
    }

    return shownCompleter.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => true, // show() a démarré
    );
  }

  /// Précharge une rewarded.
  Future<void> preloadRewardedAd() async {
    if (!adsEnabled || _isLoadingRewarded || _cachedRewardedAd != null) {
      return;
    }

    _isLoadingRewarded = true;
    try {
      await RewardedAd.load(
        adUnitId: _rewardedAdUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _cachedRewardedAd = ad;
            _isLoadingRewarded = false;
            ad.onPaidEvent = (adEvent, valueMicros, precision, currencyCode) {
              final revenue = valueMicros / 1000000.0;
              EcpmManager.recordRevenue(AdType.rewarded, revenue);
              if (kDebugMode) {
                debugPrint(
                    '💰 Rewarded revenue: \$${revenue.toStringAsFixed(4)}');
              }
            };
            if (kDebugMode) {
              debugPrint('✅ Rewarded preloaded - $_rewardedAdUnitId');
            }
          },
          onAdFailedToLoad: (error) {
            _cachedRewardedAd = null;
            _isLoadingRewarded = false;
            if (kDebugMode) {
              debugPrint(
                  '❌ Rewarded preload failed - $_rewardedAdUnitId: ${error.message}');
            }
          },
        ),
      );
    } catch (e) {
      _isLoadingRewarded = false;
      if (kDebugMode) {
        debugPrint('Error preloading rewarded: $e');
      }
    }
  }

  /// @deprecated Préférer [preloadRewardedAd] + [showRewardedAd]
  Future<RewardedAd?> loadRewardedAd() async {
    if (_cachedRewardedAd != null) return _cachedRewardedAd;
    await preloadRewardedAd();
    for (var i = 0; i < 20 && _isLoadingRewarded; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    return _cachedRewardedAd;
  }

  // Afficher une publicité récompensée (depuis le cache)
  Future<bool> showRewardedAd({
    required Function() onReward,
    required String rewardType,
  }) async {
    if (!adsEnabled || _isShowingRewarded) return false;

    if (_cachedRewardedAd == null) {
      await preloadRewardedAd();
      for (var i = 0; i < 25 && _isLoadingRewarded; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }

    final ad = _cachedRewardedAd;
    if (ad == null) {
      if (kDebugMode) {
        debugPrint('⏭️ Rewarded not ready — skip');
      }
      preloadRewardedAd();
      return false;
    }

    _cachedRewardedAd = null;
    _isShowingRewarded = true;

    // `show()` rend la main dès l'ouverture : on attend la fermeture pour
    // savoir si la récompense a été gagnée.
    bool rewardEarned = false;
    final closed = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {
        EcpmManager.recordImpression(AdType.rewarded);
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isShowingRewarded = false;
        preloadRewardedAd();
        if (!closed.isCompleted) closed.complete(rewardEarned);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isShowingRewarded = false;
        preloadRewardedAd();
        if (!closed.isCompleted) closed.complete(false);
        if (kDebugMode) {
          debugPrint('❌ Rewarded failed to show: $error');
        }
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (ad, reward) {
          rewardEarned = true;
          onReward();
        },
      );
    } catch (e) {
      _isShowingRewarded = false;
      ad.dispose();
      preloadRewardedAd();
      return false;
    }

    return closed.future;
  }

  // Vérifier si on doit afficher une pub interstitielle
  // ⚠️ Ne met PAS à jour _lastAdShownLevel ici — seulement après show réussi
  bool shouldShowInterstitialAd(int currentLevel) {
    if (!adsEnabled) return false;
    if (_isShowingInterstitial) return false;

    return currentLevel >
        _lastAdShownLevel + (AdMobConfig.interstitialFrequency - 1);
  }

  // 🔧 OPTIMISÉ: Affichage des pubs interstitielles moins intrusif
  // ⚠️ Ne met PAS à jour la fréquence ici — seulement après impression réelle
  bool shouldShowInterstitialAdOnLevelComplete(int currentLevel,
      {int stars = 0, bool won = true}) {
    if (!adsEnabled) return false;
    if (_isShowingInterstitial) return false;

    // ✅ JAMAIS de pub après une DÉFAITE - Le joueur est déjà frustré
    if (!won) {
      _consecutiveLosses++;
      if (kDebugMode) {
        debugPrint(
            '❌ Pas de pub après défaite ($_consecutiveLosses consécutive(s))');
      }
      return false;
    } else {
      _consecutiveLosses = 0;
    }

    // ✅ 3★ : pas de pub sauf si assez de niveaux se sont écoulés
    if (stars == 3) {
      final levelsSinceLastAd = currentLevel - _lastAdShownLevel;
      if (levelsSinceLastAd < AdMobConfig.interstitialFrequency * 2) {
        if (kDebugMode) {
          debugPrint('🌟 Pas de pub après 3★ (fréquence non atteinte)');
        }
        return false;
      }
    }

    // ✅ Ne JAMAIS afficher de pub sur les niveaux Boss (multiples de 10)
    if (currentLevel % 10 == 0) {
      if (kDebugMode) {
        debugPrint('👑 Pas de pub sur niveau Boss ($currentLevel)');
      }
      return false;
    }

    // ✅ Cooldown minimum entre les pubs
    if (_lastInterstitialTime != null) {
      final timeSinceLastAd = DateTime.now().difference(_lastInterstitialTime!);
      if (timeSinceLastAd < _minTimeBetweenInterstitials) {
        if (kDebugMode) {
          final remainingTime = _minTimeBetweenInterstitials - timeSinceLastAd;
          debugPrint(
              '⏱️ Cooldown actif - ${remainingTime.inSeconds}s restantes');
        }
        return false;
      }
    }

    final levelsSinceLastAd = currentLevel - _lastAdShownLevel;
    if (levelsSinceLastAd >= AdMobConfig.interstitialFrequency) {
      if (kDebugMode) {
        debugPrint('📺 Interstitial éligible (niveau $currentLevel)');
      }
      return true;
    }

    if (kDebugMode) {
      debugPrint(
          '⏭️ Pas de pub (seulement $levelsSinceLastAd niveau(x) depuis la dernière)');
    }
    return false;
  }

  // Réinitialiser le compteur de défaites consécutives
  void resetConsecutiveLosses() {
    _consecutiveLosses = 0;
  }

  // Activer/désactiver les publicités
  Future<void> setAdsEnabled(bool enabled) async {
    _adsEnabled = enabled;
    if (!enabled) {
      _disposeCachedAds();
    } else {
      preloadFullScreenAds();
    }
    await _saveUserPreferences();
    notifyListeners();
  }

  void _disposeCachedAds() {
    _cachedInterstitialAd?.dispose();
    _cachedInterstitialAd = null;
    _cachedRewardedAd?.dispose();
    _cachedRewardedAd = null;
    _isLoadingInterstitial = false;
    _isLoadingRewarded = false;
  }

  // Activer/désactiver l'utilisation des blocs d'annonces en enchère
  Future<void> setUseBiddingAds(bool enabled) async {
    if (_useBiddingAds == enabled) return;
    _useBiddingAds = enabled;
    await _saveUserPreferences();
    notifyListeners();
  }

  /// Indique si l'achat "sans publicité" est déjà actif
  bool get isAdFreePurchased => _adFreePurchased == 1;

  // Marquer l'achat "Sans publicité"
  Future<void> purchaseAdFree() async {
    _adFreePurchased = 1;
    _adsEnabled = false;
    _disposeCachedAds();
    await _saveUserPreferences();
    notifyListeners();
  }

  // Réinitialiser le compteur de pubs interstitielles
  Future<void> resetInterstitialCounter() async {
    _interstitialCounter = 0;
    await _saveUserPreferences();
  }

  // Obtenir les statistiques des publicités
  Map<String, dynamic> getAdStats() {
    return {
      'adsEnabled': adsEnabled,
      'adFreePurchased': _adFreePurchased == 1,
      'interstitialCounter': _interstitialCounter,
      'lastAdShownLevel': _lastAdShownLevel,
      'rewardedAdsWatched': _rewardedAdsWatched,
      'totalAdsWatched': _totalAdsWatched,
      'consecutiveRewardedAds': _consecutiveRewardedAds,
      'useBiddingAds': _useBiddingAds,
    };
  }

  // Système de récompenses progressives pour les publicités
  Map<String, dynamic> getRewardedAdBonus() {
    // Bonus basé sur le nombre de publicités regardées consécutivement
    int bonusMultiplier = 1;
    String bonusType = 'standard';

    if (_consecutiveRewardedAds >= 10) {
      bonusMultiplier = 5;
      bonusType = 'legendary';
    } else if (_consecutiveRewardedAds >= 5) {
      bonusMultiplier = 3;
      bonusType = 'epic';
    } else if (_consecutiveRewardedAds >= 3) {
      bonusMultiplier = 2;
      bonusType = 'rare';
    }

    return {
      'multiplier': bonusMultiplier,
      'type': bonusType,
      'consecutiveCount': _consecutiveRewardedAds,
    };
  }

  // Marquer qu'une publicité récompensée a été regardée
  Future<void> markRewardedAdWatched() async {
    _rewardedAdsWatched++;
    _totalAdsWatched++;
    _consecutiveRewardedAds++;
    _lastRewardedAdTime = DateTime.now();

    await _saveUserPreferences();
    notifyListeners();
  }

  // Réinitialiser la série de publicités récompensées (si le joueur n'en regarde pas pendant 24h)
  void checkRewardedAdStreak() {
    if (_lastRewardedAdTime != null) {
      final timeSinceLastAd = DateTime.now().difference(_lastRewardedAdTime!);
      if (timeSinceLastAd.inHours >= 24) {
        _consecutiveRewardedAds = 0;
        _saveUserPreferences();
      }
    }
  }

  // Vérifier si le joueur mérite une récompense bonus
  bool shouldOfferBonusReward() {
    // Offrir des récompenses bonus après certains milestones
    return _rewardedAdsWatched > 0 && _rewardedAdsWatched % 5 == 0;
  }

  // Calculer la récompense optimale pour encourager l'engagement
  Map<String, int> calculateOptimalReward(String rewardType) {
    final bonus = getRewardedAdBonus();
    final multiplier = bonus['multiplier'] as int;

    switch (rewardType) {
      case 'life':
        return {
          'lives': 1 * multiplier,
          'bonus_coins': multiplier > 1 ? 20 * (multiplier - 1) : 0,
        };
      case 'coins':
        return {
          'coins': 50 * multiplier,
          'bonus_gems': multiplier >= 3 ? 1 : 0,
        };
      case 'gems':
        return {
          'gems': 2 * multiplier,
          'bonus_coins': 25 * multiplier,
        };
      default:
        return {'coins': 25};
    }
  }

  // 📊 eCPM: Obtenir l'eCPM pour un type de publicité
  Future<double?> getEcpm(AdType adType) async {
    return await EcpmManager.getEcpm(adType);
  }

  // 📊 eCPM: Obtenir l'eCPM global (toutes publicités)
  Future<double?> getGlobalEcpm() async {
    return await EcpmManager.getGlobalEcpm();
  }

  // 📊 eCPM: Obtenir les statistiques complètes pour un type de publicité
  Future<Map<String, dynamic>> getEcpmStats(AdType adType) async {
    return await EcpmManager.getStats(adType);
  }

  // 📊 eCPM: Obtenir toutes les statistiques eCPM
  Future<Map<String, dynamic>> getAllEcpmStats() async {
    return await EcpmManager.getAllStats();
  }

  // 📊 eCPM: Obtenir le type de publicité le plus performant
  Future<AdType?> getBestPerformingAdType() async {
    return await EcpmManager.getBestPerformingAdType();
  }

  // 📊 eCPM: Obtenir les statistiques des publicités avec eCPM
  Future<Map<String, dynamic>> getAdStatsWithEcpm() async {
    final basicStats = getAdStats();
    final ecpmStats = await getAllEcpmStats();

    return {
      ...basicStats,
      'ecpm': ecpmStats,
    };
  }
}
