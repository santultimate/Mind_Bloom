import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_bloom/models/level.dart';
import 'package:mind_bloom/models/tile.dart';
import 'package:mind_bloom/providers/game_provider.dart';
import 'package:mind_bloom/providers/user_provider.dart';
import 'package:mind_bloom/widgets/game_board.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Glisser une tuile du plateau joue vraiment un coup.
void main() {
  testWidgets('un glissement joue un coup et le plateau reste plein',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final user = UserProvider();
    final game = GameProvider();
    await game.startLevel(Level.simple(
      id: 1,
      name: 'test',
      targetTile: TileType.flower,
      targetCount: 500,
    ));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: game),
        ChangeNotifierProvider.value(value: user),
      ],
      child: const MaterialApp(
        home: Center(child: GameBoard(gridSize: 7, tileSize: 40)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));

    final swap = game.findSwapForTest()!;
    final origin = tester.getTopLeft(find.byType(GameBoard));
    final from = origin + Offset(swap[0].col * 42 + 20, swap[0].row * 42 + 20);
    await tester.dragFrom(
      from,
      Offset((swap[1].col - swap[0].col) * 60.0,
          (swap[1].row - swap[0].row) * 60.0),
    );
    for (int i = 0; i < 200 && (i == 0 || game.isAnimating); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(game.movesPlayed, 1);
    expect(game.score, greaterThan(0));
    expect(game.grid.expand((r) => r).whereType<Tile>(), hasLength(49));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    game.dispose();
    user.dispose();
  });
}
