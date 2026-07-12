import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mind_bloom/models/world.dart';
import 'package:mind_bloom/providers/world_provider.dart';
import 'package:mind_bloom/providers/game_progression_provider.dart';
import 'package:mind_bloom/providers/collection_provider.dart';
import 'package:mind_bloom/utils/constants.dart';
import 'package:mind_bloom/utils/error_handler.dart';
import 'package:mind_bloom/utils/batch_saver.dart';

class UserProvider extends ChangeNotifier {
  // Données utilisateur
  String? _userId;
  String _username = '';
  int _level = 1;
  int _experience = 0;
  int _coins = 100;
  int _gems = 10;
  int _lives = AppConstants.maxLives;
  int _maxLives = AppConstants.maxLives;
  DateTime? _lastLifeRefill;
  int _currentStreak = 0;
  int _bestStreak = 0;
  List<int> _completedLevels = [];
  final Map<int, int> _levelStars = {}; // levelId -> stars (0-3)

  // Référence au WorldProvider pour notifier les déverrouillages
  WorldProvider? _worldProvider;

  // Référence au GameProgressionProvider
  GameProgressionProvider? _gameProgressionProvider;

  // Référence au CollectionProvider pour les bonus
  CollectionProvider? _collectionProvider;

  // Suivi des achievements
  int _bestScore = 0;
  int _bestCombo = 0;
  int _totalScore = 0;
  int _perfectLevels = 0; // Niveaux avec 3 étoiles
  int _shareCount = 0;

  // Monde sélectionné par l'utilisateur
  int _selectedWorldId = 1;

  // Progression par monde (mondeId -> dernier niveau complété dans ce monde)
  final Map<int, int> _worldProgress = {};

  // Paramètres de jeu
  bool _animationsEnabled = true;
  bool _vibrationsEnabled = true;
  bool _autoHintsEnabled = false;
  bool _debugModeEnabled = false;
  bool _tutorialCompleted = false;

  // Inventaire boosters boutique
  int _boosterShuffle = 3;
  int _boosterHint = 3;
  int _boosterExtraMoves = 1;
  int _scoreMultiplierLevelsLeft = 0;

  // Cosmétiques
  String _avatarFrame = 'none'; // none | gold
  final Set<String> _unlockedAvatarFrames = {'none'};

  // Achievements réclamés
  final Set<String> _claimedAchievements = {};

  // Timer pour la régénération des vies (en secondes)
  // Ce minuteur compte le temps jusqu'à la prochaine régénération de vie
  Timer? _lifeTimer;
  int _timeUntilNextLife = 0; // en secondes

  // Getters
  String? get userId => _userId;
  String get username => _username;
  int get level => _level;
  int get experience => _experience;
  int get coins => _coins;
  int get gems => _gems;
  int get lives => _lives;
  int get maxLives {
    // 🔧 PRODUCTION: Maximum de vies plafonné à 5
    // Les bonus de collection sont désactivés pour maintenir l'équilibre du jeu
    return AppConstants.maxLives; // Toujours 5
  }

  DateTime? get lastLifeRefill => _lastLifeRefill;
  int get timeUntilNextLife => _timeUntilNextLife;
  int get currentStreak => _currentStreak;
  int get bestStreak => _bestStreak;
  List<int> get completedLevels => _completedLevels;
  int get levelsCompleted => _completedLevels.length;
  Map<int, int> get levelStars => _levelStars;

  // Getters pour les achievements
  int get bestScore => _bestScore;
  int get bestCombo => _bestCombo;
  int get totalScore => _totalScore;
  int get perfectLevels => _perfectLevels;
  int get shareCount => _shareCount;

  // Getters pour la sélection de monde
  int get selectedWorldId => _selectedWorldId;

  // Getters pour la progression des mondes
  Map<int, int> get worldProgress => _worldProgress;

  // Getters pour les paramètres
  bool get animationsEnabled => _animationsEnabled;
  bool get vibrationsEnabled => _vibrationsEnabled;
  bool get autoHintsEnabled => _autoHintsEnabled;
  bool get debugModeEnabled => _debugModeEnabled;
  bool get tutorialCompleted => _tutorialCompleted;

  // Boosters
  int get boosterShuffle => _boosterShuffle;
  int get boosterHint => _boosterHint;
  int get boosterExtraMoves => _boosterExtraMoves;
  int get scoreMultiplierLevelsLeft => _scoreMultiplierLevelsLeft;
  bool get hasActiveScoreMultiplier => _scoreMultiplierLevelsLeft > 0;

  // Cosmétiques
  String get avatarFrame => _avatarFrame;
  bool get hasGoldFrame => _avatarFrame == 'gold';
  Set<String> get unlockedAvatarFrames =>
      Set.unmodifiable(_unlockedAvatarFrames);

  Set<String> get claimedAchievements =>
      Set.unmodifiable(_claimedAchievements);
  bool isAchievementClaimed(String id) => _claimedAchievements.contains(id);

  // Méthode pour définir la référence au WorldProvider
  void setWorldProvider(WorldProvider worldProvider) {
    _worldProvider = worldProvider;
  }

  // Setter pour le GameProgressionProvider
  void setGameProgressionProvider(
      GameProgressionProvider gameProgressionProvider) {
    _gameProgressionProvider = gameProgressionProvider;
  }

  // Setter pour le CollectionProvider
  void setCollectionProvider(CollectionProvider collectionProvider) {
    _collectionProvider = collectionProvider;
  }

  // Initialiser l'utilisateur
  Future<void> initializeUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      _userId = prefs.getString('userId');
      _username = prefs.getString('username') ?? 'Joueur';
      _level = prefs.getInt('level') ?? 1;
      _experience = prefs.getInt('experience') ?? 0;
      _coins = prefs.getInt('coins') ?? 100;
      _gems = prefs.getInt('gems') ?? 10;
      _lives = prefs.getInt('lives') ?? 5;
      _maxLives = prefs.getInt('maxLives') ?? 5;

      final lastRefill = prefs.getString('lastLifeRefill');
      _lastLifeRefill = lastRefill != null ? DateTime.parse(lastRefill) : null;

      // Charger les paramètres
      _animationsEnabled = prefs.getBool('animationsEnabled') ?? true;
      _vibrationsEnabled = prefs.getBool('vibrationsEnabled') ?? true;
      _autoHintsEnabled = prefs.getBool('autoHintsEnabled') ?? false;
      _debugModeEnabled = prefs.getBool('debugModeEnabled') ?? false;
      _tutorialCompleted = prefs.getBool('tutorialCompleted') ?? false;

      // Boosters (starter pack si première install)
      _boosterShuffle = prefs.getInt('boosterShuffle') ?? 3;
      _boosterHint = prefs.getInt('boosterHint') ?? 3;
      _boosterExtraMoves = prefs.getInt('boosterExtraMoves') ?? 1;
      _scoreMultiplierLevelsLeft =
          prefs.getInt('scoreMultiplierLevelsLeft') ?? 0;

      // Cosmétiques
      _avatarFrame = prefs.getString('avatarFrame') ?? 'none';
      final frames = prefs.getStringList('unlockedAvatarFrames');
      if (frames != null) {
        _unlockedAvatarFrames
          ..clear()
          ..addAll(frames);
      }
      if (!_unlockedAvatarFrames.contains('none')) {
        _unlockedAvatarFrames.add('none');
      }

      final claimed = prefs.getStringList('claimedAchievements');
      if (claimed != null) {
        _claimedAchievements
          ..clear()
          ..addAll(claimed);
      }

      _currentStreak = prefs.getInt('currentStreak') ?? 0;
      _bestStreak = prefs.getInt('bestStreak') ?? 0;

      final completedLevelsString = prefs.getString('completedLevels');
      if (completedLevelsString != null) {
        _completedLevels = completedLevelsString
            .split(',')
            .where((s) => s.isNotEmpty)
            .map((s) => int.parse(s))
            .toList();
      }

      // Charger les étoiles des niveaux
      final levelStarsString = prefs.getString('levelStars');
      if (levelStarsString != null) {
        final pairs = levelStarsString.split(',');
        for (final pair in pairs) {
          if (pair.isNotEmpty) {
            final parts = pair.split(':');
            if (parts.length == 2) {
              _levelStars[int.parse(parts[0])] = int.parse(parts[1]);
            }
          }
        }
      }

      // Charger les données d'achievements
      _bestScore = prefs.getInt('bestScore') ?? 0;
      _bestCombo = prefs.getInt('bestCombo') ?? 0;
      _totalScore = prefs.getInt('totalScore') ?? 0;
      _perfectLevels = prefs.getInt('perfectLevels') ?? 0;
      _shareCount = prefs.getInt('shareCount') ?? 0;
      _selectedWorldId = prefs.getInt('selectedWorldId') ?? 1;

      // Charger la progression des mondes
      final worldProgressString = prefs.getString('worldProgress');
      if (kDebugMode) {
        debugPrint(
            '🌍 [UserProvider] Loading worldProgressString: $worldProgressString');
      }
      if (worldProgressString != null && worldProgressString.isNotEmpty) {
        final pairs = worldProgressString.split(',');
        for (final pair in pairs) {
          if (pair.isNotEmpty) {
            final parts = pair.split(':');
            if (parts.length == 2) {
              _worldProgress[int.parse(parts[0])] = int.parse(parts[1]);
            }
          }
        }
      }
      // World progress loaded successfully

      // Vérifier le remplissage des vies
      _checkLifeRefill();

      // Démarrer le timer de régénération
      _startLifeTimer();

      notifyListeners();
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace,
          context: 'UserProvider.initializeUser');
    }
  }

  // Sauvegarder les données utilisateur
  /// 🔧 OPTIMISÉ: Utilisation de BatchSaver pour éviter de bloquer l'UI
  void _saveUserData() {
    try {
      // Utiliser BatchSaver pour grouper les sauvegardes (toutes les 2 secondes)
      BatchSaver.queueChange('userId', _userId ?? '');
      BatchSaver.queueChange('username', _username);
      BatchSaver.queueChange('level', _level);
      BatchSaver.queueChange('experience', _experience);
      BatchSaver.queueChange('coins', _coins);
      BatchSaver.queueChange('gems', _gems);
      BatchSaver.queueChange('lives', _lives);
      BatchSaver.queueChange('maxLives', _maxLives);

      if (_lastLifeRefill != null) {
        BatchSaver.queueChange(
            'lastLifeRefill', _lastLifeRefill!.toIso8601String());
      }

      BatchSaver.queueChange('currentStreak', _currentStreak);
      BatchSaver.queueChange('bestStreak', _bestStreak);
      BatchSaver.queueChange('completedLevels', _completedLevels.join(','));

      final levelStarsString =
          _levelStars.entries.map((e) => '${e.key}:${e.value}').join(',');
      BatchSaver.queueChange('levelStars', levelStarsString);

      // Sauvegarder les données d'achievements
      BatchSaver.queueChange('bestScore', _bestScore);
      BatchSaver.queueChange('bestCombo', _bestCombo);
      BatchSaver.queueChange('totalScore', _totalScore);
      BatchSaver.queueChange('perfectLevels', _perfectLevels);
      BatchSaver.queueChange('shareCount', _shareCount);
      BatchSaver.queueChange('selectedWorldId', _selectedWorldId);

      // Sauvegarder la progression des mondes
      final worldProgressString =
          _worldProgress.entries.map((e) => '${e.key}:${e.value}').join(',');
      if (kDebugMode) {
        debugPrint(
            '🌍 [UserProvider] Saving worldProgressString: $worldProgressString');
      }
      BatchSaver.queueChange('worldProgress', worldProgressString);

      // Sauvegarder les paramètres
      BatchSaver.queueChange('animationsEnabled', _animationsEnabled);
      BatchSaver.queueChange('vibrationsEnabled', _vibrationsEnabled);
      BatchSaver.queueChange('autoHintsEnabled', _autoHintsEnabled);
      BatchSaver.queueChange('debugModeEnabled', _debugModeEnabled);
      BatchSaver.queueChange('tutorialCompleted', _tutorialCompleted);

      BatchSaver.queueChange('boosterShuffle', _boosterShuffle);
      BatchSaver.queueChange('boosterHint', _boosterHint);
      BatchSaver.queueChange('boosterExtraMoves', _boosterExtraMoves);
      BatchSaver.queueChange(
          'scoreMultiplierLevelsLeft', _scoreMultiplierLevelsLeft);
      BatchSaver.queueChange('avatarFrame', _avatarFrame);
      BatchSaver.queueChange(
          'unlockedAvatarFrames', _unlockedAvatarFrames.toList());
      BatchSaver.queueChange(
          'claimedAchievements', _claimedAchievements.toList());
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace,
          context: 'UserProvider._saveUserData');
    }
  }

  /// Sauvegarde immédiate des données critiques (à utiliser quand l'app se ferme)
  Future<void> saveUserDataImmediate() async {
    _saveUserData();
    await BatchSaver.flushNow();
  }

  // Mettre à jour le nom d'utilisateur
  Future<void> updateUsername(String newUsername) async {
    _username = newUsername;
    _saveUserData(); // 🔧 Plus besoin d'await avec BatchSaver
    notifyListeners();
  }

  // Ajouter de l'expérience
  Future<void> addExperience(int amount) async {
    _experience += amount;

    // Vérifier le passage de niveau
    final experienceNeeded = _level * 100;
    if (_experience >= experienceNeeded) {
      _level++;
      _experience -= experienceNeeded;
      // Récompenses de niveau
      _coins += _level * 10;
      _gems += 1;
    }

    _saveUserData();
    notifyListeners();
  }

  // Ajouter des pièces
  Future<void> addCoins(int amount) async {
    _coins += amount;
    BatchSaver.queueChange('coins', _coins);
    notifyListeners();
  }

  // Dépenser des pièces
  Future<bool> spendCoins(int amount) async {
    if (_coins >= amount) {
      _coins -= amount;
      BatchSaver.queueChange('coins', _coins);
      notifyListeners();
      return true;
    }
    return false;
  }

  // Ajouter des gemmes
  Future<void> addGems(int amount) async {
    _gems += amount;
    BatchSaver.queueChange('gems', _gems);
    notifyListeners();
  }

  // Dépenser des gemmes
  Future<bool> spendGems(int amount) async {
    if (_gems >= amount) {
      _gems -= amount;
      BatchSaver.queueChange('gems', _gems);
      notifyListeners();
      return true;
    }
    return false;
  }

  // Utiliser une vie
  Future<bool> useLife() async {
    if (_lives > 0) {
      _lives--;

      // Redémarrer le timer si c'est la première vie utilisée
      if (_lives == _maxLives - 1) {
        _lastLifeRefill = DateTime.now();
        _startLifeTimer();
      }

      BatchSaver.queueChange('lives', _lives);
      notifyListeners();
      return true;
    }
    return false;
  }

  // Réinitialiser la série de victoires (en cas d'échec)
  Future<void> resetStreak() async {
    _currentStreak = 0;
    _saveUserData();
    notifyListeners();
  }

  // Mettre à jour le meilleur combo
  Future<void> updateBestCombo(int combo) async {
    if (combo > _bestCombo) {
      _bestCombo = combo;
      _saveUserData();
      notifyListeners();
    }
  }

  // Incrémenter le compteur de partages
  Future<void> incrementShareCount() async {
    _shareCount++;
    _saveUserData();
    notifyListeners();
  }

  // Changer le monde sélectionné
  Future<void> setSelectedWorld(int worldId) async {
    _selectedWorldId = worldId;
    _saveUserData();
    notifyListeners();
  }

  // Obtenir la progression d'un monde spécifique
  int getWorldProgress(int worldId) {
    return _worldProgress[worldId] ?? 0;
  }

  /// ✅ UNIFIÉ: Mettre à jour la progression d'un monde (IDs GLOBAUX)
  Future<void> updateWorldProgress(int worldId, int levelId) async {
    // ✅ Avec les IDs globaux, stocker simplement le dernier niveau complété
    final currentProgress = _worldProgress[worldId] ?? 0;

    if (kDebugMode) {
      debugPrint(
          '🌍 [UserProvider] updateWorldProgress (UNIFIÉ): World $worldId, level $levelId (global ID)');
    }

    if (levelId > currentProgress) {
      _worldProgress[worldId] = levelId;
      _saveUserData();
      notifyListeners();

      if (kDebugMode) {
        debugPrint(
            '🌍 [UserProvider] World $worldId progress: $levelId (global ID). _worldProgress: $_worldProgress');
      }
    }
  }

  // Obtenir le dernier niveau complété dans un monde
  int getLastCompletedLevelInWorld(int worldId) {
    return _worldProgress[worldId] ?? 0;
  }

  // Vérifier si un monde a été commencé
  bool isWorldStarted(int worldId) {
    return _worldProgress.containsKey(worldId) && _worldProgress[worldId]! > 0;
  }

  // Obtenir le prochain niveau à jouer dans un monde
  int getNextLevelInWorld(int worldId) {
    final lastCompleted = _worldProgress[worldId] ?? 0;
    return lastCompleted + 1;
  }

  /// ✅ UNIFIÉ: Obtenir le pourcentage de progression d'un monde (IDs GLOBAUX)
  double getWorldProgressPercentage(int worldId) {
    if (_worldProvider == null) return 0.0;

    final world = _worldProvider!.getWorldById(worldId);
    if (world == null) return 0.0;

    // ✅ Compter les niveaux complétés dans ce monde en parcourant completedLevels
    int completedInWorld = 0;
    for (int levelId in _completedLevels) {
      if (world.containsLevel(levelId)) {
        completedInWorld++;
      }
    }

    final totalLevels = world.levelCount; // 10 niveaux par monde
    return (completedInWorld / totalLevels).clamp(0.0, 1.0);
  }

  /// ✅ UNIFIÉ: Obtenir le nombre de niveaux complétés dans un monde (IDs GLOBAUX)
  int getCompletedLevelsInWorld(int worldId) {
    if (_worldProvider == null) return 0;

    final world = _worldProvider!.getWorldById(worldId);
    if (world == null) return 0;

    // ✅ Compter directement depuis completedLevels avec IDs globaux
    int completedInWorld = 0;
    for (int levelId in _completedLevels) {
      if (world.containsLevel(levelId)) {
        completedInWorld++;
      }
    }

    return completedInWorld;
  }

  // Ajouter des vies (avec limitation à 5 vies maximum)
  Future<void> addLives(int amount) async {
    final newLives = _lives + amount;
    // 🔧 PRODUCTION: Plafonner strictement à 5 vies maximum
    _lives = newLives.clamp(0, AppConstants.maxLives);

    // Life purchase processed successfully

    _saveUserData();
    notifyListeners();
  }

  // Remplir les vies
  Future<void> refillLives() async {
    // 🔧 PRODUCTION: Remplir à 5 vies maximum
    _lives = AppConstants.maxLives;
    _lastLifeRefill = DateTime.now();
    _saveUserData();
    notifyListeners();
  }

  // Forcer la vérification des vies (à appeler quand l'app revient au premier plan)
  Future<void> checkLifeRegeneration() async {
    _checkLifeRefill();
    _updateTimeUntilNextLife();
    notifyListeners();
  }

  // Vérifier le remplissage automatique des vies
  void _checkLifeRefill() {
    if (_lastLifeRefill == null) {
      // Si c'est la première fois, initialiser la dernière régénération
      _lastLifeRefill = DateTime.now();
      _saveUserData();
      return;
    }

    if (_lives >= AppConstants.maxLives) return;

    final now = DateTime.now();
    final timeSinceLastRefill = now.difference(_lastLifeRefill!);
    const refillTimeSeconds = AppConstants.lifeRegenerationTime;

    // Calculer combien de vies peuvent être ajoutées
    final livesToAdd = timeSinceLastRefill.inSeconds ~/ refillTimeSeconds;

    if (livesToAdd > 0) {
      final oldLives = _lives;
      // 🔧 PRODUCTION: Plafonner à 5 vies maximum
      _lives = (_lives + livesToAdd).clamp(0, AppConstants.maxLives);

      // Mettre à jour la dernière régénération
      final actualLivesAdded = _lives - oldLives;
      if (actualLivesAdded > 0) {
        _lastLifeRefill = _lastLifeRefill!
            .add(Duration(seconds: actualLivesAdded * refillTimeSeconds));
        _saveUserData();

        // Debug pour voir la régénération
        if (kDebugMode) {
          debugPrint(
              '🔄 VIE AJOUTÉE: +$actualLivesAdded vie(s). Total: $_lives/$_maxLives');
        }
      }
    }
  }

  // Démarrer le timer de régénération des vies
  void _startLifeTimer() {
    _lifeTimer?.cancel();

    if (_lives < AppConstants.maxLives) {
      _updateTimeUntilNextLife();

      // 🔧 CORRECTION: Timer optimisé pour éviter la boucle infinie
      _lifeTimer = Timer.periodic(AppConstants.lifeTimerInterval, (timer) {
        if (_lives >= AppConstants.maxLives) {
          timer.cancel();
          _timeUntilNextLife = 0;
          notifyListeners();
          return;
        }

        // Sauvegarder l'état précédent
        final previousLives = _lives;
        final previousTime = _timeUntilNextLife;

        // Vérifier la régénération et mettre à jour le temps
        _checkLifeRefill();
        _updateTimeUntilNextLife();

        // Si le temps est écoulé, ajouter une vie
        if (_timeUntilNextLife <= 0 && _lives < _maxLives) {
          _addLifeFromTimer();
        }

        // Notifier seulement si quelque chose a vraiment changé
        if (_lives != previousLives ||
            (_timeUntilNextLife - previousTime).abs() >= 5) {
          notifyListeners();
        }
      });
    }
  }

  // Mettre à jour le temps restant jusqu'à la prochaine vie
  void _updateTimeUntilNextLife() {
    if (_lastLifeRefill == null || _lives >= AppConstants.maxLives) {
      _timeUntilNextLife = 0;
      return;
    }

    final now = DateTime.now();
    final timeSinceLastRefill = now.difference(_lastLifeRefill!);
    const refillTimeSeconds = AppConstants.lifeRegenerationTime;

    final elapsedSeconds = timeSinceLastRefill.inSeconds;

    // Calculer le temps restant pour la prochaine vie
    final remainingSeconds =
        refillTimeSeconds - (elapsedSeconds % refillTimeSeconds);
    _timeUntilNextLife = remainingSeconds.clamp(0, refillTimeSeconds);
  }

  // Ajouter une vie depuis le timer
  void _addLifeFromTimer() {
    if (_lives < AppConstants.maxLives) {
      _lives++;
      _lastLifeRefill = DateTime.now();
      _timeUntilNextLife = 0;
      _saveUserData();

      // Debug pour voir l'ajout de vie
      if (kDebugMode) {
        debugPrint(
            '🔄 VIE AJOUTÉE (Timer): +1 vie. Total: $_lives/${AppConstants.maxLives}');
      }

      // Si on a atteint le maximum, arrêter le timer
      if (_lives >= AppConstants.maxLives) {
        _stopLifeTimer();
      }
    }
  }

  // Arrêter le timer
  void _stopLifeTimer() {
    _lifeTimer?.cancel();
    _lifeTimer = null;
  }

  // Nettoyer les ressources
  @override
  void dispose() {
    _stopLifeTimer();
    super.dispose();
  }

  // Mettre à jour la série
  Future<void> updateStreak(bool won) async {
    if (won) {
      _currentStreak++;
      if (_currentStreak > _bestStreak) {
        _bestStreak = _currentStreak;
      }
    } else {
      _currentStreak = 0;
    }

    _saveUserData();
    notifyListeners();
  }

  // Compléter un niveau — retourne les pièces gagnées
  Future<int> completeLevel(int levelId, int stars, int score) async {
    final isFirstClear = !_completedLevels.contains(levelId);
    if (isFirstClear) {
      _completedLevels.add(levelId);
    }

    // Mettre à jour la série de victoires (unique source — ne pas rappeler updateStreak)
    _currentStreak++;
    if (_currentStreak > _bestStreak) {
      _bestStreak = _currentStreak;
    }

    // Mettre à jour les étoiles si meilleur score
    final currentStars = _levelStars[levelId] ?? 0;
    if (stars > currentStars) {
      _levelStars[levelId] = stars;
    }

    // Mettre à jour les achievements
    if (score > _bestScore) {
      _bestScore = score;
    }
    _totalScore += score;

    if (stars == 3) {
      _perfectLevels++;
    }

    // Consommer un niveau du booster multiplicateur de score
    if (_scoreMultiplierLevelsLeft > 0) {
      _scoreMultiplierLevelsLeft--;
    }

    // Système de récompenses amélioré et plus généreux
    int baseReward = 30 + (levelId * 5); // Augmenté significativement
    int starBonus = stars * 20; // Doublé pour encourager la perfection
    int scoreBonus = (score / 500).floor(); // Plus généreux

    // Bonus de série considérablement augmenté
    int streakBonus =
        _currentStreak > 0 ? (_currentStreak * 10).clamp(0, 100) : 0;

    // Bonus de niveau du joueur
    int levelBonus = _level * 5;

    // Bonus de difficulté augmenté
    int difficultyBonus = _calculateDifficultyBonus(levelId);

    // Bonus de première completion (très généreux)
    int firstTimeBonus = isFirstClear ? (levelId * 10) : 0;

    // Bonus de performance (nouveau)
    int performanceBonus = 0;
    if (stars == 3) {
      performanceBonus = levelId * 15; // Bonus important pour 3 étoiles
    } else if (stars == 2) {
      performanceBonus = levelId * 8;
    } else if (stars == 1) {
      performanceBonus = levelId * 3;
    }

    int totalReward = baseReward +
        starBonus +
        scoreBonus +
        streakBonus +
        levelBonus +
        difficultyBonus +
        firstTimeBonus +
        performanceBonus;

    // Appliquer le multiplicateur de pièces des plantes de collection
    if (_collectionProvider != null) {
      try {
        final bonuses = _collectionProvider!.getActiveBonuses();
        final coinMultiplier = bonuses[BonusType.coinMultiplier] ?? 1.0;
        totalReward = (totalReward * coinMultiplier).toInt();
      } catch (e) {
        // Si erreur, utiliser la valeur de base
      }
    }

    _coins += totalReward;
    int milestoneCoins = 0;

    // Récompenses spéciales améliorées (+40% gems)
    if (stars == 3) {
      _gems += 3; // 2 → 3 gemmes pour 3 étoiles (+50%)
      // Pas de bonus de vies pour éviter la confusion
    }

    if (stars >= 2) {
      _gems += 2; // 1 → 2 gemmes pour 2+ étoiles (+100%)
    }

    // Bonus de série généreux (+40%)
    if (_currentStreak >= 3) {
      _gems += 2; // 1 → 2 (+100%)
    }
    if (_currentStreak >= 5) {
      _gems += 3; // 2 → 3 (+50%)
      // Pas de bonus de vies pour éviter la confusion
    }
    if (_currentStreak >= 10) {
      _gems += 7; // 5 → 7 (+40%)
      // Pas de bonus de vies pour éviter la confusion
    }

    // Bonus de milestone de niveau (+bonus gems)
    if (levelId % 5 == 0) {
      _gems += (levelId ~/ 5) + 1; // +1 gem bonus supplémentaire
      milestoneCoins = levelId * 10;
      _coins += milestoneCoins;
    }

    if (levelId % 10 == 0) {
      _gems += 7; // 5 → 7 gros bonus pour les niveaux multiples de 10 (+40%)
      // Pas de bonus de vies pour éviter la confusion
    }

    // Ajouter de l'expérience pour la progression
    int experienceGain = (levelId * 2) + (stars * 10) + (score / 1000).floor();
    await addExperience(experienceGain);

    // ✅ UNIFIÉ: Mettre à jour la progression du monde (IDs GLOBAUX)
    if (_worldProvider != null) {
      // ✅ Avec les IDs globaux, trouver automatiquement le monde contenant ce niveau
      final world = WorldGenerator.getWorldByLevel(levelId);

      if (world != null) {
        if (kDebugMode) {
          debugPrint(
              '🌍 [UserProvider] completeLevel (UNIFIÉ): World ${world.id}, level $levelId (global ID)');
        }
        await updateWorldProgress(world.id, levelId);
      } else {
        if (kDebugMode) {
          debugPrint(
              '🌍 [UserProvider] completeLevel: World not found for level $levelId');
        }
      }
    }

    _saveUserData();

    // Notifier le WorldProvider du niveau complété pour mettre à jour les déverrouillages
    if (_worldProvider != null) {
      await _worldProvider!.onLevelCompleted(levelId, this);
    }

    // Synchroniser avec le GameProgressionProvider
    if (_gameProgressionProvider != null) {
      _gameProgressionProvider!.syncWithUserProvider();

      // Progression state verified successfully
    }

    notifyListeners();
    return totalReward + milestoneCoins;
  }

  // Calculer le bonus de difficulté
  int _calculateDifficultyBonus(int levelId) {
    if (levelId <= 5) return 10; // Bonus d'encouragement pour débutants
    if (levelId <= 10) return 20; // Niveaux faciles
    if (levelId <= 15) return 35; // Transition vers moyen
    if (levelId <= 20) return 50; // Niveaux moyens
    if (levelId <= 30) return 75; // Niveaux difficiles
    if (levelId <= 40) return 100; // Niveaux très difficiles
    return 150; // Niveaux experts - bonus maximum
  }

  // Vérifier si un niveau est débloqué - DÉLÈGUE AU GameProgressionProvider
  bool isLevelUnlocked(int levelId) {
    // Déléguer au GameProgressionProvider pour éviter la duplication de logique
    if (_gameProgressionProvider != null) {
      return _gameProgressionProvider!.isLevelUnlocked(levelId);
    }

    // Fallback : logique simplifiée si GameProgressionProvider n'est pas disponible
    if (levelId == 1) return true;
    return _completedLevels.contains(levelId - 1);
  }

  // Obtenir les étoiles d'un niveau
  int getLevelStars(int levelId) {
    return _levelStars[levelId] ?? 0;
  }

  // Marquer le tutoriel comme terminé
  Future<void> completeTutorial() async {
    _tutorialCompleted = true;
    _saveUserData();
    notifyListeners();
  }

  // Vérifier si le tutoriel est terminé
  Future<bool> isTutorialCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('tutorialCompleted') ?? false;
  }

  // Gestion des paramètres de jeu (méthodes supprimées - remplacées par les versions optimisées plus bas)

  // Méthodes publiques pour la sauvegarde/restauration
  Future<void> saveUserData() async {
    _saveUserData();
  }

  Future<void> loadUserData() async {
    await initializeUser();
  }

  // Réinitialiser les données utilisateur (pour les tests)
  Future<void> resetUserData() async {
    _level = 1;
    _experience = 0;
    _coins = 100;
    _gems = 10;
    _lives = 5;
    _maxLives = 5;
    _lastLifeRefill = null;
    _currentStreak = 0;
    _bestStreak = 0;
    _completedLevels.clear();
    _debugModeEnabled = false; // Désactiver le mode debug lors du reset
    _levelStars.clear();

    _saveUserData();
    notifyListeners();
  }

  // Méthode de débogage pour vérifier l'état des niveaux (commentée pour production)
  // void debugLevelStatus() {
  //   if (kDebugMode) {
  //     debugPrint('=== LEVEL STATUS DEBUG ===');
  //     debugPrint('Completed levels: $_completedLevels');
  //     debugPrint('Level stars: $_levelStars');

  //     // Vérifier les premiers 10 niveaux
  //     for (int i = 1; i <= 10; i++) {
  //       final isUnlocked = isLevelUnlocked(i);
  //       final stars = getLevelStars(i);
  //       debugPrint('Level $i: Unlocked=$isUnlocked, Stars=$stars');
  //     }
  //     debugPrint('========================');
  //   }
  // }

  // Méthode pour débloquer manuellement un niveau (commentée pour production)
  // Future<void> unlockLevel(int levelId) async {
  //   if (!_completedLevels.contains(levelId)) {
  //     _completedLevels.add(levelId);
  //     _saveUserData();
  //     notifyListeners();

  //     if (kDebugMode) {
  //       debugPrint('Level $levelId manually unlocked');
  //     }
  //   }
  // }

  // Méthodes de gestion des paramètres de jeu

  /// Active ou désactive les animations
  void setAnimationsEnabled(bool enabled) {
    _animationsEnabled = enabled;
    _saveUserData();
    notifyListeners();
  }

  /// Active ou désactive les vibrations
  void setVibrationsEnabled(bool enabled) {
    _vibrationsEnabled = enabled;
    _saveUserData();
    notifyListeners();
  }

  /// Active ou désactive les indices automatiques
  void setAutoHintsEnabled(bool enabled) {
    _autoHintsEnabled = enabled;
    _saveUserData();
    notifyListeners();
  }

  /// Marque le tutoriel comme terminé
  void setTutorialCompleted(bool completed) {
    _tutorialCompleted = completed;
    _saveUserData();
    notifyListeners();
  }

  // === BOOSTERS BOUTIQUE ===

  void addBoosterShuffle({int amount = 1}) {
    _boosterShuffle += amount;
    _saveUserData();
    notifyListeners();
  }

  void addBoosterHint({int amount = 1}) {
    _boosterHint += amount;
    _saveUserData();
    notifyListeners();
  }

  void addBoosterExtraMoves({int amount = 1}) {
    _boosterExtraMoves += amount;
    _saveUserData();
    notifyListeners();
  }

  void addScoreMultiplierLevels({int amount = 3}) {
    _scoreMultiplierLevelsLeft += amount;
    _saveUserData();
    notifyListeners();
  }

  bool useBoosterShuffle() {
    if (_boosterShuffle <= 0) return false;
    _boosterShuffle--;
    _saveUserData();
    notifyListeners();
    return true;
  }

  bool useBoosterHint() {
    if (_boosterHint <= 0) return false;
    _boosterHint--;
    _saveUserData();
    notifyListeners();
    return true;
  }

  bool useBoosterExtraMoves() {
    if (_boosterExtraMoves <= 0) return false;
    _boosterExtraMoves--;
    _saveUserData();
    notifyListeners();
    return true;
  }

  /// Consomme 1 niveau de multiplicateur de score (appelé après une partie)
  void consumeScoreMultiplierLevel() {
    if (_scoreMultiplierLevelsLeft <= 0) return;
    _scoreMultiplierLevelsLeft--;
    _saveUserData();
    notifyListeners();
  }

  // === COSMÉTIQUES ===

  void unlockGoldAvatarFrame({bool activate = true}) {
    _unlockedAvatarFrames.add('gold');
    if (activate) _avatarFrame = 'gold';
    _saveUserData();
    notifyListeners();
  }

  /// Réclame la récompense d'un achievement (une seule fois)
  Future<bool> claimAchievementReward(String id, int coins) async {
    if (_claimedAchievements.contains(id)) return false;
    _claimedAchievements.add(id);
    await addCoins(coins);
    _saveUserData();
    notifyListeners();
    return true;
  }

  void setAvatarFrame(String frameId) {
    if (!_unlockedAvatarFrames.contains(frameId)) return;
    _avatarFrame = frameId;
    _saveUserData();
    notifyListeners();
  }

  // === PROGRESSION BOUTIQUE ===

  /// Marque le premier niveau non complété comme passé (0★, sans récompenses)
  Future<int?> skipNextLevel() async {
    for (int id = 1; id <= AppConstants.maxLevels; id++) {
      if (!_completedLevels.contains(id)) {
        _completedLevels.add(id);
        _levelStars.putIfAbsent(id, () => 0);

        final world = WorldGenerator.getWorldByLevel(id);
        if (world != null) {
          await updateWorldProgress(world.id, id);
          await _worldProvider?.onLevelCompleted(id, this);
        }
        _gameProgressionProvider?.syncWithUserProvider();
        _saveUserData();
        notifyListeners();
        return id;
      }
    }
    return null;
  }

  /// Débloque tous les niveaux (marque 1..max-1 complétés pour ouvrir le 100)
  Future<void> unlockAllLevels() async {
    for (int id = 1; id < AppConstants.maxLevels; id++) {
      if (!_completedLevels.contains(id)) {
        _completedLevels.add(id);
        _levelStars.putIfAbsent(id, () => 0);
      }
    }
    for (final world in WorldGenerator.predefinedWorlds) {
      await updateWorldProgress(world.id, world.endLevel);
    }
    await _worldProvider?.onLevelCompleted(AppConstants.maxLevels - 1, this);
    _gameProgressionProvider?.syncWithUserProvider();
    _saveUserData();
    notifyListeners();
  }

  // 🚀 FONCTIONNALITÉS DEBUG (commentées pour la version de production)

  /// Active ou désactive le mode debug pour déverrouiller tous les niveaux
  // Future<void> toggleDebugMode() async {
  //   _debugModeEnabled = !_debugModeEnabled;
  //   final prefs = await SharedPreferences.getInstance();
  //   await prefs.setBool('debugModeEnabled', _debugModeEnabled);
  //   notifyListeners();

  //   if (kDebugMode) {
  //     debugPrint('Debug mode ${_debugModeEnabled ? "enabled" : "disabled"}');
  //   }
  // }
}
