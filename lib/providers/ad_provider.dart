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
      _isInitialized = true;

      if (kDebugMode) {
        // debugPrint('🚀 AdProvider initialized successfully (ads enabled)');
        // debugPrint('📱 Platform: ${Platform.isAndroid ? 'Android' : 'iOS'}');
        // debugPrint('🎯 Banner Ad Unit ID: $_bannerAdUnitId');
        // debugPrint('🎯 Interstitial Ad Unit ID: $_interstitialAdUnitId');
        // debugPrint('🎯 Rewarded Ad Unit ID: $_rewardedAdUnitId');
      }
    } catch (e) {
      if (kDebugMode) {
        // debugPrint('Error initializing AdProvider: $e');
      }
    }
  }

  // Charger les préférences utilisateur
  Future<void> _loadUserPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _adsEnabled = prefs.getBool('ads_enabled') ?? true;
    _adFreePurchased = prefs.getInt('ad_free_purchased') ?? 0;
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
  }

  // Créer une bannière publicitaire
  BannerAd createBannerAd() {
    return BannerAd(
      adUnitId: _bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (kDebugMode) {
            debugPrint(
                '✅ Banner ad loaded successfully - Unit ID: $_bannerAdUnitId');
          }
        },
        onAdFailedToLoad: (ad, error) {
          if (kDebugMode) {
            debugPrint(
                '❌ Banner ad failed to load - Unit ID: $_bannerAdUnitId');
            debugPrint('   Error code: ${error.code}');
            debugPrint('   Error message: ${error.message}');
            debugPrint('   Error domain: ${error.domain}');
          }
          ad.dispose();
        },
        onAdOpened: (ad) {
          if (kDebugMode) {
            // debugPrint('Banner ad opened');
          }
        },
        onAdClosed: (ad) {
          if (kDebugMode) {
            // debugPrint('Banner ad closed');
          }
        },
        // 📊 eCPM: Enregistrer l'impression de la bannière
        onAdImpression: (ad) {
          // Enregistrer l'impression (revenu sera ajouté via onPaidEvent si disponible)
          EcpmManager.recordImpression(AdType.banner);
        },
        // 📊 eCPM: Enregistrer le revenu de la bannière
        onPaidEvent: (ad, valueMicros, precision, currencyCode) {
          final revenue = valueMicros / 1000000.0;
          EcpmManager.recordRevenue(AdType.banner, revenue);
          if (kDebugMode) {
            debugPrint('💰 Banner ad revenue: \$${revenue.toStringAsFixed(4)}');
          }
        },
      ),
    );
  }

  // Charger une publicité interstitielle
  Future<InterstitialAd?> loadInterstitialAd() async {
    if (!adsEnabled) return null;

    try {
      InterstitialAd? interstitialAd;
      await InterstitialAd.load(
        adUnitId: _interstitialAdUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            interstitialAd = ad;
            ad.onPaidEvent = (adEvent, valueMicros, precision, currencyCode) {
              final revenue = valueMicros / 1000000.0;
              EcpmManager.recordRevenue(AdType.interstitial, revenue);
              if (kDebugMode) {
                debugPrint(
                    '💰 Interstitial ad revenue: \$${revenue.toStringAsFixed(4)}');
              }
            };
            if (kDebugMode) {
              debugPrint(
                  '✅ Interstitial ad loaded successfully - Unit ID: $_interstitialAdUnitId');
            }
          },
          onAdFailedToLoad: (error) {
            if (kDebugMode) {
              debugPrint(
                  '❌ Interstitial ad failed to load - Unit ID: $_interstitialAdUnitId');
              // debugPrint('   Error code: ${error.code}');
              // debugPrint('   Error message: ${error.message}');
              // debugPrint('   Error domain: ${error.domain}');
            }
          },
        ),
      );
      return interstitialAd;
    } catch (e) {
      if (kDebugMode) {
        // debugPrint('Error loading interstitial ad: $e');
      }
      return null;
    }
  }

  // Afficher une publicité interstitielle
  Future<bool> showInterstitialAd() async {
    if (!adsEnabled) return false;

    // Vérifier si on doit afficher une pub (tous les 3 niveaux)
    if (_interstitialCounter < 3) {
      _interstitialCounter++;
      await _saveUserPreferences();
      return false;
    }

    final ad = await loadInterstitialAd();
    if (ad == null) return false;

    bool adShown = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {
        adShown = true;
        // 📊 eCPM: Enregistrer l'impression de l'interstitielle
        EcpmManager.recordImpression(AdType.interstitial);
        if (kDebugMode) {
          // debugPrint('Interstitial ad showed full screen content');
        }
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _interstitialCounter = 0;
        _saveUserPreferences();
        if (kDebugMode) {
          // debugPrint('Interstitial ad dismissed');
        }
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        if (kDebugMode) {
          // debugPrint('Interstitial ad failed to show: $error');
        }
      },
    );

    // 📊 eCPM: Note: Le revenu sera disponible via l'API AdMob Reporting
    // Pour l'instant, on enregistre seulement l'impression
    // Le revenu peut être ajouté manuellement via EcpmManager.recordImpression() avec revenue

    await ad.show();
    return adShown;
  }

  // Charger une publicité récompensée
  Future<RewardedAd?> loadRewardedAd() async {
    if (!adsEnabled) return null;

    try {
      RewardedAd? rewardedAd;
      await RewardedAd.load(
        adUnitId: _rewardedAdUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            rewardedAd = ad;
            ad.onPaidEvent = (adEvent, valueMicros, precision, currencyCode) {
              final revenue = valueMicros / 1000000.0;
              EcpmManager.recordRevenue(AdType.rewarded, revenue);
              if (kDebugMode) {
                debugPrint(
                    '💰 Rewarded ad revenue: \$${revenue.toStringAsFixed(4)}');
              }
            };
            if (kDebugMode) {
              debugPrint(
                  '✅ Rewarded ad loaded successfully - Unit ID: $_rewardedAdUnitId');
            }
          },
          onAdFailedToLoad: (error) {
            if (kDebugMode) {
              debugPrint(
                  '❌ Rewarded ad failed to load - Unit ID: $_rewardedAdUnitId');
              // debugPrint('   Error code: ${error.code}');
              // debugPrint('   Error message: ${error.message}');
              // debugPrint('   Error domain: ${error.domain}');
            }
          },
        ),
      );
      return rewardedAd;
    } catch (e) {
      if (kDebugMode) {
        // debugPrint('Error loading rewarded ad: $e');
      }
      return null;
    }
  }

  // Afficher une publicité récompensée
  Future<bool> showRewardedAd({
    required Function() onReward,
    required String rewardType,
  }) async {
    if (!adsEnabled) return false;

    final ad = await loadRewardedAd();
    if (ad == null) return false;

    bool rewardEarned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {
        // 📊 eCPM: Enregistrer l'impression de la publicité récompensée
        EcpmManager.recordImpression(AdType.rewarded);
        if (kDebugMode) {
          // debugPrint('Rewarded ad showed full screen content');
        }
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (kDebugMode) {
          // debugPrint('Rewarded ad dismissed');
        }
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        if (kDebugMode) {
          // debugPrint('Rewarded ad failed to show: $error');
        }
      },
    );

    // 📊 eCPM: Note: Le revenu sera disponible via l'API AdMob Reporting
    // Pour l'instant, on enregistre seulement l'impression
    // Le revenu peut être ajouté manuellement via EcpmManager.recordImpression() avec revenue

    await ad.show(
      onUserEarnedReward: (ad, reward) {
        rewardEarned = true;
        onReward();
        if (kDebugMode) {
          // debugPrint('User earned reward: ${reward.amount} ${reward.type}');
        }
      },
    );

    return rewardEarned;
  }

  // Vérifier si on doit afficher une pub interstitielle
  bool shouldShowInterstitialAd(int currentLevel) {
    if (!adsEnabled) return false;

    // Afficher une pub selon la fréquence configurée
    if (currentLevel >
        _lastAdShownLevel + (AdMobConfig.interstitialFrequency - 1)) {
      _lastAdShownLevel = currentLevel;
      _saveUserPreferences();
      return true;
    }

    return false;
  }

  // 🔧 OPTIMISÉ: Affichage des pubs interstitielles moins intrusif
  bool shouldShowInterstitialAdOnLevelComplete(int currentLevel,
      {int stars = 0, bool won = true}) {
    if (!adsEnabled) return false;

    // ✅ JAMAIS de pub après une DÉFAITE - Le joueur est déjà frustré
    if (!won) {
      _consecutiveLosses++;
      if (kDebugMode) {
        debugPrint(
            '❌ Pas de pub après défaite ($_consecutiveLosses consécutive(s))');
      }
      return false;
    } else {
      _consecutiveLosses = 0; // Reset le compteur de défaites
    }

    // ✅ Ne JAMAIS afficher de pub après une victoire parfaite (3 étoiles)
    if (stars == 3) {
      if (kDebugMode) {
        debugPrint('🌟 Pas de pub après 3 étoiles - Récompenser le joueur !');
      }
      return false;
    }

    // ✅ Ne JAMAIS afficher de pub sur les niveaux Boss (multiples de 10)
    if (currentLevel % 10 == 0) {
      if (kDebugMode) {
        debugPrint('👑 Pas de pub sur niveau Boss ($currentLevel)');
      }
      return false;
    }

    // ✅ Respecter un cooldown minimum de 2 minutes entre les pubs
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

    // ✅ Afficher une pub tous les 5 niveaux seulement (au lieu de 2)
    final levelsSinceLastAd = currentLevel - _lastAdShownLevel;
    if (levelsSinceLastAd >= AdMobConfig.interstitialFrequency) {
      _lastAdShownLevel = currentLevel;
      _lastInterstitialTime = DateTime.now(); // Marquer le temps de la pub
      _saveUserPreferences();
      if (kDebugMode) {
        debugPrint('📺 Pub interstitielle affichée (niveau $currentLevel)');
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
    await _saveUserPreferences();
    notifyListeners();
  }

  // Activer/désactiver l'utilisation des blocs d'annonces en enchère
  Future<void> setUseBiddingAds(bool enabled) async {
    if (_useBiddingAds == enabled) return;
    _useBiddingAds = enabled;
    await _saveUserPreferences();
    notifyListeners();
  }

  // Marquer l'achat "Sans publicité"
  Future<void> purchaseAdFree() async {
    _adFreePurchased = 1;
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
