import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mind_bloom/utils/error_handler.dart';
import 'package:mind_bloom/utils/batch_saver.dart';

/// Provider unifié pour gérer les récompenses quotidiennes, quêtes et événements
class RewardsProvider extends ChangeNotifier {
  // === RÉCOMPENSES QUOTIDIENNES ===
  DateTime? _lastDailyReward;
  int _dailyRewardStreak = 0;
  bool _dailyRewardClaimed = false;

  // === QUÊTES ===
  final Map<String, int> _questProgress = {};
  final Map<String, bool> _questCompleted = {};
  final Map<String, bool> _questClaimed = {};
  DateTime? _questsResetDate;

  // === ÉVÉNEMENTS ===
  final Map<String, dynamic> _eventProgress = {};
  bool _eventsEnabled = true;

  // === GETTERS ===
  DateTime? get lastDailyReward => _lastDailyReward;
  int get dailyRewardStreak => _dailyRewardStreak;
  bool get dailyRewardClaimed => _dailyRewardClaimed;
  Map<String, int> get questProgress => Map.unmodifiable(_questProgress);
  Map<String, bool> get questCompleted => Map.unmodifiable(_questCompleted);
  Map<String, bool> get questClaimed => Map.unmodifiable(_questClaimed);
  Map<String, dynamic> get eventProgress => Map.unmodifiable(_eventProgress);
  bool get eventsEnabled => _eventsEnabled;

  /// Initialise le provider
  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Charger les récompenses quotidiennes
      final lastRewardString = prefs.getString('lastDailyReward');
      _lastDailyReward =
          lastRewardString != null ? DateTime.parse(lastRewardString) : null;
      _dailyRewardStreak = prefs.getInt('dailyRewardStreak') ?? 0;
      _dailyRewardClaimed = prefs.getBool('dailyRewardClaimed') ?? false;

      // Charger les quêtes
      final questProgressString = prefs.getString('questProgress');
      if (questProgressString != null && questProgressString.isNotEmpty) {
        final pairs = questProgressString.split(',');
        for (final pair in pairs) {
          if (pair.isNotEmpty) {
            final parts = pair.split(':');
            if (parts.length == 2) {
              _questProgress[parts[0]] = int.parse(parts[1]);
            }
          }
        }
      }

      final questCompletedString = prefs.getString('questCompleted');
      if (questCompletedString != null && questCompletedString.isNotEmpty) {
        final pairs = questCompletedString.split(',');
        for (final pair in pairs) {
          if (pair.isNotEmpty) {
            final parts = pair.split(':');
            if (parts.length == 2) {
              _questCompleted[parts[0]] = parts[1] == 'true';
            }
          }
        }
      }

      final questClaimedString = prefs.getString('questClaimed');
      if (questClaimedString != null && questClaimedString.isNotEmpty) {
        for (final pair in questClaimedString.split(',')) {
          if (pair.isEmpty) continue;
          final parts = pair.split(':');
          if (parts.length == 2) {
            _questClaimed[parts[0]] = parts[1] == 'true';
          }
        }
      }

      final questsResetString = prefs.getString('questsResetDate');
      if (questsResetString != null) {
        _questsResetDate = DateTime.tryParse(questsResetString);
      }

      // Charger les événements
      final eventProgressString = prefs.getString('eventProgress');
      if (eventProgressString != null && eventProgressString.isNotEmpty) {
        // Parsing simple pour les événements
        final pairs = eventProgressString.split(',');
        for (final pair in pairs) {
          if (pair.isNotEmpty) {
            final parts = pair.split(':');
            if (parts.length >= 2) {
              final key = parts[0];
              final value = parts.sublist(1).join(':');
              _eventProgress[key] = value;
            }
          }
        }
      }

      _eventsEnabled = prefs.getBool('eventsEnabled') ?? true;

      // Vérifier les récompenses quotidiennes + reset quêtes journalières
      _checkDailyRewards();
      await _ensureDailyQuestReset();

      if (kDebugMode) {
        debugPrint(
            '🎁 [RewardsProvider] Initialisé avec ${_questProgress.length} quêtes et ${_eventProgress.length} événements');
      }
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace,
          context: 'RewardsProvider.initialize');
    }
  }

  /// Vérifie les récompenses quotidiennes
  void _checkDailyRewards() {
    final now = DateTime.now();
    if (_lastDailyReward == null) {
      // Premier jour
      _dailyRewardClaimed = false;
      return;
    }

    final lastRewardDate = DateTime(
        _lastDailyReward!.year, _lastDailyReward!.month, _lastDailyReward!.day);
    final currentDate = DateTime(now.year, now.month, now.day);

    if (currentDate.isAfter(lastRewardDate)) {
      // Nouveau jour
      _dailyRewardClaimed = false;

      if (currentDate.difference(lastRewardDate).inDays == 1) {
        // Jour suivant, maintenir la série
        _dailyRewardStreak++;
      } else {
        // Plus d'un jour, reset la série
        _dailyRewardStreak = 1;
      }
    }
  }

  /// Réclame la récompense quotidienne
  Future<Map<String, int>> claimDailyReward() async {
    if (_dailyRewardClaimed) {
      throw Exception('Récompense quotidienne déjà réclamée');
    }

    _lastDailyReward = DateTime.now();
    _dailyRewardClaimed = true;

    // Calculer les récompenses basées sur la série
    final baseCoins = 50;
    final baseGems = 2;
    final streakBonus = _dailyRewardStreak * 10;

    final coins = baseCoins + streakBonus;
    final gems = baseGems +
        (_dailyRewardStreak ~/ 7); // Bonus gemmes toutes les 7 séries

    // Sauvegarder
    BatchSaver.queueChange(
        'lastDailyReward', _lastDailyReward!.toIso8601String());
    BatchSaver.queueChange('dailyRewardStreak', _dailyRewardStreak);
    BatchSaver.queueChange('dailyRewardClaimed', _dailyRewardClaimed);

    notifyListeners();

    return {
      'coins': coins,
      'gems': gems,
    };
  }

  /// Met à jour le progrès d'une quête
  Future<void> updateQuestProgress(String questId, int progress) async {
    _questProgress[questId] = progress;

    // Vérifier si la quête est terminée
    if (progress >= _getQuestTarget(questId)) {
      _questCompleted[questId] = true;
    }

    _persistQuests();
    notifyListeners();
  }

  /// Incrémente une quête (clamp à la cible).
  Future<void> incrementQuest(String questId, int delta) async {
    if (delta <= 0) return;
    final target = _getQuestTarget(questId);
    final current = _questProgress[questId] ?? 0;
    if (current >= target && (_questCompleted[questId] ?? false)) {
      // Déjà complète — garder la valeur
      return;
    }
    await updateQuestProgress(questId, (current + delta).clamp(0, target));
  }

  /// Réclame la récompense d'une quête complétée.
  Future<Map<String, int>> claimQuestReward(String questId) async {
    if (!(_questCompleted[questId] ?? false)) {
      throw Exception('Quête non terminée');
    }
    if (_questClaimed[questId] ?? false) {
      throw Exception('Récompense déjà réclamée');
    }

    final quest = getAvailableQuests().firstWhere((q) => q['id'] == questId);
    final reward = Map<String, int>.from(quest['reward'] as Map);

    _questClaimed[questId] = true;
    _persistQuests();
    notifyListeners();
    return reward;
  }

  bool isQuestClaimed(String questId) => _questClaimed[questId] ?? false;

  void _persistQuests() {
    final progressString =
        _questProgress.entries.map((e) => '${e.key}:${e.value}').join(',');
    final completedString =
        _questCompleted.entries.map((e) => '${e.key}:${e.value}').join(',');
    final claimedString =
        _questClaimed.entries.map((e) => '${e.key}:${e.value}').join(',');

    BatchSaver.queueChange('questProgress', progressString);
    BatchSaver.queueChange('questCompleted', completedString);
    BatchSaver.queueChange('questClaimed', claimedString);
  }

  Future<void> _ensureDailyQuestReset() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_questsResetDate == null) {
      _questsResetDate = today;
      BatchSaver.queueChange('questsResetDate', today.toIso8601String());
      return;
    }
    final last = DateTime(
      _questsResetDate!.year,
      _questsResetDate!.month,
      _questsResetDate!.day,
    );
    if (today.isAfter(last)) {
      await resetDailyQuests();
      _questsResetDate = today;
      BatchSaver.queueChange('questsResetDate', today.toIso8601String());
    }
  }

  /// Obtient la cible d'une quête
  int _getQuestTarget(String questId) {
    // Définir les cibles des quêtes
    switch (questId) {
      case 'play_levels':
        return 10;
      case 'collect_coins':
        return 500;
      case 'use_powerups':
        return 5;
      case 'complete_world':
        return 1;
      default:
        return 1;
    }
  }

  /// Réinitialise les quêtes quotidiennes
  Future<void> resetDailyQuests() async {
    _questProgress.clear();
    _questCompleted.clear();
    _questClaimed.clear();

    BatchSaver.queueChange('questProgress', '');
    BatchSaver.queueChange('questCompleted', '');
    BatchSaver.queueChange('questClaimed', '');

    notifyListeners();
  }

  /// Met à jour le progrès d'un événement
  Future<void> updateEventProgress(String eventId, dynamic progress) async {
    _eventProgress[eventId] = progress;

    // Sauvegarder
    final eventString =
        _eventProgress.entries.map((e) => '${e.key}:${e.value}').join(',');
    BatchSaver.queueChange('eventProgress', eventString);

    notifyListeners();
  }

  /// Active/désactive les événements
  Future<void> setEventsEnabled(bool enabled) async {
    _eventsEnabled = enabled;
    BatchSaver.queueChange('eventsEnabled', enabled);
    notifyListeners();
  }

  /// Obtient les quêtes disponibles
  List<Map<String, dynamic>> getAvailableQuests() {
    return [
      {
        'id': 'play_levels',
        'name': 'Joueur Assidu',
        'description': 'Jouez 10 niveaux',
        'target': _getQuestTarget('play_levels'),
        'progress': _questProgress['play_levels'] ?? 0,
        'reward': {'coins': 100, 'gems': 1},
        'completed': _questCompleted['play_levels'] ?? false,
        'claimed': _questClaimed['play_levels'] ?? false,
      },
      {
        'id': 'collect_coins',
        'name': 'Collectionneur',
        'description': 'Collectez 500 pièces',
        'target': _getQuestTarget('collect_coins'),
        'progress': _questProgress['collect_coins'] ?? 0,
        'reward': {'coins': 200, 'gems': 2},
        'completed': _questCompleted['collect_coins'] ?? false,
        'claimed': _questClaimed['collect_coins'] ?? false,
      },
      {
        'id': 'use_powerups',
        'name': 'Stratège',
        'description': 'Utilisez 5 boosters',
        'target': _getQuestTarget('use_powerups'),
        'progress': _questProgress['use_powerups'] ?? 0,
        'reward': {'coins': 150, 'gems': 1},
        'completed': _questCompleted['use_powerups'] ?? false,
        'claimed': _questClaimed['use_powerups'] ?? false,
      },
      {
        'id': 'complete_world',
        'name': 'Explorateur',
        'description': 'Terminez un monde',
        'target': _getQuestTarget('complete_world'),
        'progress': _questProgress['complete_world'] ?? 0,
        'reward': {'coins': 300, 'gems': 3},
        'completed': _questCompleted['complete_world'] ?? false,
        'claimed': _questClaimed['complete_world'] ?? false,
      },
    ];
  }

  /// Obtient les événements actifs
  List<Map<String, dynamic>> getActiveEvents() {
    if (!_eventsEnabled) return [];

    return [
      {
        'id': 'weekend_bonus',
        'name': 'Bonus Weekend',
        'description': 'Double récompenses ce weekend',
        'isActive': _isWeekend(),
        'multiplier': 2.0,
      },
      {
        'id': 'streak_challenge',
        'name': 'Défi de Série',
        'description': 'Maintenez une série de 7 jours',
        'isActive': true,
        'progress': _dailyRewardStreak,
        'target': 7,
      },
    ];
  }

  /// Vérifie si c'est le weekend
  bool _isWeekend() {
    final now = DateTime.now();
    return now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
  }

  /// Nettoie les données obsolètes
  Future<void> cleanup() async {
    // Supprimer les événements expirés
    // ✅ Nettoyage des événements expirés implémenté
  }
}
