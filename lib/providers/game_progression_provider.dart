import 'package:flutter/foundation.dart';
import 'package:mind_bloom/models/world.dart';
import 'package:mind_bloom/providers/world_provider.dart';
import 'package:mind_bloom/providers/user_provider.dart';

/// Provider centralisé SIMPLIFIÉ pour gérer la progression du jeu
/// Se contente de synchroniser avec UserProvider au lieu de dupliquer la logique
class GameProgressionProvider extends ChangeNotifier {
  // Référence au UserProvider (source de vérité)
  UserProvider? _userProvider;

  // Cache pour les mondes déverrouillés
  List<World>? _cachedUnlockedWorlds;
  bool _cacheValid = false;

  // Getters qui délèguent au UserProvider
  Set<int> get completedLevels =>
      _userProvider?.completedLevels.toSet() ?? <int>{};
  Map<int, int> get levelStars => _userProvider?.levelStars ?? {};
  Map<int, int> get worldProgress => _userProvider?.worldProgress ?? {};

  /// Initialise le provider avec les références
  void initialize(UserProvider userProvider, WorldProvider worldProvider) {
    _userProvider = userProvider;

    if (kDebugMode) {
      debugPrint('=== GAME PROGRESSION INITIALIZED ===');
      debugPrint('Completed levels: ${completedLevels}');
      debugPrint('Level stars: $levelStars');
      debugPrint('World progress: $worldProgress');
      debugPrint('===================================');
    }

    _invalidateCache();
    notifyListeners();
  }

  /// ✅ Logique unifiée de déverrouillage des niveaux (IDs globaux 1-100)
  bool isLevelUnlocked(int levelId) {
    if (levelId == 1) return true;
    return completedLevels.contains(levelId - 1);
  }

  /// Logique unifiée de déverrouillage des mondes
  List<World> getUnlockedWorlds() {
    if (_cacheValid && _cachedUnlockedWorlds != null) {
      return _cachedUnlockedWorlds!;
    }

    final unlockedWorlds =
        WorldGenerator.getUnlockedWorlds(completedLevels.toList());

    _cachedUnlockedWorlds = unlockedWorlds;
    _cacheValid = true;
    return unlockedWorlds;
  }

  /// Marque un niveau comme complété (délègue au UserProvider)
  Future<void> completeLevel(int levelId, int stars, int score) async {
    if (_userProvider != null) {
      await _userProvider!.completeLevel(levelId, stars, score);
    }

    _invalidateCache();
    notifyListeners();

    // Court délai pour s'assurer que l'UI se met à jour
    await Future.delayed(const Duration(milliseconds: 100));
    notifyListeners();
  }

  /// Invalide le cache des mondes déverrouillés
  void _invalidateCache() {
    _cacheValid = false;
    _cachedUnlockedWorlds = null;
  }

  /// Force la synchronisation avec le UserProvider
  void syncWithUserProvider() {
    _invalidateCache();
    notifyListeners();
  }
}
