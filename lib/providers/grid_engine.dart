import 'dart:math' as math;
import '../models/level.dart';
import '../models/special_combination.dart';
import '../models/tile.dart';

/// Résultat d'une vague (une explosion, avant la chute des tuiles).
class WaveResult {
  final int score;
  final int clearedTiles;
  final int biggestMatch;
  final bool spawnedPowerUp;
  final bool usedPowerUp;

  const WaveResult({
    required this.score,
    required this.clearedTiles,
    required this.biggestMatch,
    required this.spawnedPowerUp,
    required this.usedPowerUp,
  });
}

/// Toute la règle du jeu, sans interface ni délai : l'application et
/// l'outil d'équilibrage (tool/balance_levels.dart) partagent ce code.
class GridEngine {
  /// Au-delà, on arrête la réaction en chaîne (garde-fou).
  static const int maxCascades = 30;

  List<List<Tile?>> _grid = [];
  final List<List<bool>> _blockers;
  final List<List<bool>> _jelly;
  List<LevelObjective> _currentObjectives = [];

  late final int Function() _nextId;
  int _autoId = 0;
  final math.Random _random;
  final int _gridSize;

  List<List<Tile?>> get grid => _grid.map((r) => r.toList()).toList();
  List<List<bool>> get blockers => _blockers.map((r) => r.toList()).toList();
  List<List<bool>> get jelly => _jelly.map((r) => r.toList()).toList();
  int get size => _gridSize;

  GridEngine({
    required int gridSize,
    required List<List<bool>> blockers,
    required List<List<bool>> jelly,
    List<LevelObjective> objectives = const [],
    int Function()? nextId,
    math.Random? random,
  })  : _gridSize = gridSize,
        _blockers = blockers.isNotEmpty ? blockers.map((r) => List<bool>.from(r)).toList() : List.generate(gridSize, (_) => List<bool>.filled(gridSize, false)),
        _jelly = jelly.isNotEmpty ? jelly.map((r) => List<bool>.from(r)).toList() : List.generate(gridSize, (_) => List<bool>.filled(gridSize, false)),
        _currentObjectives = List.from(objectives),
        _random = random ?? math.Random() {
    // Des identifiants tous égaux rendraient les tuiles « identiques ».
    _nextId = nextId ?? (() => _autoId++);
  }

  Tile? at(int row, int col) => (row >= 0 && row < _gridSize && col >= 0 && col < _gridSize) ? _grid[row][col] : null;

  bool hasBlockerAt(int row, int col) {
    return (row >= 0 && col >= 0 && row < _blockers.length && col < _blockers[row].length) ? _blockers[row][col] : false;
  }

  bool hasJellyAt(int row, int col) {
    return (row >= 0 && col >= 0 && row < _jelly.length && col < _jelly[row].length) ? _jelly[row][col] : false;
  }

  void generateInitialGrid(List<LevelObjective> objectives) {
    _currentObjectives = List.from(objectives);
    _grid = List.generate(_gridSize, (row) => List.filled(_gridSize, null));
    final distribution = _calculateTileDistribution(_gridSize * _gridSize);
    for (int row = 0; row < _gridSize; row++) {
      for (int col = 0; col < _gridSize; col++) {
        _grid[row][col] = _createSafeTileWithDistribution(row, col, distribution);
      }
    }
    ensurePlayable();
  }

  /// Couleurs en jeu : celles des objectifs, complétées jusqu'à
  /// [_colorsInPlay]. Trop de couleurs = aucun coup ; trop peu = le plateau
  /// se vide tout seul.
  static const int _colorsInPlay = 6;

  /// Poids de chaque couleur. Celles des objectifs tombent un peu plus
  /// souvent, sans jamais envahir le plateau.
  Map<TileType, int> _calculateTileDistribution(int totalTiles) {
    final wanted = <TileType>{
      for (final o in _currentObjectives)
        if (o.type == LevelObjectiveType.collectTiles && o.tileType != null)
          o.tileType!,
    };
    final colors = wanted.toList();
    for (final type in TileType.values) {
      if (colors.length >= _colorsInPlay) break;
      if (!wanted.contains(type)) colors.add(type);
    }
    return {for (final t in colors) t: wanted.contains(t) ? 5 : 4};
  }

  Tile _createSafeTileWithDistribution(int row, int col, Map<TileType, int> distribution) {
    final availableTypes = <TileType>[];
    for (final entry in distribution.entries) {
      for (int i = 0; i < entry.value; i++) {
        availableTypes.add(entry.key);
      }
    }
    availableTypes.shuffle(_random);
    while (availableTypes.isNotEmpty) {
      final type = availableTypes.removeAt(0);
      final newTile = Tile(id: _nextId(), type: type, row: row, col: col);
      if (_wouldCreateMatch(type, row, col)) continue;
      return newTile;
    }
    return _createSafeTile(row, col);
  }

  bool _wouldCreateMatch(TileType type, int row, int col) {
    if (col >= 2 && _grid[row][col - 1] != null && _grid[row][col - 2] != null && _grid[row][col - 1]!.type == type && _grid[row][col - 2]!.type == type) return true;
    if (row >= 2 && _grid[row - 1][col] != null && _grid[row - 2][col] != null && _grid[row - 1][col]!.type == type && _grid[row - 2][col]!.type == type) return true;
    return false;
  }

  Tile _createSafeTile(int row, int col) {
    while (true) {
      final type = TileType.values[_random.nextInt(TileType.values.length)];
      final newTile = Tile(id: _nextId(), type: type, row: row, col: col);
      if (col >= 2 && _grid[row][col - 1] != null && _grid[row][col - 2] != null && _grid[row][col - 1]!.type == type && _grid[row][col - 2]!.type == type) continue;
      if (row >= 2 && _grid[row - 1][col] != null && _grid[row - 2][col] != null && _grid[row - 1][col]!.type == type && _grid[row - 2][col]!.type == type) continue;
      return newTile;
    }
  }

  // === B. Match detection ===

  /// Alignements de 3 et plus. Deux alignements de même couleur qui se
  /// croisent (L, T, +) ne forment qu'un seul match.
  List<Set<Tile>> findMatches() {
    if (_grid.isEmpty) return [];
    final matches = <Set<Tile>>[];

    void addRun(Set<Tile> run) {
      final crossing = matches.where((m) => m.any(run.contains)).toList();
      for (final m in crossing) {
        run.addAll(m);
        matches.remove(m);
      }
      matches.add(run);
    }

    void scan(Tile? Function(int line, int i) cell) {
      for (int line = 0; line < _gridSize; line++) {
        int start = 0;
        for (int i = 1; i <= _gridSize; i++) {
          final first = cell(line, start);
          final current = i < _gridSize ? cell(line, i) : null;
          if (first != null && current != null && current.type == first.type) {
            continue;
          }
          if (first != null && i - start >= 3) {
            addRun({for (int k = start; k < i; k++) cell(line, k)!});
          }
          start = i;
        }
      }
    }

    scan((r, c) => _grid[r][c]);
    scan((c, r) => _grid[r][c]);
    return matches;
  }

  bool hasMatches() => findMatches().isNotEmpty;

  /// La tuile en (row, col) fait-elle partie d'un alignement ?
  bool _matchesAt(int row, int col) {
    final type = _grid[row][col]?.type;
    if (type == null) return false;
    int run(int dr, int dc) {
      int n = 0;
      int r = row + dr, c = col + dc;
      while (r >= 0 && c >= 0 && r < _gridSize && c < _gridSize && _grid[r][c]?.type == type) {
        n++;
        r += dr;
        c += dc;
      }
      return n;
    }

    return run(0, -1) + run(0, 1) >= 2 || run(-1, 0) + run(1, 0) >= 2;
  }

  bool areAdjacent(Tile a, Tile b) =>
      (a.row == b.row && (a.col - b.col).abs() == 1) ||
      (a.col == b.col && (a.row - b.row).abs() == 1);

  void swapTiles(Tile a, Tile b) {
    final tempRow = a.row;
    final tempCol = a.col;
    a.row = b.row;
    a.col = b.col;
    b.row = tempRow;
    b.col = tempCol;
    _grid[a.row][a.col] = a;
    _grid[b.row][b.col] = b;
  }

  /// Tous les échanges jouables (alignement ou bonus activé).
  List<List<Tile>> allValidSwaps({bool firstOnly = false}) {
    final swaps = <List<Tile>>[];
    if (_grid.isEmpty || _grid.length < _gridSize) return swaps;
    for (int r = 0; r < _gridSize; r++) {
      for (int c = 0; c < _gridSize; c++) {
        final tile = _grid[r][c];
        if (tile == null) continue;
        for (final other in [at(r + 1, c), at(r, c + 1)]) {
          if (other == null) continue;
          if (isValidSwap(tile, other)) {
            swaps.add([tile, other]);
            if (firstOnly) return swaps;
          }
        }
      }
    }
    return swaps;
  }

  bool isValidSwap(Tile a, Tile b) {
    if (!areAdjacent(a, b)) return false;
    if (a.hasPowerUp || b.hasPowerUp) return true;
    if (a.type == b.type) return false;
    swapTiles(a, b);
    final ok = _matchesAt(a.row, a.col) || _matchesAt(b.row, b.col);
    swapTiles(a, b);
    return ok;
  }

  List<Tile>? findValidSwap() {
    final swaps = allValidSwaps(firstOnly: true);
    return swaps.isEmpty ? null : swaps.first;
  }

  /// Meilleur indice : l'échange qui fait le plus avancer les objectifs.
  List<Tile>? findBestSwap() {
    List<Tile>? best;
    int bestValue = -1;
    for (final swap in allValidSwaps()) {
      final value = swapValue(swap[0], swap[1]);
      if (value > bestValue) {
        bestValue = value;
        best = swap;
      }
    }
    return best;
  }

  /// Intérêt d'un échange : tuiles utiles, gelée, ronces et bonus créés.
  int swapValue(Tile a, Tile b) {
    final wanted = {
      for (final o in _currentObjectives)
        if (o.type == LevelObjectiveType.collectTiles && !o.isCompleted) o.tileType,
    };
    swapTiles(a, b);
    final plan = _planWave(swapA: a, swapB: b);
    int value = 0;
    for (final t in plan.cleared) {
      value += 1;
      if (wanted.contains(t.type)) value += 3;
      if (hasJellyAt(t.row, t.col)) value += 3;
      for (final (r, c) in _cellAndNeighbours(t)) {
        if (hasBlockerAt(r, c)) value += 2;
      }
    }
    value += plan.spawns.length * 6;
    swapTiles(a, b);
    return value;
  }

  // === C. Power-ups ===

  PowerUpType? powerUpToSpawn(Set<Tile> match) {
    final naturalTiles = match.where((t) => !t.hasPowerUp).length;
    if (naturalTiles < 4 && match.length < 4) return null;
    final rows = match.map((t) => t.row).toSet();
    final cols = match.map((t) => t.col).toSet();
    // Cinq tuiles sur une même ligne, même au sein d'un T, valent l'étoile.
    final longLine = rows.any((r) => match.where((t) => t.row == r).length >= 5) ||
        cols.any((c) => match.where((t) => t.col == c).length >= 5);
    final isShape = rows.length > 1 && cols.length > 1;
    if (longLine) return PowerUpType.colorBomb;
    if (match.length >= 5 && isShape) return PowerUpType.crossBomb;
    if (match.length >= 4 && rows.length == 1) return PowerUpType.lineHorizontal;
    if (match.length >= 4 && cols.length == 1) return PowerUpType.lineVertical;
    if (match.length >= 4 && isShape) return PowerUpType.crossBomb;
    return null;
  }

  Tile pickAnchor(Set<Tile> match) {
    final sorted = match.toList()
      ..sort((a, b) {
        final byRow = a.row.compareTo(b.row);
        return byRow != 0 ? byRow : a.col.compareTo(b.col);
      });
    return sorted[sorted.length ~/ 2];
  }

  Set<Tile> expandWithPowerUps(Set<Tile> seed, {Tile? colorBombPartner}) {
    final result = Set<Tile>.from(seed);
    final queue = List<Tile>.from(seed.where((t) => t.hasPowerUp));
    final processed = <int>{};
    while (queue.isNotEmpty) {
      final special = queue.removeAt(0);
      if (processed.contains(special.id)) continue;
      processed.add(special.id);
      final affected = getPowerUpAffectedTiles(special, partner: colorBombPartner);
      for (final t in affected) {
        if (result.add(t) && t.hasPowerUp && !processed.contains(t.id)) {
          queue.add(t);
        }
      }
    }
    return result;
  }

  List<Tile> getPowerUpAffectedTiles(Tile special, {Tile? partner}) {
    if (_grid.isEmpty || _grid.length < _gridSize) return [];
    final tiles = <Tile>[];
    if (special.powerUp == null) return tiles;
    switch (special.powerUp!) {
      case PowerUpType.lineHorizontal:
        for (int c = 0; c < _gridSize; c++) {
          final t = _grid[special.row][c];
          if (t != null) tiles.add(t);
        }
        break;
      case PowerUpType.lineVertical:
        for (int r = 0; r < _gridSize; r++) {
          final t = _grid[r][special.col];
          if (t != null) tiles.add(t);
        }
        break;
      case PowerUpType.crossBomb:
        // Set<Tile> pour dédupliquer l'ancre comptée en ligne ET colonne
        final seen = <int>{};
        for (int c = 0; c < _gridSize; c++) {
          final t = _grid[special.row][c];
          if (t != null && seen.add(t.id)) tiles.add(t);
        }
        for (int r = 0; r < _gridSize; r++) {
          final t = _grid[r][special.col];
          if (t != null && seen.add(t.id)) tiles.add(t);
        }
        break;
      case PowerUpType.colorBomb:
        if (partner != null && partner.id != special.id && partner.powerUp == PowerUpType.colorBomb) {
          // Deux étoiles échangées : tout le plateau éclate.
          for (final row in _grid) {
            tiles.addAll(row.whereType<Tile>());
          }
          break;
        }
        final targetType = partner?.type ?? special.type;
        for (int r = 0; r < _gridSize; r++) {
          for (int c = 0; c < _gridSize; c++) {
            final t = _grid[r][c];
            if (t != null && t.type == targetType) tiles.add(t);
          }
        }
        break;
    }
    return tiles;
  }

  void clearTileSet(Set<Tile> tiles, {PowerUpType? spawnPowerUp, Tile? anchor}) {
    final spawnRow = anchor?.row;
    final spawnCol = anchor?.col;
    final spawnType = anchor?.type;
    for (final tile in tiles) {
      clearOverlaysAt(tile.row, tile.col);
      _grid[tile.row][tile.col] = null;
    }
    if (spawnPowerUp != null && spawnRow != null && spawnCol != null && spawnType != null) {
      _grid[spawnRow][spawnCol] = Tile.special(
        id: _nextId(),
        type: spawnType,
        row: spawnRow,
        col: spawnCol,
        powerUp: spawnPowerUp,
      );
    }
  }

  /// Prépare une vague : ce qui éclate, ce qui apparaît et le score brut.
  ({Set<Tile> cleared, List<(Tile, PowerUpType)> spawns, int score, int biggest}) _planWave({
    Tile? swapA,
    Tile? swapB,
  }) {
    final cleared = <Tile>{};
    final spawns = <(Tile, PowerUpType)>[];
    int score = 0;
    int biggest = 0;

    for (final match in findMatches()) {
      final spawn = powerUpToSpawn(match);
      if (spawn != null) {
        // Le bonus apparaît là où le joueur a joué.
        final anchor = swapA != null && match.contains(swapA)
            ? swapA
            : swapB != null && match.contains(swapB)
                ? swapB
                : pickAnchor(match);
        spawns.add((anchor, spawn));
      }
      final expanded = expandWithPowerUps(match);
      final fresh = expanded.difference(cleared).length;
      cleared.addAll(expanded);
      biggest = math.max(biggest, match.length);

      final sizeFactor = switch (match.length) { >= 7 => 5, 6 => 4, 5 => 3, 4 => 2, _ => 1 };
      score += fresh * 15 * sizeFactor + specialShapeBonus(match) + (spawn != null ? 80 : 0);
    }

    // Un bonus échangé s'active toujours, alignement ou non.
    if (swapA != null && swapB != null && (swapA.hasPowerUp || swapB.hasPowerUp)) {
      final seed = <Tile>{swapA, swapB};
      if (swapA.hasPowerUp) seed.addAll(getPowerUpAffectedTiles(swapA, partner: swapB));
      if (swapB.hasPowerUp) seed.addAll(getPowerUpAffectedTiles(swapB, partner: swapA));
      final expanded = expandWithPowerUps(seed.difference({swapA, swapB}))..addAll({swapA, swapB});
      score += expanded.difference(cleared).length * 20;
      cleared.addAll(expanded);
    }

    return (cleared: cleared, spawns: spawns, score: score, biggest: biggest);
  }

  /// Fait éclater une vague et met les objectifs de collecte, de gelée et de
  /// ronces à jour. Retourne null s'il n'y a rien à faire éclater.
  /// [cascade] commence à 1 ; les tuiles échangées ne comptent qu'alors.
  WaveResult? resolveWave({required int cascade, Tile? swapA, Tile? swapB}) {
    final plan = _planWave(swapA: swapA, swapB: swapB);
    if (plan.cleared.isEmpty) return null;

    for (final tile in plan.cleared) {
      _advance(LevelObjectiveType.collectTiles, tile.type);
      if (hasJellyAt(tile.row, tile.col)) _advance(LevelObjectiveType.clearJelly);
      // Une ronce cède aussi quand une tuile voisine éclate.
      for (final (r, c) in _cellAndNeighbours(tile)) {
        if (!hasBlockerAt(r, c)) continue;
        _blockers[r][c] = false;
        _advance(LevelObjectiveType.clearBlockers);
      }
    }
    final usedPowerUp = plan.cleared.any((t) => t.hasPowerUp);
    clearTileSet(plan.cleared);
    for (final (anchor, powerUp) in plan.spawns) {
      _grid[anchor.row][anchor.col] = Tile.special(
        id: _nextId(),
        type: anchor.type,
        row: anchor.row,
        col: anchor.col,
        powerUp: powerUp,
      );
    }

    return WaveResult(
      score: plan.score * math.min(cascade, 5),
      clearedTiles: plan.cleared.length,
      biggestMatch: plan.biggest,
      spawnedPowerUp: plan.spawns.isNotEmpty,
      usedPowerUp: usedPowerUp,
    );
  }

  List<(int, int)> _cellAndNeighbours(Tile t) => [
        (t.row, t.col),
        (t.row - 1, t.col),
        (t.row + 1, t.col),
        (t.row, t.col - 1),
        (t.row, t.col + 1),
      ];

  void _advance(LevelObjectiveType type, [TileType? tileType]) {
    for (final o in _currentObjectives) {
      if (o.type == type && o.tileType == tileType && o.current < o.target) {
        o.current++;
      }
    }
  }

  int specialShapeBonus(Set<Tile> match) {
    if (match.length < 4) return 0;
    if (match.length >= 5) return 150;
    final rows = match.map((t) => t.row).toSet();
    final cols = match.map((t) => t.col).toSet();
    if (rows.length > 1 && cols.length > 1) return 100;
    return 50;
  }

  // === D. Physique ===

  void applyGravity() {
    for (int c = 0; c < _gridSize; c++) {
      int write = _gridSize - 1;
      for (int r = _gridSize - 1; r >= 0; r--) {
        final tile = _grid[r][c];
        if (tile == null) continue;
        _grid[r][c] = null;
        _grid[write][c] = tile..row = write;
        write--;
      }
    }
  }

  void refillEmptyCells() {
    final distribution = _calculateTileDistribution(_gridSize * _gridSize);
    for (int r = 0; r < _gridSize; r++) {
      for (int c = 0; c < _gridSize; c++) {
        if (_grid[r][c] == null) {
          _grid[r][c] = _createSmartTileWithDistribution(r, c, distribution);
        }
      }
    }
  }

  Tile _createSmartTileWithDistribution(int row, int col, Map<TileType, int> distribution) {
    final availableTypes = <TileType>[];
    for (final entry in distribution.entries) {
      for (int i = 0; i < entry.value; i++) {
        availableTypes.add(entry.key);
      }
    }
    availableTypes.shuffle(_random);
    for (int attempt = 0; attempt < availableTypes.length; attempt++) {
      final type = availableTypes[attempt];
      if (_wouldCreateMatch(type, row, col)) continue;
      return Tile(id: _nextId(), type: type, row: row, col: col);
    }
    return _createSmartTile(row, col);
  }

  Tile _createSmartTile(int row, int col) {
    final availableTypes = TileType.values.toList();
    for (int attempt = 0; attempt < 10; attempt++) {
      final type = availableTypes[_random.nextInt(availableTypes.length)];
      if (_wouldCreateMatch(type, row, col)) continue;
      return Tile(id: _nextId(), type: type, row: row, col: col);
    }
    final fallbackType = TileType.values[_random.nextInt(TileType.values.length)];
    return Tile(id: _nextId(), type: fallbackType, row: row, col: col);
  }

  // === E. Overlays & shuffle ===

  void clearOverlaysAt(int row, int col) {
    if (hasJellyAt(row, col)) _jelly[row][col] = false;
    if (hasBlockerAt(row, col)) _blockers[row][col] = false;
  }

  void shuffleNormalTiles() {
    final normalTiles = <Tile>[];
    for (int r = 0; r < _gridSize; r++) {
      for (int c = 0; c < _gridSize; c++) {
        final tile = _grid[r][c];
        if (tile != null && !tile.hasPowerUp) normalTiles.add(tile);
      }
    }
    // Mélanger uniquement les types des tuiles normales, préserver power-ups
    final types = normalTiles.map((t) => t.type).toList()..shuffle(_random);
    for (int i = 0; i < normalTiles.length; i++) {
      normalTiles[i].type = types[i];
    }
  }

  /// Mélange jusqu'à obtenir un plateau sans alignement mais avec au moins
  /// un coup possible.
  void shuffleToPlayable() {
    for (int attempt = 0; attempt < 200; attempt++) {
      shuffleNormalTiles();
      if (!hasMatches() && findValidSwap() != null) return;
    }
    // Répartition impossible à mélanger : on retire de nouvelles couleurs.
    for (int attempt = 0; attempt < 200; attempt++) {
      final distribution = _calculateTileDistribution(_gridSize * _gridSize);
      for (int r = 0; r < _gridSize; r++) {
        for (int c = 0; c < _gridSize; c++) {
          if (_grid[r][c]?.hasPowerUp ?? false) continue;
          _grid[r][c] = _createSmartTileWithDistribution(r, c, distribution);
        }
      }
      if (!hasMatches() && findValidSwap() != null) return;
    }
  }

  /// Débloque le plateau s'il n'y a plus de coup. Retourne vrai s'il a fallu
  /// mélanger.
  bool ensurePlayable() {
    if (findValidSwap() != null) return false;
    shuffleToPlayable();
    return true;
  }
}
