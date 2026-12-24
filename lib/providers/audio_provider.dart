import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AudioProvider extends ChangeNotifier {
  // Audio players
  AudioPlayer? _musicPlayer;

  /// Quelques lecteurs réutilisés à tour de rôle pour les effets sonores.
  static const int _sfxPlayerCount = 4;
  final List<AudioPlayer> _sfxPlayers = [];
  int _nextSfxPlayer = 0;

  /// Sans « focus » audio : un effet ne met pas la musique en pause.
  static final AudioContext _sfxContext = AudioContext(
    android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none),
  );

  final Map<String, DateTime> _lastSfxPlay = {};
  static const Duration _sfxCooldown = Duration(milliseconds: 100);

  // État audio
  bool _isMusicEnabled = true;
  bool _isSfxEnabled = true;
  double _musicVolume = 0.7;
  double _sfxVolume = 1.0;
  String? _currentMusic;

  // Compteur d'erreurs audio pour désactiver automatiquement en cas de problème
  int _audioErrorCount = 0;
  static const int maxAudioErrors = 5;

  // Getters
  bool get isMusicEnabled => _isMusicEnabled;
  bool get isSfxEnabled => _isSfxEnabled;
  double get musicVolume => _musicVolume;
  double get sfxVolume => _sfxVolume;
  String? get currentMusic => _currentMusic;

  // Initialiser l'audio
  Future<void> initialize() async {
    try {
      _musicPlayer = AudioPlayer();

      // Configurer le mode de libération automatique pour la musique
      await _musicPlayer?.setReleaseMode(ReleaseMode.loop);

      // Charger les préférences
      await _loadPreferences();

      // Configurer les volumes
      if (_musicPlayer != null) {
        await _musicPlayer!.setVolume(_isMusicEnabled ? _musicVolume : 0.0);
      }

      notifyListeners();
    } catch (e) {
      _audioErrorCount++;
      if (kDebugMode) {
        debugPrint('Audio initialization error: $e');
      }
    }
  }

  // Charger les préférences
  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();

    _isMusicEnabled = prefs.getBool('musicEnabled') ?? true;
    _isSfxEnabled = prefs.getBool('sfxEnabled') ?? true;
    _musicVolume = prefs.getDouble('musicVolume') ?? 0.7;
    _sfxVolume = prefs.getDouble('sfxVolume') ?? 1.0;
  }

  // Sauvegarder les préférences
  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('musicEnabled', _isMusicEnabled);
    await prefs.setBool('sfxEnabled', _isSfxEnabled);
    await prefs.setDouble('musicVolume', _musicVolume);
    await prefs.setDouble('sfxVolume', _sfxVolume);
  }

  // Jouer de la musique
  Future<void> playMusic(String assetPath, {bool loop = true}) async {
    if (!_isMusicEnabled || _currentMusic == assetPath) return;

    try {
      // 🔧 PROTECTION: Vérifier que le player existe
      if (_musicPlayer == null) return;

      await _musicPlayer!.stop();
      await _musicPlayer!
          .setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.release);
      await _musicPlayer!.play(AssetSource(assetPath));

      _currentMusic = assetPath;
      notifyListeners();
    } catch (e) {
      // Gestion d'erreur silencieuse pour éviter le spam dans les logs
      _audioErrorCount++;
      if (_audioErrorCount >= maxAudioErrors) {
        _isMusicEnabled = false;
      }
    }
  }

  // Arrêter la musique
  Future<void> stopMusic() async {
    try {
      if (_musicPlayer != null) {
        await _musicPlayer!.stop();
      }
      _currentMusic = null;
      notifyListeners();
    } catch (e) {
      _audioErrorCount++;
    }
  }

  // Pause/Reprendre la musique
  Future<void> toggleMusic() async {
    try {
      if (_musicPlayer == null) return;

      if (_currentMusic != null) {
        await _musicPlayer!.pause();
      } else if (_isMusicEnabled) {
        await _musicPlayer!.resume();
      }
      notifyListeners();
    } catch (e) {
      _audioErrorCount++;
    }
  }

  // Jouer un effet sonore
  Future<void> playSfx(String assetPath) async {
    if (!_isSfxEnabled) return;

    // 🔧 Cooldown pour éviter de jouer le même son trop rapidement
    final now = DateTime.now();
    final lastPlay = _lastSfxPlay[assetPath];
    if (lastPlay != null && now.difference(lastPlay) < _sfxCooldown) {
      return; // Son joué trop récemment, ignorer
    }
    _lastSfxPlay[assetPath] = now;

    try {
      if (_sfxPlayers.length < _sfxPlayerCount) {
        _sfxPlayers.add(AudioPlayer());
        _nextSfxPlayer = _sfxPlayers.length - 1;
      }
      final player = _sfxPlayers[_nextSfxPlayer];
      _nextSfxPlayer = (_nextSfxPlayer + 1) % _sfxPlayerCount;

      await player.stop();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.play(AssetSource(assetPath),
          volume: _sfxVolume, ctx: _sfxContext);

      // ✅ PAS de notifyListeners() ici - Les SFX ne changent pas l'état de l'UI
    } catch (e) {
      // Gestion d'erreur silencieuse pour éviter le spam dans les logs
      _audioErrorCount++;
      if (_audioErrorCount >= maxAudioErrors) {
        _isSfxEnabled = false;
        _isMusicEnabled = false;
      }
    }
  }

  // Activer/Désactiver la musique
  Future<void> toggleMusicEnabled() async {
    _isMusicEnabled = !_isMusicEnabled;

    try {
      if (_musicPlayer != null) {
        if (_isMusicEnabled) {
          await _musicPlayer!.setVolume(_musicVolume);
          if (_currentMusic != null) {
            await _musicPlayer!.resume();
          }
        } else {
          await _musicPlayer!.setVolume(0.0);
          await _musicPlayer!.pause();
        }
      }
    } catch (e) {
      _audioErrorCount++;
    }

    await _savePreferences();
    notifyListeners();
  }

  // Activer/Désactiver les effets sonores
  Future<void> toggleSfxEnabled() async {
    _isSfxEnabled = !_isSfxEnabled;
    // Les SFX sont maintenant créés à la demande, pas besoin de gérer un player permanent
    await _savePreferences();
    notifyListeners();
  }

  // Changer le volume de la musique
  Future<void> setMusicVolume(double volume) async {
    _musicVolume = volume.clamp(0.0, 1.0);

    try {
      if (_isMusicEnabled && _musicPlayer != null) {
        await _musicPlayer!.setVolume(_musicVolume);
      }
    } catch (e) {
      _audioErrorCount++;
    }

    await _savePreferences();
    notifyListeners();
  }

  // Changer le volume des effets sonores
  Future<void> setSfxVolume(double volume) async {
    _sfxVolume = volume.clamp(0.0, 1.0);
    // Le volume sera appliqué lors de la prochaine lecture de SFX
    await _savePreferences();
    notifyListeners();
  }

  // Effets sonores spécifiques au jeu avec variations
  Future<void> playTileSwap() async {
    await playSfx('audio/sfx/tile_swap.wav');
  }

  Future<void> playTileMatch({int matchSize = 3}) async {
    // Jouer des sons différents selon la taille du match
    if (matchSize >= 5) {
      await playSfx('audio/sfx/special_match.wav');
    } else if (matchSize >= 4) {
      await playSfx('audio/sfx/tile_match.wav');
    } else {
      await playSfx('audio/sfx/tile_match.wav');
    }
  }

  Future<void> playSpecialMatch() async {
    await playSfx('audio/sfx/special_match.wav');
  }

  Future<void> playLevelComplete() async {
    // Utiliser le fichier MP3 existant ou fallback silencieux
    await _playSfxWithFallback('audio/sfx/level_complete.wav');
  }

  Future<void> playLevelFail() async {
    await _playSfxWithFallback('audio/sfx/level_fail.wav');
  }

  Future<void> playStarEarned() async {
    await _playSfxWithFallback('audio/sfx/star_earned.wav');
  }

  Future<void> playHint() async {
    await _playSfxWithFallback('audio/sfx/hint.wav');
  }

  Future<void> playShuffle() async {
    await _playSfxWithFallback('audio/sfx/shuffle.wav');
  }

  Future<void> playObjectiveComplete() async {
    await _playSfxWithFallback('audio/sfx/objective_complete.wav');
  }

  // Méthode avec fallback pour les fichiers audio problématiques
  Future<void> _playSfxWithFallback(String assetPath) async {
    // Utilise la méthode playSfx() qui gère déjà tout
    await playSfx(assetPath);
  }

  Future<void> playButtonClick() async {
    await playSfx('audio/sfx/button_click.wav');
  }

  Future<void> playCoinCollect({int amount = 1}) async {
    // Son différent selon le montant de pièces collectées
    if (amount >= 100) {
      await playSfx('audio/sfx/coin_collect.wav');
      // Jouer un deuxième son pour les gros montants
      Future.delayed(const Duration(milliseconds: 200), () {
        playSfx('audio/sfx/coin_collect.wav');
      });
    } else {
      await playSfx('audio/sfx/coin_collect.wav');
    }
  }

  // Musique de fond pour l'écran d'accueil
  Future<void> playBackgroundMusic() async {
    await playMusic('audio/music/main_menu.mp3', loop: true);
  }

  // Musique de gameplay
  Future<void> playGameplayMusic() async {
    await playMusic('audio/music/gameplay.mp3', loop: true);
  }

  // Musique de victoire
  Future<void> playVictoryMusic() async {
    await playMusic('audio/music/victory.wav', loop: false);
  }

  // Reprendre la musique de fond après le jeu
  Future<void> resumeBackgroundMusic() async {
    if (_currentMusic != 'audio/music/main_menu.mp3') {
      await playBackgroundMusic();
    } else {
      await _musicPlayer?.resume();
    }
  }

  // Nouveaux effets sonores améliorés
  Future<void> playCombo({int comboCount = 1}) async {
    // Sons différents selon le niveau de combo
    if (comboCount >= 5) {
      await playSfx('audio/sfx/combo.mp3');
      // Son supplémentaire pour les méga combos
      Future.delayed(const Duration(milliseconds: 300), () async {
        await playSfx('audio/sfx/special_match.wav');
      });
    } else if (comboCount >= 3) {
      await playSfx('audio/sfx/combo.mp3');
    } else {
      await playSfx('audio/sfx/tile_match.wav');
    }
  }

  Future<void> playScore({int scoreGain = 0}) async {
    // Son différent selon le gain de score
    if (scoreGain >= 1000) {
      await playSfx('audio/sfx/special_match.wav');
    } else if (scoreGain >= 500) {
      await playSfx('audio/sfx/star_earned.wav');
    } else {
      await playSfx('audio/sfx/tile_match.wav');
    }
  }

  Future<void> playGameOver() async {
    await playSfx('audio/sfx/level_fail.wav');
  }

  // Nouveaux effets sonores pour l'engagement
  Future<void> playLevelUp() async {
    await playSfx('audio/sfx/star_earned.wav');
    Future.delayed(const Duration(milliseconds: 300), () async {
      await playSfx('audio/sfx/level_complete.wav');
    });
  }

  Future<void> playPlantUnlock() async {
    await playSfx('audio/sfx/objective_complete.wav');
    Future.delayed(const Duration(milliseconds: 200), () async {
      await playSfx('audio/sfx/star_earned.wav');
    });
  }

  Future<void> playMilestone() async {
    // Son spécial pour les niveaux milestone (5, 10, 15, etc.)
    await playSfx('audio/sfx/level_complete.wav');
    Future.delayed(const Duration(milliseconds: 500), () async {
      await playSfx('audio/sfx/special_match.wav');
    });
  }

  Future<void> playStreakBonus({int streak = 1}) async {
    // Son de bonus de série
    if (streak >= 10) {
      await playSfx('audio/sfx/special_match.wav');
      Future.delayed(const Duration(milliseconds: 400), () async {
        await playSfx('audio/sfx/level_complete.wav');
      });
    } else if (streak >= 5) {
      await playSfx('audio/sfx/star_earned.wav');
      Future.delayed(const Duration(milliseconds: 300), () async {
        await playSfx('audio/sfx/objective_complete.wav');
      });
    } else {
      await playSfx('audio/sfx/coin_collect.wav');
    }
  }

  // Libérer les ressources
  @override
  void dispose() {
    try {
      _musicPlayer?.stop();
      _musicPlayer?.dispose();
      _musicPlayer = null;
    } catch (e) {
      // Ignore errors during disposal
    }

    for (final player in _sfxPlayers) {
      player.dispose();
    }
    _sfxPlayers.clear();

    super.dispose();
  }
}
