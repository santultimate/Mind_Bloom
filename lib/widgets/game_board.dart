import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mind_bloom/constants/app_colors.dart';
import 'package:mind_bloom/models/tile.dart';
import 'package:mind_bloom/providers/game_provider.dart';
import 'package:mind_bloom/widgets/animated_tile_widget.dart';

/// Plateau de jeu : les tuiles glissent, éclatent et tombent.
/// On joue en glissant une tuile ou en touchant deux voisines.
class GameBoard extends StatefulWidget {
  final int gridSize;
  final double tileSize;
  final double spacing;

  const GameBoard({
    super.key,
    required this.gridSize,
    required this.tileSize,
    this.spacing = 2,
  });

  @override
  State<GameBoard> createState() => _GameBoardState();
}

class _GameBoardState extends State<GameBoard> {
  /// Tuiles affichées au dernier rendu, avec leur case.
  Map<int, (Tile, int, int)> _shown = {};

  /// Tuiles qui viennent d'éclater, le temps de leur animation.
  final Map<int, (Tile, int, int)> _popping = {};

  Tile? _dragTile;
  Offset _drag = Offset.zero;

  double get _step => widget.tileSize + widget.spacing;

  Tile? _tileAt(GameProvider game, Offset p) {
    final row = p.dy ~/ _step, col = p.dx ~/ _step;
    if (row < 0 || col < 0 || row >= game.grid.length) return null;
    if (col >= game.grid[row].length) return null;
    return game.grid[row][col];
  }

  void _onPanUpdate(GameProvider game, DragUpdateDetails d) {
    final tile = _dragTile;
    if (tile == null) return;
    _drag += d.delta;
    if (_drag.distance < widget.tileSize * 0.35) return;
    _dragTile = null; // un seul échange par geste
    final horizontal = _drag.dx.abs() > _drag.dy.abs();
    game.swipeTile(
      tile,
      horizontal ? 0 : _drag.dy.sign.toInt(),
      horizontal ? _drag.dx.sign.toInt() : 0,
      context: context,
    );
  }

  /// Compare au rendu précédent pour repérer ce qui a éclaté.
  void _diff(Map<int, (Tile, int, int)> now) {
    final gone = _shown.keys.where((id) => !now.containsKey(id)).toList();
    // Tout le plateau a changé : c'est une nouvelle partie, pas une explosion.
    if (gone.isNotEmpty && gone.length < _shown.length) {
      for (final id in gone) {
        _popping[id] = _shown[id]!;
      }
    } else if (gone.isNotEmpty) {
      _popping.clear();
    }
    _shown = now;
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameProvider>();
    final n = widget.gridSize;
    if (game.grid.length != n) return const SizedBox.shrink();

    final now = <int, (Tile, int, int)>{
      for (final row in game.grid)
        for (final t in row)
          if (t != null) t.id: (t, t.row, t.col),
    };
    final fresh = {...now.keys}..removeAll(_shown.keys);
    _diff(now);

    final side = _step * n - widget.spacing;
    return SizedBox(
      width: side,
      height: side,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final tile = _tileAt(game, d.localPosition);
          if (tile != null) game.selectTile(tile, context: context);
        },
        // onPanDown donne le point de départ exact, avant le seuil de geste.
        onPanDown: (d) {
          _dragTile = _tileAt(game, d.localPosition);
          _drag = Offset.zero;
        },
        onPanUpdate: (d) => _onPanUpdate(game, d),
        child: ClipRect(
          child: Stack(
            children: [
              for (int r = 0; r < n; r++)
                for (int c = 0; c < n; c++)
                  Positioned(
                    left: c * _step,
                    top: r * _step,
                    width: widget.tileSize,
                    height: widget.tileSize,
                    child: _Cell(jelly: game.hasJellyAt(r, c)),
                  ),
              for (final (tile, row, col) in now.values)
                _MovingTile(
                  key: ValueKey(tile.id),
                  left: col * _step,
                  top: row * _step,
                  // Les nouvelles tuiles arrivent par le haut ; un bonus
                  // apparaît sur place.
                  startTop: fresh.contains(tile.id) && !tile.hasPowerUp
                      ? (row - n) * _step
                      : row * _step,
                  size: widget.tileSize,
                  child: AnimatedTileWidget(
                    tile: tile,
                    size: widget.tileSize,
                    isSelected: game.selectedTile == tile,
                  ),
                ),
              // Les ronces passent devant la tuile, sinon on ne les voit pas.
              for (int r = 0; r < n; r++)
                for (int c = 0; c < n; c++)
                  if (game.hasBlockerAt(r, c))
                    Positioned(
                      left: c * _step,
                      top: r * _step,
                      width: widget.tileSize,
                      height: widget.tileSize,
                      child: const IgnorePointer(child: _Bramble()),
                    ),
              for (final entry in _popping.entries)
                Positioned(
                  key: ValueKey('pop${entry.key}'),
                  left: entry.value.$3 * _step,
                  top: entry.value.$2 * _step,
                  width: widget.tileSize,
                  height: widget.tileSize,
                  child: _Pop(
                    color: Color(entry.value.$1.color),
                    onDone: () {
                      if (mounted) setState(() => _popping.remove(entry.key));
                    },
                    child: AnimatedTileWidget(
                      tile: entry.value.$1,
                      size: widget.tileSize,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final bool jelly;
  const _Cell({required this.jelly});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: GameProvider.popDuration,
      decoration: BoxDecoration(
        color: jelly
            ? AppColors.tileDew.withValues(alpha: 0.45)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: jelly ? AppColors.tileDew : Colors.transparent,
          width: 3,
        ),
      ),
    );
  }
}

class _Bramble extends StatelessWidget {
  const _Bramble();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF6D4C41), width: 4),
      ),
      alignment: Alignment.topLeft,
      child: const Icon(Icons.spa, size: 13, color: Color(0xFF6D4C41)),
    );
  }
}

/// Glisse vers sa case à chaque changement de position.
class _MovingTile extends StatefulWidget {
  final double left;
  final double top;
  final double startTop;
  final double size;
  final Widget child;

  const _MovingTile({
    super.key,
    required this.left,
    required this.top,
    required this.startTop,
    required this.size,
    required this.child,
  });

  @override
  State<_MovingTile> createState() => _MovingTileState();
}

class _MovingTileState extends State<_MovingTile> {
  late double _top = widget.startTop;

  @override
  void initState() {
    super.initState();
    if (_top != widget.top) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _top = widget.top);
      });
    }
  }

  @override
  void didUpdateWidget(_MovingTile old) {
    super.didUpdateWidget(old);
    _top = widget.top;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedPositioned(
      duration: GameProvider.fallDuration,
      curve: Curves.easeOutCubic,
      left: widget.left,
      top: _top,
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// Éclatement : la tuile gonfle puis disparaît dans un halo.
class _Pop extends StatelessWidget {
  final Color color;
  final VoidCallback onDone;
  final Widget child;

  const _Pop({required this.color, required this.onDone, required this.child});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: GameProvider.popDuration,
        onEnd: onDone,
        builder: (context, t, child) => Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: 1 - t),
                  width: 4 * (1 - t) + 0.5,
                ),
              ),
            ),
            Opacity(
              opacity: 1 - t,
              child: Transform.scale(
                scale: t < 0.3 ? 1 + t * 0.6 : 1.18 * (1 - t) / 0.7,
                child: child,
              ),
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}
