import 'package:flutter/foundation.dart';
import 'package:mind_bloom/providers/event_provider.dart';
import 'package:mind_bloom/providers/game_provider.dart';
import 'package:mind_bloom/providers/rewards_provider.dart';

/// Centralise la progression quêtes / events / collection après une victoire.
class RetentionTracker {
  RetentionTracker._();

  /// Appelé une fois par victoire (après [UserProvider.completeLevel]).
  static Future<void> onLevelWon({
    required RewardsProvider rewards,
    required EventProvider events,
    required GameProvider game,
    required int levelId,
    required int stars,
    required int score,
    required int coinsEarned,
  }) async {
    // --- Quêtes quotidiennes ---
    await rewards.incrementQuest('play_levels', 1);
    if (coinsEarned > 0) {
      await rewards.incrementQuest('collect_coins', coinsEarned);
    }

    // --- Events actifs ---
    if (events.annualEventsData == null) {
      await events.initialize();
    }
    await _updateActiveEventChallenges(
      events: events,
      stars: stars,
      score: score,
    );

    // --- Collection : chaque win compte ---
    final estimatedMatches = (score / 30).round().clamp(1, 9999);
    game.updateCollectionProgress(
      matches: estimatedMatches,
      levelWon: true,
      perfectLevel: stars == 3 ? 1 : null,
    );
  }

  static Future<void> onBoosterUsed(RewardsProvider rewards) async {
    await rewards.incrementQuest('use_powerups', 1);
  }

  static Future<void> onWorldCompleted(RewardsProvider rewards) async {
    await rewards.incrementQuest('complete_world', 1);
  }

  static Future<void> _updateActiveEventChallenges({
    required EventProvider events,
    required int stars,
    required int score,
  }) async {
    for (final event in events.getActiveEvents()) {
      final eventId = event['id'] as String?;
      if (eventId == null) continue;

      final challenges = event['challenges'] as List<dynamic>? ?? [];
      for (final challenge in challenges) {
        final challengeId = challenge['id']?.toString();
        if (challengeId == null) continue;

        final delta = _challengeDelta(
          challengeId: challengeId,
          stars: stars,
          score: score,
        );
        if (delta <= 0) continue;

        final current = events.getChallengeProgress(eventId, challengeId);
        final target = (challenge['target'] as num?)?.toInt() ?? 999999;
        final next = (current + delta).clamp(0, target);
        if (next == current) continue;

        await events.updateChallengeProgress(eventId, challengeId, next);
        if (kDebugMode) {
          debugPrint(
              '📅 Event $eventId / $challengeId → $next/$target (+$delta)');
        }
      }
    }
  }

  /// Mappe l'id du challenge (pas de champ `type` dans le modèle).
  static int _challengeDelta({
    required String challengeId,
    required int stars,
    required int score,
  }) {
    final id = challengeId.toLowerCase();

    // Score cumulatif
    if (id.contains('score') || id.contains('points')) {
      return score;
    }

    // Étoiles cumulées
    if (id.contains('star') || id.contains('earn_stars')) {
      return stars;
    }

    // 3★ only
    if (id == 'patriotic_spirit') {
      return stars == 3 ? 1 : 0;
    }

    // Collection / matches-like
    if (id.contains('collection') ||
        id.contains('eggs') ||
        id.contains('treat') ||
        id.contains('gift') ||
        id.contains('heart') ||
        id.contains('snow') ||
        id.contains('harvest')) {
      return 1 + (stars >= 2 ? 1 : 0);
    }

    // Jours / loyalty / sunny — +1 par session gagnante
    if (id.contains('day') ||
        id.contains('loyalty') ||
        id.contains('sunny') ||
        id.contains('fresh_start') ||
        id.contains('resolution')) {
      return 1;
    }

    // Niveaux / quêtes / explore / actions génériques
    if (id.contains('level') ||
        id.contains('quest') ||
        id.contains('complete') ||
        id.contains('play') ||
        id.contains('explore') ||
        id.contains('action') ||
        id.contains('wonderland') ||
        id.contains('celebration') ||
        id.contains('spirit') ||
        id.contains('eco')) {
      return 1;
    }

    // Fallback prudent : +1 pour ne pas laisser les challenges à 0
    return 1;
  }
}
