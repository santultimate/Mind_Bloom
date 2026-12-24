import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mind_bloom/providers/game_provider.dart';
import 'package:mind_bloom/providers/audio_provider.dart';
import 'package:mind_bloom/providers/user_provider.dart';
import 'package:mind_bloom/constants/app_colors.dart';

import 'package:mind_bloom/providers/ad_provider.dart';
import 'package:mind_bloom/providers/grid_engine.dart';
import 'package:mind_bloom/widgets/game_board.dart';
import 'package:mind_bloom/widgets/objective_panel.dart';
import 'package:mind_bloom/widgets/game_header.dart';
import 'package:mind_bloom/widgets/lives_widget.dart';
import 'package:mind_bloom/widgets/banner_ad_widget.dart';
import 'package:mind_bloom/screens/level_complete_screen.dart';
import 'package:mind_bloom/screens/home_screen.dart';
import 'package:mind_bloom/providers/rewards_provider.dart';
import 'package:mind_bloom/services/retention_tracker.dart';
import 'package:mind_bloom/generated/l10n/app_localizations.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final GameProvider _game;
  late final AudioProvider _audio;

  /// Les 5 coups de secours ne sont proposés qu'une fois par partie.
  bool _rescueOffered = false;

  final ValueNotifier<_Feedback?> _feedback = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _game = Provider.of<GameProvider>(context, listen: false);
    _audio = Provider.of<AudioProvider>(context, listen: false);
    _audio.playGameplayMusic();
    _game.attachScreen(
      this,
      onGameEnd: _onGameEnd,
      onWave: _onWave,
      onInvalidSwap: _audio.playTileSwap,
      onAutoShuffle: _onAutoShuffle,
    );
  }

  @override
  void dispose() {
    _game.detachScreen(this);
    _feedback.dispose();
    super.dispose();
  }

  void _onWave(WaveResult wave, int cascade) {
    if (!mounted) return;
    if (cascade >= 2) {
      _audio.playCombo(comboCount: cascade);
    } else if (wave.usedPowerUp || wave.spawnedPowerUp) {
      _audio.playSpecialMatch();
    } else {
      _audio.playTileMatch(matchSize: wave.biggestMatch);
    }
    _feedback.value = _Feedback(wave.score, cascade);
  }

  void _onAutoShuffle() {
    if (!mounted) return;
    _audio.playShuffle();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.boardShuffled),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _onGameEnd(
      bool won, int stars, int score, int movesUsed) async {
    if (!mounted) return;
    final level = _game.currentLevel;
    if (level == null) return;

    if (!won && !_rescueOffered) {
      _rescueOffered = true;
      if (await _offerRescue()) return; // la partie continue
      if (!mounted) return;
    }
    if (!won) _audio.playLevelFail();

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => LevelCompleteScreen(
          won: won,
          stars: stars,
          score: score,
          movesUsed: movesUsed,
          currentLevel: level,
        ),
      ),
    );
  }

  /// Plus de coups : 5 de plus avec un bonus en stock ou une vidéo.
  /// Retourne vrai si la partie reprend.
  Future<bool> _offerRescue() async {
    final user = Provider.of<UserProvider>(context, listen: false);
    final ads = Provider.of<AdProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final hasBooster = user.boosterExtraMoves > 0;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(l10n.outOfMovesTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.outOfMovesProgress(
                (_game.getOverallProgress() * 100).floor())),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _game.getOverallProgress(),
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.giveUp),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: Icon(hasBooster
                ? Icons.add_circle_outline
                : Icons.play_circle_outline),
            label: Text(l10n.fiveMoreMoves),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return false;

    if (hasBooster) {
      if (!user.useBoosterExtraMoves()) return false;
      _game.addMoves(5);
      return true;
    }

    bool rewarded = false;
    final shown = await ads.showRewardedAd(
      rewardType: 'extra_moves',
      onReward: () {
        rewarded = true;
        ads.markRewardedAdWatched();
      },
    );
    if (!mounted) return false;
    if (!shown || !rewarded) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.noAdAvailable)));
      return false;
    }
    _game.addMoves(5);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Consumer<GameProvider>(
          builder: (context, gameProvider, child) {
            final level = gameProvider.currentLevel;
            if (level == null) {
              return Center(
                child: Text(AppLocalizations.of(context)!.noLevelLoaded),
              );
            }

            return Column(
              children: [
                // En-tête du jeu
                GameHeader(
                  level: level,
                  score: gameProvider.score,
                  movesRemaining: gameProvider.movesRemaining,
                  timeLeft: 0, // Timer supprimé
                  onPause: () => _showPauseDialog(),
                ),

                // Widget des vies avec boutons d'action
                LivesWidget(
                  onShuffle: _shuffleBoard,
                  onHint: _showHint,
                  onExtraMoves: _useExtraMoves,
                ),

                // Panneau des objectifs (compact et scrollable)
                const ObjectivePanel(),

                // Grille de jeu (optimisée pour afficher la grille complète)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(context).shadowColor,
                          blurRadius: 10,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // Protection contre les contraintes négatives
                        if (constraints.maxWidth <= 0 ||
                            constraints.maxHeight <= 0) {
                          return const SizedBox.shrink();
                        }

                        // Calculer la taille optimale des tuiles pour afficher la grille complète
                        final availableWidth =
                            constraints.maxWidth - 16; // Padding minimal
                        final availableHeight =
                            constraints.maxHeight - 16; // Padding minimal
                        final spacing =
                            2.0; // Espacement minimal pour maximiser l'espace

                        // Calculer la taille maximale possible pour les tuiles
                        final tileSize = math.min(
                          (availableWidth - (level.gridSize - 1) * spacing) /
                              level.gridSize,
                          (availableHeight - (level.gridSize - 1) * spacing) /
                              level.gridSize,
                        );

                        // Taille minimale adaptée selon la taille de la grille (réduite pour éviter l'overflow)
                        final minTileSize = level.gridSize >= 8 ? 20.0 : 25.0;
                        final finalTileSize = math.max(tileSize, minTileSize);

                        return Center(
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              GameBoard(
                                gridSize: level.gridSize,
                                tileSize: finalTileSize,
                                spacing: spacing,
                              ),
                              _FeedbackOverlay(feedback: _feedback),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // 🚀 BANNIÈRE PUBLICITAIRE PENDANT LE JEU (plus compacte)
                const BannerAdWidget(
                  placement: 'game',
                  height: 40,
                  margin: EdgeInsets.fromLTRB(8, 4, 8, 8),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _shuffleBoard() {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);

    // Pendant une cascade, le bonus serait consommé pour rien.
    if (!gameProvider.canPlay) return;

    if (!userProvider.useBoosterShuffle()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.notEnoughCurrency(
              AppLocalizations.of(context)!.shuffler)),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    gameProvider.shuffleBoard();
    _audio.playShuffle();
    RetentionTracker.onBoosterUsed(
      Provider.of<RewardsProvider>(context, listen: false),
    );
  }

  void _showHint() {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);

    if (!gameProvider.canPlay) return;

    // Vérifier s'il y a des mouvements possibles
    if (!gameProvider.hasValidMoves()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.noMovesAvailable),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    if (!userProvider.useBoosterHint()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!
              .notEnoughCurrency(AppLocalizations.of(context)!.hint)),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Afficher l'indice visuel
    gameProvider.showHint();
    audioProvider.playHint();
    RetentionTracker.onBoosterUsed(
      Provider.of<RewardsProvider>(context, listen: false),
    );
  }

  void _useExtraMoves() {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);

    if (!gameProvider.canPlay) return;

    if (!userProvider.useBoosterExtraMoves()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!
              .notEnoughCurrency(AppLocalizations.of(context)!.bonusMoves)),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    gameProvider.addMoves(5);
    RetentionTracker.onBoosterUsed(
      Provider.of<RewardsProvider>(context, listen: false),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('+5 ${AppLocalizations.of(context)!.bonusMoves}'),
        backgroundColor: AppColors.success,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _showPauseDialog() {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);

    // Mettre le jeu en pause
    gameProvider.togglePause();
    audioProvider.playButtonClick();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.gamePaused),
        content: Text(AppLocalizations.of(context)!.whatWouldYouLikeToDo),
        actions: [
          TextButton(
            onPressed: () => _resumeGame(context),
            child: Text(AppLocalizations.of(context)!.resume),
          ),
          TextButton(
            onPressed: () => _restartLevel(context),
            child: Text(AppLocalizations.of(context)!.restart),
          ),
          TextButton(
            onPressed: () => _exitToMenu(context),
            child: Text(AppLocalizations.of(context)!.quit),
          ),
        ],
      ),
    );
  }

  void _resumeGame(BuildContext dialogContext) {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);

    // Fermer le dialogue
    Navigator.of(dialogContext).pop();

    // Reprendre le jeu (togglePause pour sortir de la pause)
    gameProvider.togglePause();
    audioProvider.playButtonClick();
  }

  void _restartLevel(BuildContext dialogContext) {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);

    // Fermer le dialogue
    Navigator.of(dialogContext).pop();

    // Son de confirmation
    audioProvider.playButtonClick();

    // Réinitialiser complètement le jeu
    gameProvider.resetGame();

    // Redémarrer le niveau
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => const GameScreen(),
      ),
    );
  }

  void _exitToMenu(BuildContext dialogContext) {
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);

    // Fermer le dialogue
    Navigator.of(dialogContext).pop();

    // Son de confirmation
    audioProvider.playButtonClick();

    // Retourner au menu principal (HomeScreen)
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => const HomeScreen(),
      ),
      (route) => false,
    );
  }
}

/// Points gagnés et rang de la réaction en chaîne.
class _Feedback {
  final int score;
  final int cascade;
  _Feedback(this.score, this.cascade);
}

/// Texte qui monte et s'efface après chaque explosion.
class _FeedbackOverlay extends StatelessWidget {
  final ValueNotifier<_Feedback?> feedback;
  const _FeedbackOverlay({required this.feedback});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<_Feedback?>(
        valueListenable: feedback,
        builder: (context, value, _) {
          if (value == null) return const SizedBox.shrink();
          return TweenAnimationBuilder<double>(
            key: ObjectKey(value),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            builder: (context, t, child) => Opacity(
              opacity: (t < 0.6 ? 1.0 : (1 - t) / 0.4).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, -50 * Curves.easeOut.transform(t)),
                child: child,
              ),
            ),
            child: Text(
              value.cascade >= 2
                  ? '${AppLocalizations.of(context)!.comboCount(value.cascade)}\n+${value.score}'
                  : '+${value.score}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: value.cascade >= 2 ? 34 : 26,
                height: 1.1,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                shadows: const [
                  Shadow(blurRadius: 3, color: Colors.black),
                  Shadow(blurRadius: 12, color: Colors.black),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
