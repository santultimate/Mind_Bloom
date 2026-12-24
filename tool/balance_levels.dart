// Équilibrage des niveaux par simulation.
//
//   dart run tool/balance_levels.dart           mesure la difficulté actuelle
//   dart run tool/balance_levels.dart --write   règle maxMoves dans les JSON
//
// Un joueur simulé « moyen » (il compare quelques coups au hasard et prend le
// meilleur) joue chaque niveau avec le vrai moteur. On retient le nombre de
// coups qui donne le taux de réussite visé.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:mind_bloom/models/level.dart';
import 'package:mind_bloom/providers/grid_engine.dart';

const games = 300;
const maxTurns = 80;
const files = ['assets/data/levels.json', 'assets/data/world_levels.json'];

/// Au-delà, une partie devient trop longue sur mobile.
const longestLevel = 35;

double targetWinRate(int id) {
  final base = id <= 5
      ? 0.95
      : id <= 10
          ? 0.85
          : id <= 20
              ? 0.75
              : id <= 50
                  ? 0.65
                  : 0.58;
  // Le dernier niveau de chaque monde est plus corsé.
  return id > 10 && id % 10 == 0 ? base - 0.12 : base;
}

/// Nombre de coups pour finir, ou [maxTurns] + 1.
int playOnce(Level level, Random random) {
  final objectives = Level.consolidateObjectives(level.objectives)
      .map((o) => o.copyWith(current: 0))
      .toList();
  final engine = GridEngine(
    gridSize: level.gridSize,
    blockers: level.blockers,
    jelly: level.jelly,
    objectives: objectives,
    random: random,
  )..generateInitialGrid(objectives);

  int score = 0;
  for (int turn = 1; turn <= maxTurns; turn++) {
    final swaps = engine.allValidSwaps()..shuffle(random);
    final seen = swaps.take(6);
    var best = swaps.first;
    var bestValue = -1;
    for (final s in seen) {
      final v = engine.swapValue(s[0], s[1]);
      if (v > bestValue) {
        bestValue = v;
        best = s;
      }
    }
    engine.swapTiles(best[0], best[1]);
    for (int cascade = 1; cascade <= GridEngine.maxCascades; cascade++) {
      final wave = engine.resolveWave(
        cascade: cascade,
        swapA: cascade == 1 ? best[0] : null,
        swapB: cascade == 1 ? best[1] : null,
      );
      if (wave == null) break;
      score += wave.score;
      engine
        ..applyGravity()
        ..refillEmptyCells();
    }
    for (final o in objectives) {
      if (o.type == LevelObjectiveType.reachScore) o.current = score;
    }
    if (objectives.every((o) => o.isCompleted)) return turn;
    engine.ensurePlayable();
  }
  return maxTurns + 1;
}

List<int> simulate(Level level) {
  final random = Random(level.id);
  return List.generate(games, (_) => playOnce(level, random))..sort();
}

double winRate(List<int> turns, int moves) =>
    turns.where((t) => t <= moves).length / turns.length;

int movesFor(List<int> turns, double rate) =>
    turns[min(turns.length - 1, (turns.length * rate).ceil() - 1)];

/// Règle un niveau (si [write]) et retourne la ligne de rapport.
String balance(Map<String, dynamic> raw, bool write) {
  var turns = simulate(Level.fromJson(raw));
  final before = raw['maxMoves'] as int;
  final beforeRate = winRate(turns, before);
  final target = targetWinRate(raw['id'] as int);
  var moves = movesFor(turns, target);

  if (write) {
    for (int i = 0; i < 15 && moves > longestLevel; i++) {
      _lighten(raw, max(0.75, longestLevel / moves));
      turns = simulate(Level.fromJson(raw));
      moves = movesFor(turns, target);
    }
    raw['maxMoves'] = moves = max(moves, 12);
  } else {
    moves = before;
  }
  String percent(double v) => '${(v * 100).round()} %'.padLeft(5);
  return 'niveau ${raw['id'].toString().padLeft(3)}  '
      '$before coups ${percent(beforeRate)}  visé ${percent(target)}'
      '${write ? '  -> $moves coups ${percent(winRate(turns, moves))}' : ''}';
}

/// Trop long : on allège la collecte, le score et la gelée.
void _lighten(Map<String, dynamic> raw, double factor) {
  final jelly = (raw['jelly'] as List?)?.cast<List>();
  for (final o in (raw['objectives'] as List).cast<Map<String, dynamic>>()) {
    final target = o['target'] as int;
    switch (o['type']) {
      case 'collectTiles':
        o['target'] = (target * factor).floor();
      case 'reachScore':
        o['target'] = (target * factor / 100).round() * 100;
      case 'clearJelly' when jelly != null && target > 6:
        // On retire les cases des bords, les plus dures à atteindre.
        final n = jelly.length;
        int edge(int r, int c) => min(min(r, c), min(n - 1 - r, n - 1 - c));
        final cells = [
          for (int r = 0; r < n; r++)
            for (int c = 0; c < n; c++)
              if (jelly[r][c] == true) (r, c),
        ]..sort((a, b) => edge(a.$1, a.$2) - edge(b.$1, b.$2));
        final keep = max(6, (cells.length * factor).floor());
        for (final (r, c) in cells.take(cells.length - keep)) {
          jelly[r][c] = false;
        }
        o['target'] = keep;
    }
  }
}

Future<void> main(List<String> args) async {
  final write = args.contains('--write');
  final workers = max(1, Platform.numberOfProcessors ~/ 2);
  for (final path in files) {
    final data = json.decode(File(path).readAsStringSync()) as Map<String, dynamic>;
    final levels = <Map<String, dynamic>>[
      if (data['levels'] != null) ...(data['levels'] as List).cast(),
      if (data['worlds'] != null)
        for (final w in (data['worlds'] as Map).values) ...(w as List).cast(),
    ];
    final results = await Future.wait([
      for (int w = 0; w < workers; w++)
        Isolate.run(() => [
              for (int i = w; i < levels.length; i += workers)
                (i, balance(levels[i], write), levels[i]),
            ]),
    ]);
    final done = results.expand((r) => r).toList()
      ..sort((a, b) => a.$1 - b.$1);
    for (final (i, line, level) in done) {
      stdout.writeln(line);
      levels[i].addAll(level);
    }
    if (write) {
      File(path).writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert(data)}\n');
    }
  }
}
