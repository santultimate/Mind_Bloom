import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/user_provider.dart';
import '../services/vibration_service.dart';

/// Helper pour gérer les vibrations en respectant les paramètres utilisateur
class VibrationHelper {
  static final VibrationService _vibrationService = VibrationService.instance;
  
  /// Vibre seulement si les vibrations sont activées dans les paramètres
  static Future<void> vibrateIfEnabled(
    BuildContext context,
    Future<void> Function() vibrationFunction,
  ) async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    
    if (userProvider.vibrationsEnabled) {
      await vibrationFunction();
    }
  }
  
  /// Vibre pour une sélection de tuile
  static Future<void> selectTile(BuildContext context) async {
    await vibrateIfEnabled(context, _vibrationService.selectTile);
  }
  
  /// Vibre pour un match de tuiles
  static Future<void> tileMatch(BuildContext context, {int matchSize = 3}) async {
    await vibrateIfEnabled(context, () => _vibrationService.tileMatch(matchSize: matchSize));
  }
  
  /// Vibre pour la fin d'un niveau
  static Future<void> levelComplete(BuildContext context, {bool won = true}) async {
    await vibrateIfEnabled(context, () => _vibrationService.levelComplete(won: won));
  }
  
  /// Vibre pour un bouton pressé
  static Future<void> buttonPress(BuildContext context) async {
    await vibrateIfEnabled(context, _vibrationService.buttonPress);
  }
  
  /// Vibre pour une erreur
  static Future<void> error(BuildContext context) async {
    await vibrateIfEnabled(context, _vibrationService.error);
  }
  
  /// Vibre avec impact léger
  static Future<void> lightImpact(BuildContext context) async {
    await vibrateIfEnabled(context, _vibrationService.lightImpact);
  }
  
  /// Vibre avec impact moyen
  static Future<void> mediumImpact(BuildContext context) async {
    await vibrateIfEnabled(context, _vibrationService.mediumImpact);
  }
  
  /// Vibre avec impact fort
  static Future<void> heavyImpact(BuildContext context) async {
    await vibrateIfEnabled(context, _vibrationService.heavyImpact);
  }
}
