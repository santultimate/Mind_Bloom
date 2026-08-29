import 'dart:math' as math;
import '../models/level.dart';
import '../models/special_combination.dart';
import '../models/tile.dart';

class GridEngine {
  List<List<Tile?>> _grid = [];
  List<List<bool>> _blockers = [];
  List<List<bool>> _jelly = [];
  List<LevelObjective> _currentObjectives = [];

  int Function() _nextId;
  final math.Random _random;
  int _gridSize = 0;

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
        _nextId = nextId ?? (() => 0),
        _random = random ?? math.Random();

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
  }

  Map<TileType, int> _calculateTileDistribution(int totalTiles) {
    final distribution = <TileType, int>{};
    final requiredTileTypes = <TileType, int>{};
    int totalRequiredTiles = 0;
    for (final objective in _currentObjectives) {
      if (objective.type == LevelObjectiveType.collectTiles && objective.tileType != null) {
        final required = objective.target;
        requiredTileTypes[objective.tileType!] = required;
        totalRequiredTiles += required;
      }
    }
    if (totalRequiredTiles == 0) {
      final baseCount = totalTiles ~/ TileType.values.length;
      final remainder = totalTiles % TileType.values.length;
      for (int i = 0; i < TileType.values.length; i++) {
        final tileType = TileType.values[i];
        distribution[tileType] = baseCount + (i < remainder ? 1 : 0);
      }
      return distribution;
    }
    for (final entry in requiredTileTypes.entries) {
      final tileType = entry.key;
      final required = entry.value;
      final maxAllowed = (totalTiles * 0.4).round();
      final guaranteed = math.min(math.max((required * 1.5).round(), required + 5), maxAllowed);
      distribution[tileType] = guaranteed;
    }
    final usedForObjectives = distribution.values.fold(0, (sum, count) => sum + count);
    final remainingForOthers = totalTiles - usedForObjectives;
    if (remainingForOthers < 0) {
      for (final entry in requiredTileTypes.entries) {
        final tileType = entry.key;
        final required = entry.value;
        final minimum = (required * 1.1).round();
        if (distribution[tileType]! < minimum) {
          distribution[tileType] = minimum;
        }
      }
      final newUsedForObjectives = distribution.values.fold(0, (sum, count) => sum + count);
      if (newUsedForObjectives > totalTiles) {
        final scale = totalTiles / newUsedForObjectives;
        for (final entry in distribution.entries.toList()) {
          distribution[entry.key] = (entry.value * scale).round();
        }
      }
      final finalTotal = distribution.values.fold(0, (sum, count) => sum + count);
      if (finalTotal != totalTiles) {
        final difference = totalTiles - finalTotal;
        if (difference != 0) {
          final sortedEntries = distribution.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          if (sortedEntries.isNotEmpty) {
            distribution[sortedEntries.first.key] = sortedEntries.first.value + difference;
          }
        }
      }
      return distribution;
    }
    final otherTypes = TileType.values.where((t) => !distribution.containsKey(t)).toList();
    if (otherTypes.isNotEmpty && remainingForOthers > 0) {
      final baseCount = remainingForOthers ~/ otherTypes.length;
      final remainder = remainingForOthers % otherTypes.length;
      for (int i = 0; i < otherTypes.length; i++) {
        final tileType = otherTypes[i];
        final variation = _random.nextInt(3) - 1;
        final count = baseCount + (i < remainder ? 1 : 0) + variation;
        distribution[tileType] = math.max(1, count);
      }
    }
    final finalTotal = distribution.values.fold(0, (sum, count) => sum + count);
    if (finalTotal != totalTiles) {
      final difference = totalTiles - finalTotal;
      if (difference > 0) {
        final sortedEntries = distribution.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        if (sortedEntries.isNotEmpty) {
          distribution[sortedEntries.first.key] = sortedEntries.first.value + difference;
        }
      } else if (difference < 0) {
        final sortedEntries = distribution.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final toRemove = (-difference);
        for (final entry in sortedEntries) {
          if (entry.value > 1 && toRemove > 0) {
            final removeCount = math.min(toRemove, entry.value - 1);
            distribution[entry.key] = entry.value - removeCount;
            break;
          }
        }
      }
    }
    final finalCheck = distribution.values.fold(0, (sum, count) => sum + count);
    if (finalCheck != totalTiles) {
      final baseCount = totalTiles ~/ TileType.values.length;
      final remainder = totalTiles % TileType.values.length;
      distribution.clear();
      for (int i = 0; i < TileType.values.length; i++) {
        final tileType = TileType.values[i];
        distribution[tileType] = baseCount + (i < remainder ? 1 : 0);
      }
    }
    return distribution;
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
      if (_wouldCreateComplexPattern(type, row, col)) continue;
      return newTile;
    }
    return _createSafeTile(row, col);
  }

  bool _wouldCreateMatch(TileType type, int row, int col) {
    if (col >= 2 && _grid[row][col - 1] != null && _grid[row][col - 2] != null && _grid[row][col - 1]!.type == type && _grid[row][col - 2]!.type == type) return true;
    if (row >= 2 && _grid[row - 1][col] != null && _grid[row - 2][col] != null && _grid[row - 1][col]!.type == type && _grid[row - 2][col]!.type == type) return true;
    return false;
  }

  bool _wouldCreateComplexPattern(TileType type, int row, int col) {
    if (_wouldCreateLPattern(type, row, col)) return true;
    if (_wouldCreateTPattern(type, row, col)) return true;
    if (_wouldCreateLineOf4(type, row, col)) return true;
    return false;
  }

  bool _wouldCreateLPattern(TileType type, int row, int col) {
    if (row >= 1 && col >= 1 && _grid[row - 1][col] != null && _grid[row][col - 1] != null && _grid[row - 1][col]!.type == type && _grid[row][col - 1]!.type == type) return true;
    if (row >= 1 && col + 1 < _gridSize && _grid[row - 1][col] != null && _grid[row][col + 1] != null && _grid[row - 1][col]!.type == type && _grid[row][col + 1]!.type == type) return true;
    return false;
  }

  bool _wouldCreateTPattern(TileType type, int row, int col) {
    if (row >= 1 && col >= 1 && col + 1 < _gridSize && _grid[row - 1][col] != null && _grid[row][col - 1] != null && _grid[row][col + 1] != null && _grid[row - 1][col]!.type == type && _grid[row][col - 1]!.type == type && _grid[row][col + 1]!.type == type) return true;
    return false;
  }

  bool _wouldCreateLineOf4(TileType type, int row, int col) {
    int horizontalCount = 1;
    for (int c = col - 1; c >= 0 && _grid[row][c]?.type == type; c--) horizontalCount++;
    for (int c = col + 1; c < _gridSize && _grid[row][c]?.type == type; c++) horizontalCount++;
    if (horizontalCount >= 4) return true;
    int verticalCount = 1;
    for (int r = row - 1; r >= 0 && _grid[r][col]?.type == type; r--) verticalCount++;
    for (int r = row + 1; r < _gridSize && _grid[r][col]?.type == type; r++) verticalCount++;
    if (verticalCount >= 4) return true;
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

  List<Set<Tile>> findMatches() {
    final matches = <Set<Tile>>[];
    final processedTiles = <int>{};

    for (int r = 0; r < _gridSize; r++) {
      int streak = 1;
      for (int c = 1; c < _gridSize; c++) {
        if (_grid[r][c] != null && _grid[r][c - 1] != null && _grid[r][c]!.type == _grid[r][c - 1]!.type) {
          streak++;
          if (c == _gridSize - 1 && streak >= 3) {
            _registerStreak(matches, processedTiles, r, c - streak + 1, c + 1, horizontal: true);
          }
        } else {
          if (streak >= 3) {
            _registerStreak(matches, processedTiles, r, c - streak, c, horizontal: true);
          }
          streak = 1;
        }
      }
    }

    for (int c = 0; c < _gridSize; c++) {
      int streak = 1;
      for (int r = 1; r < _gridSize; r++) {
        if (_grid[r][c] != null && _grid[r - 1][c] != null && _grid[r][c]!.type == _grid[r - 1][c]!.type) {
          streak++;
          if (r == _gridSize - 1 && streak >= 3) {
            _registerStreak(matches, processedTiles, c, r - streak + 1, r + 1, horizontal: false);
          }
        } else {
          if (streak >= 3) {
            _registerStreak(matches, processedTiles, c, r - streak, r, horizontal: false);
          }
          streak = 1;
        }
      }
    }
    return matches;
  }

  void _registerStreak(List<Set<Tile>> matches, Set<int> processed, int fixed, int start, int end, {required bool horizontal}) {
    final match = <Tile>{};
    for (int i = start; i < end; i++) {
      final t = horizontal ? _grid[fixed][i] : _grid[i][fixed];
      if (t != null && !processed.contains(t.id)) match.add(t);
    }
    if (match.isNotEmpty) {
      matches.add(match);
      processed.addAll(match.map((t) => t.id));
    }
  }

  bool hasMatches() => findMatches().isNotEmpty;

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

  List<Tile>? findValidSwap() {
    if (_grid.isEmpty || _grid.length < _gridSize) return null;
    for (int r = 0; r < _gridSize; r++) {
      for (int c = 0; c < _gridSize; c++) {
        final tile = _grid[r][c];
        if (tile == null) continue;
        if (r + 1 < _gridSize) {
          final below = _grid[r + 1][c];
          if (below != null) {
            swapTiles(tile, below);
            final ok = hasMatches();
            swapTiles(tile, below);
            if (ok) return [tile, below];
          }
        }
        if (c + 1 < _gridSize) {
          final right = _grid[r][c + 1];
          if (right != null) {
            swapTiles(tile, right);
            final ok = hasMatches();
            swapTiles(tile, right);
            if (ok) return [tile, right];
          }
        }
      }
    }
    return null;
  }

  // === C. Power-ups ===

  PowerUpType? powerUpToSpawn(Set<Tile> match) {
    final naturalTiles = match.where((t) => !t.hasPowerUp).length;
    if (naturalTiles < 4 && match.length < 4) return null;
    final rows = match.map((t) => t.row).toSet();
    final cols = match.map((t) => t.col).toSet();
    final isLine = rows.length == 1 || cols.length == 1;
    final isShape = rows.length > 1 && cols.length > 1;
    if (match.length >= 5 && isLine) return PowerUpType.colorBomb;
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
    bool moved = true;
    int iterations = 0;
    const maxIterations = 10;
    while (moved && iterations < maxIterations) {
      moved = false;
      iterations++;
      for (int c = 0; c < _gridSize; c++) {
        for (int r = _gridSize - 1; r >= 0; r--) {
          if (_grid[r][c] == null) {
            int above = r - 1;
            while (above >= 0 && _grid[above][c] == null) above--;
            if (above >= 0) {
              final tile = _grid[above][c]!;
              _grid[r][c] = tile..row = r;
              _grid[above][c] = null;
              moved = true;
            }
          }
        }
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
}
