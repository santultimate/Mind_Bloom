import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Types de publicités
enum AdType {
  banner,
  interstitial,
  rewarded,
}

/// Service de gestion de l'eCPM (Effective Cost Per Mille)
/// 
/// L'eCPM = (revenu total ÷ impressions) × 1 000
/// 
/// Ce service suit les impressions et les revenus pour chaque type de publicité
/// et calcule l'eCPM pour optimiser la stratégie publicitaire.
class EcpmManager {
  static const String _keyPrefix = 'ecpm_';
  
  // Clés pour les statistiques par type de publicité
  static const String _keyBannerImpressions = '${_keyPrefix}banner_impressions';
  static const String _keyBannerRevenue = '${_keyPrefix}banner_revenue';
  static const String _keyInterstitialImpressions = '${_keyPrefix}interstitial_impressions';
  static const String _keyInterstitialRevenue = '${_keyPrefix}interstitial_revenue';
  static const String _keyRewardedImpressions = '${_keyPrefix}rewarded_impressions';
  static const String _keyRewardedRevenue = '${_keyPrefix}rewarded_revenue';
  
  // Clés pour les statistiques globales
  static const String _keyTotalImpressions = '${_keyPrefix}total_impressions';
  static const String _keyTotalRevenue = '${_keyPrefix}total_revenue';
  static const String _keyLastUpdate = '${_keyPrefix}last_update';

  /// Enregistrer une impression publicitaire
  /// 
  /// [adType] : Type de publicité (banner, interstitial, rewarded)
  /// [revenue] : Revenu estimé en USD (optionnel, peut être null si non disponible)
  static Future<void> recordImpression(AdType adType, {double? revenue}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Incrémenter les impressions pour le type de publicité
      final impressionsKey = _getImpressionsKey(adType);
      final currentImpressions = prefs.getInt(impressionsKey) ?? 0;
      await prefs.setInt(impressionsKey, currentImpressions + 1);
      
      // Ajouter le revenu si disponible
      if (revenue != null && revenue > 0) {
        final revenueKey = _getRevenueKey(adType);
        final currentRevenue = prefs.getDouble(revenueKey) ?? 0.0;
        await prefs.setDouble(revenueKey, currentRevenue + revenue);
      }
      
      // Mettre à jour les statistiques globales
      final totalImpressions = prefs.getInt(_keyTotalImpressions) ?? 0;
      await prefs.setInt(_keyTotalImpressions, totalImpressions + 1);
      
      if (revenue != null && revenue > 0) {
        final totalRevenue = prefs.getDouble(_keyTotalRevenue) ?? 0.0;
        await prefs.setDouble(_keyTotalRevenue, totalRevenue + revenue);
      }
      
      // Mettre à jour la date de dernière mise à jour
      await prefs.setString(_keyLastUpdate, DateTime.now().toIso8601String());
      
      if (kDebugMode) {
        debugPrint('📊 eCPM: Impression enregistrée pour ${adType.name}');
        if (revenue != null) {
          debugPrint('   Revenu: \$${revenue.toStringAsFixed(4)}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors de l\'enregistrement de l\'impression: $e');
      }
    }
  }

  /// Enregistrer uniquement le revenu associé à une publicité déjà comptée.
  ///
  /// Empêche l'incrémentation multiple du nombre d'impressions lorsqu'un
  /// `onPaidEvent` est déclenché après `onAdImpression`.
  static Future<void> recordRevenue(AdType adType, double revenue) async {
    if (revenue <= 0) {
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();

      final revenueKey = _getRevenueKey(adType);
      final currentRevenue = prefs.getDouble(revenueKey) ?? 0.0;
      await prefs.setDouble(revenueKey, currentRevenue + revenue);

      final totalRevenue = prefs.getDouble(_keyTotalRevenue) ?? 0.0;
      await prefs.setDouble(_keyTotalRevenue, totalRevenue + revenue);

      await prefs.setString(_keyLastUpdate, DateTime.now().toIso8601String());

      if (kDebugMode) {
        debugPrint(
          '💰 eCPM: Revenu ajouté (${adType.name}) \$${revenue.toStringAsFixed(4)}',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors de l\'enregistrement du revenu: $e');
      }
    }
  }

  /// Calculer l'eCPM pour un type de publicité
  /// 
  /// eCPM = (revenu total ÷ impressions) × 1 000
  /// 
  /// Retourne null si pas assez de données (moins de 100 impressions recommandées)
  static Future<double?> getEcpm(AdType adType) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final impressions = prefs.getInt(_getImpressionsKey(adType)) ?? 0;
      final revenue = prefs.getDouble(_getRevenueKey(adType)) ?? 0.0;
      
      if (impressions == 0) {
        return null;
      }
      
      // Calculer l'eCPM : (revenu total ÷ impressions) × 1 000
      final ecpm = (revenue / impressions) * 1000;
      
      return ecpm;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors du calcul de l\'eCPM: $e');
      }
      return null;
    }
  }

  /// Obtenir l'eCPM global (toutes publicités confondues)
  static Future<double?> getGlobalEcpm() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final totalImpressions = prefs.getInt(_keyTotalImpressions) ?? 0;
      final totalRevenue = prefs.getDouble(_keyTotalRevenue) ?? 0.0;
      
      if (totalImpressions == 0) {
        return null;
      }
      
      // Calculer l'eCPM global : (revenu total ÷ impressions) × 1 000
      final ecpm = (totalRevenue / totalImpressions) * 1000;
      
      return ecpm;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors du calcul de l\'eCPM global: $e');
      }
      return null;
    }
  }

  /// Obtenir les statistiques complètes pour un type de publicité
  static Future<Map<String, dynamic>> getStats(AdType adType) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final impressions = prefs.getInt(_getImpressionsKey(adType)) ?? 0;
      final revenue = prefs.getDouble(_getRevenueKey(adType)) ?? 0.0;
      final ecpm = await getEcpm(adType);
      
      return {
        'adType': adType.name,
        'impressions': impressions,
        'revenue': revenue,
        'ecpm': ecpm,
        'revenuePerImpression': impressions > 0 ? revenue / impressions : 0.0,
      };
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors de la récupération des stats: $e');
      }
      return {};
    }
  }

  /// Obtenir toutes les statistiques (tous types de publicités)
  static Future<Map<String, dynamic>> getAllStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final bannerStats = await getStats(AdType.banner);
      final interstitialStats = await getStats(AdType.interstitial);
      final rewardedStats = await getStats(AdType.rewarded);
      
      final totalImpressions = prefs.getInt(_keyTotalImpressions) ?? 0;
      final totalRevenue = prefs.getDouble(_keyTotalRevenue) ?? 0.0;
      final globalEcpm = await getGlobalEcpm();
      
      final lastUpdateString = prefs.getString(_keyLastUpdate);
      DateTime? lastUpdate;
      if (lastUpdateString != null) {
        lastUpdate = DateTime.parse(lastUpdateString);
      }
      
      return {
        'banner': bannerStats,
        'interstitial': interstitialStats,
        'rewarded': rewardedStats,
        'total': {
          'impressions': totalImpressions,
          'revenue': totalRevenue,
          'ecpm': globalEcpm,
        },
        'lastUpdate': lastUpdate?.toIso8601String(),
      };
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors de la récupération de toutes les stats: $e');
      }
      return {};
    }
  }

  /// Obtenir le type de publicité le plus performant (meilleur eCPM)
  static Future<AdType?> getBestPerformingAdType() async {
    try {
      final bannerEcpm = await getEcpm(AdType.banner) ?? 0.0;
      final interstitialEcpm = await getEcpm(AdType.interstitial) ?? 0.0;
      final rewardedEcpm = await getEcpm(AdType.rewarded) ?? 0.0;
      
      final ecpmMap = {
        AdType.banner: bannerEcpm,
        AdType.interstitial: interstitialEcpm,
        AdType.rewarded: rewardedEcpm,
      };
      
      // Trier par eCPM décroissant
      final sortedEntries = ecpmMap.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      
      // Retourner le type avec le meilleur eCPM (si > 0)
      if (sortedEntries.isNotEmpty && sortedEntries.first.value > 0) {
        return sortedEntries.first.key;
      }
      
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors de la détermination du meilleur type: $e');
      }
      return null;
    }
  }

  /// Réinitialiser toutes les statistiques eCPM
  static Future<void> resetStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      await prefs.remove(_keyBannerImpressions);
      await prefs.remove(_keyBannerRevenue);
      await prefs.remove(_keyInterstitialImpressions);
      await prefs.remove(_keyInterstitialRevenue);
      await prefs.remove(_keyRewardedImpressions);
      await prefs.remove(_keyRewardedRevenue);
      await prefs.remove(_keyTotalImpressions);
      await prefs.remove(_keyTotalRevenue);
      await prefs.remove(_keyLastUpdate);
      
      if (kDebugMode) {
        debugPrint('🔄 Statistiques eCPM réinitialisées');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Erreur lors de la réinitialisation: $e');
      }
    }
  }

  /// Obtenir la clé pour les impressions d'un type de publicité
  static String _getImpressionsKey(AdType adType) {
    switch (adType) {
      case AdType.banner:
        return _keyBannerImpressions;
      case AdType.interstitial:
        return _keyInterstitialImpressions;
      case AdType.rewarded:
        return _keyRewardedImpressions;
    }
  }

  /// Obtenir la clé pour les revenus d'un type de publicité
  static String _getRevenueKey(AdType adType) {
    switch (adType) {
      case AdType.banner:
        return _keyBannerRevenue;
      case AdType.interstitial:
        return _keyInterstitialRevenue;
      case AdType.rewarded:
        return _keyRewardedRevenue;
    }
  }

  /// Formater l'eCPM pour l'affichage
  static String formatEcpm(double? ecpm) {
    if (ecpm == null) {
      return 'N/A';
    }
    return '\$${ecpm.toStringAsFixed(2)}';
  }

  /// Formater le revenu pour l'affichage
  static String formatRevenue(double revenue) {
    if (revenue < 0.01) {
      return '\$${revenue.toStringAsFixed(4)}';
    }
    return '\$${revenue.toStringAsFixed(2)}';
  }
}

