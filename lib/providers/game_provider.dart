import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/tile.dart';
import '../models/level.dart';
import 'collection_provider.dart';
import 'user_provider.dart';
import '../utils/vibration_helper.dart';
import 'grid_engine.dart';

/// État d'une partie. Les règles vivent dans [GridEngine] ; ici on ne gère
/// que le rythme (animations), les coups, le score et la fin de partie.
class GameProvider extends ChangeNotifier {
  /// Durées calées sur les animations de GameBoard.
  static const Duration swapDuration = Duration(milliseconds: 180);
  static const Duration popDuration = Duration(milliseconds: 220);
  static const Duration fallDuration = Duration(milliseconds: 300);
  static const Duration idleHintDelay = Duration(seconds: 8);

  GameProvider({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;
  GridEngine? _engine;

  List<List<Tile?>> _grid = [];
  List<List<Tile?>> get grid => _grid;

  int _score = 0;
  int get score => _score;

  int _movesLeft = 0;
  int get movesLeft => _movesLeft;
  int get movesRemaining => _movesLeft;

  int _movesPlayed = 0;
  int get movesPlayed => _movesPlayed;

  Level? _currentLevel;
  Level? get currentLevel => _currentLevel;

  List<LevelObjective> _currentObjectives = [];
  List<LevelObjective> get currentObjectives => _currentObjectives;

  /// Verrou unique : vrai de l'échange jusqu'à la fin de la cascade.
  bool _isAnimating = false;
  bool get isAnimating => _isAnimating;

  Tile? _selectedTile;
  Tile? get selectedTile => _selectedTile;

  /// Jamais remis à zéro : deux parties ne partagent aucun identifiant.
  int _nextTileId = 0;

  /// Change à chaque nouvelle partie, pour qu'une cascade encore en attente
  /// ne touche pas la partie suivante.
  int _session = 0;
  bool _disposed = false;

  CollectionProvider? _collectionProvider;
  bool _shopScoreMultiplierActive = false;

  bool hasBlockerAt(int row, int col) =>
      _engine?.hasBlockerAt(row, col) ?? false;
  bool hasJellyAt(int row, int col) => _engine?.hasJellyAt(row, col) ?? false;

  /// Sons et effets, branchés par l'écran de jeu.
  void Function(WaveResult wave, int cascade)? onWave;
  VoidCallback? onInvalidSwap;
  VoidCallback? onAutoShuffle;

  // === DÉROULEMENT D'UN NIVEAU ===

  /// Démarre un niveau. Consomme une vie ; retourne faux s'il n'y en a plus.
  Future<bool> startLevel(Level level,
      {CollectionProvider? collectionProvider,
      UserProvider? userProvider}) async {
    if (userProvider != null) {
      final lifeUsed = await userProvider.useLife();
      if (!lifeUsed) return false;
    }
    _shopScoreMultiplierActive =
        userProvider?.hasActiveScoreMultiplier ?? false;
    _collectionProvider = collectionProvider;
    _setupLevel(level);
    return true;
  }

  /// Recommence le niveau en cours sans consommer de vie.
  void resetGame() {
    final level = _currentLevel;
    if (level != null) _setupLevel(level);
  }

  void _setupLevel(Level level) {
    _session++;
    _hintTimer?.cancel();
    _currentHint = null;
    _isPaused = false;
    _isAnimating = false;
    _selectedTile = null;
    _gameEndCallbackFired = false;

    _currentLevel = level;
    _score = 0;
    _movesPlayed = 0;
    _movesLeft = level.maxMoves;
    _applyCollectionBonuses();

    // Le moteur partage ces objectifs et les fait avancer lui-même.
    _currentObjectives = Level.consolidateObjectives(level.objectives)
        .map((o) => o.copyWith(current: 0))
        .toList();
    _engine = GridEngine(
      gridSize: level.gridSize,
      blockers: level.blockers,
      jelly: level.jelly,
      objectives: _currentObjectives,
      nextId: () => _nextTileId++,
      random: _random,
    )..generateInitialGrid(_currentObjectives);
    _syncGrid();
    _scheduleIdleHint();
    notifyListeners();
  }

  void _syncGrid() => _grid = _engine!.grid;

  // === JOUER ===

  bool get canPlay =>
      !_isAnimating && !_isPaused && _movesLeft > 0 && !isLevelCompleted();

  /// Toucher une tuile : la sélectionner, ou l'échanger avec sa voisine.
  void selectTile(Tile tile, {BuildContext? context}) {
    if (!canPlay) return;
    final selected = _selectedTile;
    if (selected != null && _engine!.areAdjacent(selected, tile)) {
      trySwap(selected, tile, context: context);
      return;
    }
    _selectedTile = selected == tile ? null : tile;
    if (context != null) VibrationHelper.selectTile(context);
    notifyListeners();
  }

  /// Glisser une tuile d'une case vers le haut, le bas ou les côtés.
  void swipeTile(Tile tile, int dRow, int dCol, {BuildContext? context}) {
    if (!canPlay) return;
    final other = _engine!.at(tile.row + dRow, tile.col + dCol);
    if (other != null) trySwap(tile, other, context: context);
  }

  /// Échange deux tuiles voisines et joue toute la réaction en chaîne.
  Future<void> trySwap(Tile a, Tile b, {BuildContext? context}) async {
    if (!canPlay || !_engine!.areAdjacent(a, b)) return;
    final session = _session;
    final valid = _engine!.isValidSwap(a, b);

    _isAnimating = true;
    _selectedTile = null;
    _hintTimer?.cancel();
    _currentHint = null;
    _engine!.swapTiles(a, b);
    _syncGrid();
    notifyListeners();
    if (!await _wait(swapDuration, session)) return;

    if (!valid) {
      _engine!.swapTiles(a, b);
      _syncGrid();
      onInvalidSwap?.call();
      notifyListeners();
      if (!await _wait(swapDuration, session)) return;
      _isAnimating = false;
      _scheduleIdleHint();
      notifyListeners();
      return;
    }

    _movesLeft--;
    _movesPlayed++;

    for (int cascade = 1; cascade <= GridEngine.maxCascades; cascade++) {
      final wave = _engine!.resolveWave(
        cascade: cascade,
        swapA: cascade == 1 ? a : null,
        swapB: cascade == 1 ? b : null,
      );
      if (wave == null) break;

      _addScore(wave.score);
      _syncGrid();
      onWave?.call(wave, cascade);
      if (context != null && context.mounted) {
        VibrationHelper.tileMatch(context, matchSize: wave.clearedTiles);
      }
      notifyListeners();
      if (!await _wait(popDuration, session)) return;

      _engine!
        ..applyGravity()
        ..refillEmptyCells();
      _syncGrid();
      notifyListeners();
      if (!await _wait(fallDuration, session)) return;
    }

    if (!isGameOver() && _engine!.ensurePlayable()) {
      _syncGrid();
      onAutoShuffle?.call();
    }
    _isAnimating = false;
    _scheduleIdleHint();
    notifyListeners();
    _checkGameEnd();
  }

  /// Faux si la partie a changé entre-temps : il faut alors s'arrêter.
  Future<bool> _wait(Duration duration, int session) async {
    await Future<void>.delayed(duration);
    return !_disposed && session == _session;
  }

  void _addScore(int base) {
    _score += _applyScoreMultiplier(base);
    for (final o in _currentObjectives) {
      if (o.type == LevelObjectiveType.reachScore) o.current = _score;
    }
  }

  // === FIN DE PARTIE ===

  void Function(bool won, int stars, int score, int movesUsed)?
      _gameEndCallback;
  bool _gameEndCallbackFired = false;

  bool isLevelCompleted() =>
      _currentObjectives.isNotEmpty &&
      _currentObjectives.every((o) => o.isCompleted);

  bool isGameOver() => _movesLeft <= 0 || isLevelCompleted();

  int calculateStars() =>
      _currentLevel?.calculateStars(_movesPlayed, _currentObjectives) ?? 0;

  void _checkGameEnd() {
    if (_currentLevel == null || _gameEndCallback == null) return;
    if (_gameEndCallbackFired || !isGameOver()) return;
    _gameEndCallbackFired = true;
    _hintTimer?.cancel();
    _gameEndCallback!(
        isLevelCompleted(), calculateStars(), _score, _movesPlayed);
  }

  /// Progrès global des objectifs (0 à 1).
  double getOverallProgress() {
    if (_currentObjectives.isEmpty) return 0;
    final total = _currentObjectives.fold<double>(
        0, (sum, o) => sum + o.progress.clamp(0.0, 1.0));
    return total / _currentObjectives.length;
  }

  // === AIDES ===

  /// Mélange le plateau en gardant les bonus ; il reste toujours un coup.
  void shuffleBoard() {
    if (!canPlay) return;
    _selectedTile = null;
    _currentHint = null;
    _engine!.shuffleToPlayable();
    _syncGrid();
    _scheduleIdleHint();
    notifyListeners();
  }

  @visibleForTesting
  List<Tile>? findSwapForTest() => _engine?.findValidSwap();

  bool hasValidMoves() => !_isAnimating && _engine?.findValidSwap() != null;

  List<Tile>? _currentHint;
  List<Tile>? get currentHint => _currentHint;
  Timer? _hintTimer;

  /// Bonus « indice » : montre le meilleur coup pour les objectifs.
  void showHint() => _displayHint(_engine?.findBestSwap());

  /// Après un moment d'hésitation, un coup possible s'illumine tout seul.
  void _scheduleIdleHint() {
    _hintTimer?.cancel();
    if (_currentLevel == null || isGameOver()) return;
    _hintTimer = Timer(idleHintDelay, () {
      if (canPlay) _displayHint(_engine?.findValidSwap());
    });
  }

  void _displayHint(List<Tile>? hint) {
    _hintTimer?.cancel();
    _currentHint = hint;
    notifyListeners();
    _hintTimer = Timer(const Duration(seconds: 3), () {
      _currentHint = null;
      notifyListeners();
      _scheduleIdleHint();
    });
  }

  bool _isPaused = false;
  bool get isPaused => _isPaused;

  void togglePause() {
    _isPaused = !_isPaused;
    notifyListeners();
  }

  Object? _screen;

  /// L'écran de jeu actif se déclare ici ; il reçoit la fin de partie, les
  /// sons et les effets.
  void attachScreen(
    Object screen, {
    required void Function(bool won, int stars, int score, int movesUsed)
        onGameEnd,
    void Function(WaveResult wave, int cascade)? onWave,
    VoidCallback? onInvalidSwap,
    VoidCallback? onAutoShuffle,
  }) {
    _screen = screen;
    _gameEndCallback = onGameEnd;
    this.onWave = onWave;
    this.onInvalidSwap = onInvalidSwap;
    this.onAutoShuffle = onAutoShuffle;
  }

  /// Quand un écran en remplace un autre, l'ancien est détruit après
  /// l'arrivée du nouveau : il ne doit alors rien arrêter.
  void detachScreen(Object screen) {
    if (_screen != screen) return;
    _screen = null;
    _session++;
    _hintTimer?.cancel();
    _currentHint = null;
    _isAnimating = false;
    _gameEndCallback = null;
    onWave = null;
    onInvalidSwap = null;
    onAutoShuffle = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _hintTimer?.cancel();
    super.dispose();
  }

  // === MÉTHODES POUR LES COLLECTIONS ===

  /// Appliquer les bonus des collections au début du niveau
  void _applyCollectionBonuses() {
    if (_collectionProvider == null) return;

    final bonuses = _collectionProvider!.getActiveBonuses();

    // Bonus de mouvements supplémentaires
    if (bonuses.containsKey(BonusType.extraMoves)) {
      _movesLeft = _movesLeft + bonuses[BonusType.extraMoves]!.toInt();
      // Les extra moves peuvent dépasser maxMoves - c'est le but des bonus !
    }
  }

  /// Appliquer le multiplicateur de score (collections + shop)
  int _applyScoreMultiplier(int baseScore) {
    double multiplier = 1.0;

    if (_collectionProvider != null) {
      final bonuses = _collectionProvider!.getActiveBonuses();
      if (bonuses.containsKey(BonusType.scoreMultiplier)) {
        multiplier *= bonuses[BonusType.scoreMultiplier]!;
      }
    }

    if (_shopScoreMultiplierActive) {
      multiplier *= 2.0;
    }

    return (baseScore * multiplier).toInt();
  }

  /// Ajoute des coups (booster mid-partie)
  void addMoves(int count) {
    if (count <= 0 || _currentLevel == null) return;
    _movesLeft += count;
    // La partie peut continuer : la fin devra être signalée à nouveau.
    _gameEndCallbackFired = false;
    notifyListeners();
  }

  /// Mettre à jour la progression des collections
  void updateCollectionProgress({
    int? matches,
    int? perfectLevel,
    bool levelWon = false,
  }) {
    if (_collectionProvider == null) return;

    _collectionProvider!.updateProgress(
      score: _score,
      levelsCompleted: levelWon ? 1 : (perfectLevel != null ? 1 : 0),
      matches: matches,
      perfectLevels: perfectLevel,
    );
  }

  /// Obtenir le multiplicateur de pièces des collections
  double getCoinMultiplier() {
    if (_collectionProvider == null) return 1.0;

    final bonuses = _collectionProvider!.getActiveBonuses();
    return bonuses[BonusType.coinMultiplier] ?? 1.0;
  }

  /// Obtenir les vies supplémentaires des collections
  int getExtraLives() {
    if (_collectionProvider == null) return 0;

    final bonuses = _collectionProvider!.getActiveBonuses();
    return bonuses[BonusType.extraLives]?.toInt() ?? 0;
  }
}
