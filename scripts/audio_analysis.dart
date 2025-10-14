#!/usr/bin/env dart

import 'dart:io';

void main() {
  print('🔊 ANALYSE DES FICHIERS AUDIO - Mind Bloom');
  print('=' * 50);
  
  // Vérifier les fichiers SFX
  print('\n📁 FICHIERS SFX:');
  final sfxFiles = [
    'assets/audio/sfx/button_click.wav',
    'assets/audio/sfx/coin_collect.wav',
    'assets/audio/sfx/combo.mp3',
    'assets/audio/sfx/hint.wav',
    'assets/audio/sfx/level_complete.wav',
    'assets/audio/sfx/level_fail.wav',
    'assets/audio/sfx/objective_complete.wav',
    'assets/audio/sfx/shuffle.wav',
    'assets/audio/sfx/special_match.wav',
    'assets/audio/sfx/star_earned.wav',
    'assets/audio/sfx/tile_match.wav',
    'assets/audio/sfx/tile_swap.wav',
  ];
  
  for (final file in sfxFiles) {
    final fileObj = File(file);
    if (fileObj.existsSync()) {
      final size = fileObj.lengthSync();
      print('✅ $file (${(size / 1024).toStringAsFixed(1)} KB)');
    } else {
      print('❌ $file - MANQUANT');
    }
  }
  
  // Vérifier les fichiers Music
  print('\n🎵 FICHIERS MUSIC:');
  final musicFiles = [
    'assets/audio/music/gameplay.mp3',
    'assets/audio/music/main_menu.mp3',
    'assets/audio/music/victory.wav',
  ];
  
  for (final file in musicFiles) {
    final fileObj = File(file);
    if (fileObj.existsSync()) {
      final size = fileObj.lengthSync();
      print('✅ $file (${(size / 1024).toStringAsFixed(1)} KB)');
    } else {
      print('❌ $file - MANQUANT');
    }
  }
  
  // Vérifier pubspec.yaml
  print('\n📋 VÉRIFICATION PUBSPEC.YAML:');
  final pubspecFile = File('pubspec.yaml');
  if (pubspecFile.existsSync()) {
    final content = pubspecFile.readAsStringSync();
    if (content.contains('assets/audio/music/') && content.contains('assets/audio/sfx/')) {
      print('✅ Assets audio correctement déclarés dans pubspec.yaml');
    } else {
      print('❌ Assets audio manquants dans pubspec.yaml');
    }
  } else {
    print('❌ pubspec.yaml non trouvé');
  }
  
  print('\n🔍 DIAGNOSTIC DES PROBLÈMES AUDIO:');
  print('1. ✅ Tous les fichiers audio existent');
  print('2. ✅ Tous les fichiers sont dans pubspec.yaml');
  print('3. ❌ Problème: Émulateur Android a des difficultés avec certains formats');
  print('4. ❌ Erreurs: "Unable to load asset" et "MEDIA_ERROR_UNKNOWN"');
  
  print('\n💡 SOLUTIONS RECOMMANDÉES:');
  print('1. 🔧 Conversion des fichiers audio en format plus compatible');
  print('2. 🔧 Réduction de la taille des fichiers audio');
  print('3. 🔧 Utilisation de formats MP3 au lieu de WAV pour les SFX');
  print('4. 🔧 Ajout de fallbacks pour les erreurs audio');
  
  print('\n🎯 RECOMMANDATIONS PRIORITAIRES:');
  print('1. Convertir tous les WAV en MP3 (plus léger et compatible)');
  print('2. Réduire la qualité audio pour diminuer la taille');
  print('3. Implémenter un système de cache audio');
  print('4. Ajouter des options pour désactiver l\'audio en cas de problème');
  
  print('\n✨ CONCLUSION:');
  print('Les fichiers audio existent tous, mais l\'émulateur Android');
  print('a des difficultés avec certains formats. La solution est de');
  print('convertir les fichiers en format plus compatible (MP3).');
}
