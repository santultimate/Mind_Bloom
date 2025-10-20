import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/user_provider.dart';

class VibrationService {
  static VibrationService? _instance;
  static VibrationService get instance => _instance ??= VibrationService._();

  VibrationService._();

  /// Vérifie si les vibrations sont disponibles sur l'appareil
  Future<bool> get isAvailable async {
    // Utilise les HapticFeedback de Flutter qui sont toujours disponibles
    return true;
  }

  /// Vibre avec une intensité légère (pour les interactions)
  Future<void> lightImpact() async {
    try {
      await HapticFeedback.lightImpact();
    } catch (e) {
      // Fallback silencieux si les haptics ne sont pas disponibles
    }
  }

  /// Vibre avec une intensité moyenne (pour les matches)
  Future<void> mediumImpact() async {
    try {
      await HapticFeedback.mediumImpact();
    } catch (e) {
      // Fallback silencieux si les haptics ne sont pas disponibles
    }
  }

  /// Vibre avec une intensité forte (pour les événements importants)
  Future<void> heavyImpact() async {
    try {
      await HapticFeedback.heavyImpact();
    } catch (e) {
      // Fallback silencieux si les haptics ne sont pas disponibles
    }
  }

  /// Vibre pour une sélection de tuile
  Future<void> selectTile() async {
    try {
      await HapticFeedback.selectionClick();
    } catch (e) {
      // Fallback silencieux si les haptics ne sont pas disponibles
    }
  }

  /// Vibre pour un match de tuiles
  Future<void> tileMatch({int matchSize = 3}) async {
    if (matchSize >= 5) {
      await heavyImpact();
    } else if (matchSize >= 4) {
      await mediumImpact();
    } else {
      await lightImpact();
    }
  }

  /// Vibre pour la fin d'un niveau
  Future<void> levelComplete({bool won = true}) async {
    if (won) {
      // Séquence de vibration pour la victoire
      await heavyImpact();
      await Future.delayed(const Duration(milliseconds: 100));
      await mediumImpact();
      await Future.delayed(const Duration(milliseconds: 100));
      await lightImpact();
    } else {
      // Vibration simple pour l'échec
      await mediumImpact();
    }
  }

  /// Vibre pour un bouton pressé
  Future<void> buttonPress() async {
    await lightImpact();
  }

  /// Vibre pour une erreur
  Future<void> error() async {
    try {
      // Vibration d'erreur avec pattern
      await heavyImpact();
      await Future.delayed(const Duration(milliseconds: 100));
      await heavyImpact();
    } catch (e) {
      await heavyImpact();
    }
  }
}
