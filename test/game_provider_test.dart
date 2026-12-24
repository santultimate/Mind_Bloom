import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_bloom/models/level.dart';
import 'package:mind_bloom/models/special_combination.dart';
import 'package:mind_bloom/models/tile.dart';
import 'package:mind_bloom/providers/game_provider.dart';
import 'package:mind_bloom/providers/grid_engine.dart';
import 'package:mind_bloom/services/level_translation_service.dart';

const f = TileType.flower, l = TileType.leaf, c = TileType.crystal;
const s = TileType.seed, d = TileType.dew;

/// Moteur 5x5 au contenu imposé.
GridEngine engineWith(List<List<TileType>> types,
    {List<LevelObjective> objectives = const [],
    List<List<bool>> jelly = const [],
    List<List<bool>> blockers = const []}) {
  final engine = GridEngine(
      gridSize: 5, blockers: blockers, jelly: jelly, objectives: objectives);
  engine.generateInitialGrid(objectives);
  for (int r = 0; r < 5; r++) {
    for (int k = 0; k < 5; k++) {
      engine.at(r, k)!
        ..type = types[r][k]
        ..powerUp = null;
    }
  }
  return engine;
}

List<List<bool>> only(int row, int col) => List.generate(
    5, (r) => List.generate(5, (k) => r == row && k == col));

List<Level> allLevels() {
  final a = json.decode(File('assets/data/levels.json').readAsStringSync());
  final b =
      json.decode(File('assets/data/world_levels.json').readAsStringSync());
  return [
    ...a['levels'] as List,
    for (final w in (b['worlds'] as Map).values) ...w as List,
  ].map((e) => Level.fromJson(e as Map<String, dynamic>)).toList();
}

Future<void> settle(WidgetTester tester, GameProvider game) async {
  for (int i = 0; i < 300; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!game.isAnimating) return;
  }
  fail('la cascade ne se termine pas');
}

void main() {
  group('moteur', () {
    test('un L est un seul match et crée une bombe croix', () {
      final engine = engineWith([
        [f, l, c, s, d],
        [f, c, l, d, s],
        [f, f, f, l, c],
        [l, c, s, d, l],
        [c, s, d, l, c],
      ]);
      final matches = engine.findMatches();
      expect(matches, hasLength(1));
      expect(matches.single, hasLength(5));
      expect(engine.powerUpToSpawn(matches.single), PowerUpType.crossBomb);
    });

    test('la gelée et la ronce voisine comptent dans les objectifs', () {
      final objectives = [
        LevelObjective(type: LevelObjectiveType.clearJelly, target: 1),
        LevelObjective(type: LevelObjectiveType.clearBlockers, target: 1),
      ];
      final engine = engineWith([
        [f, f, f, s, d],
        [l, c, l, d, s],
        [c, l, s, l, c],
        [l, c, s, d, l],
        [c, s, d, l, c],
      ], objectives: objectives, jelly: only(0, 1), blockers: only(1, 2));
      engine.resolveWave(cascade: 1);
      expect(objectives.every((o) => o.isCompleted), isTrue);
      expect(engine.hasJellyAt(0, 1), isFalse);
      expect(engine.hasBlockerAt(1, 2), isFalse);
    });

    test('un bonus échangé éclate même sans alignement et rapporte', () {
      final engine = engineWith([
        [f, l, c, s, d],
        [l, c, l, d, s],
        [c, l, s, l, c],
        [l, c, s, d, l],
        [c, s, d, l, c],
      ]);
      final bomb = engine.at(0, 0)!..powerUp = PowerUpType.lineHorizontal;
      final other = engine.at(0, 1)!;
      expect(engine.isValidSwap(bomb, other), isTrue);
      engine.swapTiles(bomb, other);
      final wave = engine.resolveWave(cascade: 1, swapA: bomb, swapB: other)!;
      expect(wave.clearedTiles, greaterThanOrEqualTo(5));
      expect(wave.score, greaterThan(0));
    });

    test('un plateau sans coup possible est débloqué', () {
      final engine = engineWith([
        for (int r = 0; r < 5; r++)
          [for (int k = 0; k < 5; k++) TileType.values[(r * 3 + k) % 8]],
      ]);
      expect(engine.findValidSwap(), isNull);
      expect(engine.ensurePlayable(), isTrue);
      expect(engine.findValidSwap(), isNotNull);
      expect(engine.hasMatches(), isFalse);
    });
  });

  group('partie', () {
    testWidgets('recommencer repart d\'un plateau neuf et jouable',
        (tester) async {
      final game = GameProvider(random: Random(1));
      await game.startLevel(allLevels()[24]);
      final first = game.findSwapForTest()!;
      game.trySwap(first[0], first[1]);
      await tester.pump(const Duration(milliseconds: 50));

      game.resetGame(); // en pleine animation
      await settle(tester, game);
      expect(game.score, 0);
      expect(game.movesPlayed, 0);

      final again = game.findSwapForTest()!;
      game.trySwap(again[0], again[1]);
      await settle(tester, game);
      expect(game.movesPlayed, 1);
      game.dispose();
    });

    testWidgets('+5 coups après une défaite relance la partie',
        (tester) async {
      final game = GameProvider(random: Random(2));
      final ends = <(bool, int)>[];
      game.attachScreen(Object(), onGameEnd: (won, stars, _, __) {
        ends.add((won, stars));
      });
      await game.startLevel(Level.simple(
        id: 1,
        name: 't',
        targetTile: TileType.flower,
        targetCount: 999,
        maxMoves: 1,
      ));
      Future<void> play() async {
        final swap = game.findSwapForTest()!;
        game.trySwap(swap[0], swap[1]);
        await settle(tester, game);
      }

      await play();
      expect(ends, [(false, 0)]);
      game.addMoves(1);
      expect(game.canPlay, isTrue);
      await play();
      expect(ends, hasLength(2), reason: 'la seconde fin doit aussi être signalée');
      game.dispose();
    });

    testWidgets("l'ancien écran n'arrête pas la partie du nouveau",
        (tester) async {
      final game = GameProvider(random: Random(3));
      final oldScreen = Object(), newScreen = Object();
      var waves = 0;
      void noEnd(bool a, int b, int c, int d) {}
      game.attachScreen(oldScreen, onGameEnd: noEnd);
      await game.startLevel(allLevels().first);
      game.attachScreen(newScreen, onGameEnd: noEnd, onWave: (_, __) => waves++);
      game.detachScreen(oldScreen);
      final swap = game.findSwapForTest()!;
      game.trySwap(swap[0], swap[1]);
      await settle(tester, game);
      expect(waves, greaterThan(0));
      game.dispose();
    });
  });

  test('les étoiles récompensent les coups économisés', () {
    final level = Level.simple(
        id: 1, name: 't', targetTile: f, targetCount: 5, maxMoves: 20);
    final done = [LevelObjective(type: LevelObjectiveType.reachScore, target: 0)];
    final missed = [
      LevelObjective(type: LevelObjectiveType.reachScore, target: 9),
    ];
    expect(level.calculateStars(15, done), 3);
    expect(level.calculateStars(18, done), 2);
    expect(level.calculateStars(20, done), 1);
    expect(level.calculateStars(5, missed), 0);
  });

  test('les 100 niveaux sont cohérents et traduits', () {
    final levels = allLevels();
    expect(levels.map((e) => e.id), List.generate(100, (i) => i + 1));
    int count(List<List<bool>> g) => g.expand((r) => r).where((v) => v).length;
    for (final level in levels) {
      expect(level.maxMoves, inInclusiveRange(12, 35), reason: '$level');
      for (final o in level.objectives) {
        if (o.type == LevelObjectiveType.clearJelly) {
          expect(o.target, count(level.jelly), reason: '$level');
        }
        if (o.type == LevelObjectiveType.clearBlockers) {
          expect(o.target, count(level.blockers), reason: '$level');
        }
      }
      for (final lang in ['fr', 'en']) {
        expect(LevelTranslationService.hasTranslation(level.id, Locale(lang)),
            isTrue,
            reason: '$level $lang');
      }
    }
  });
}
