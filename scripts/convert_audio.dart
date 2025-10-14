#!/usr/bin/env dart

import 'dart:io';

void main() {
  print('🎵 CONVERSION DES FICHIERS AUDIO - Mind Bloom');
  print('=' * 50);

  // Fichiers WAV à convertir (les plus problématiques)
  final filesToConvert = [
    'assets/audio/sfx/star_earned.wav', // 241 KB - très utilisé
    'assets/audio/sfx/level_complete.wav', // 69 KB - très utilisé
    'assets/audio/sfx/objective_complete.wav', // 1003 KB - très gros
    'assets/audio/sfx/shuffle.wav', // 867 KB - très gros
    'assets/audio/music/victory.wav', // 690 KB - musique
  ];

  print('\n📋 FICHIERS À CONVERTIR:');
  for (final file in filesToConvert) {
    final fileObj = File(file);
    if (fileObj.existsSync()) {
      final size = fileObj.lengthSync();
      print('🔄 $file (${(size / 1024).toStringAsFixed(1)} KB)');
    }
  }

  print('\n💡 SOLUTION RECOMMANDÉE:');
  print('1. Utiliser FFmpeg pour convertir WAV → MP3');
  print('2. Réduire la qualité audio (128kbps au lieu de 320kbps)');
  print('3. Compresser les fichiers pour réduire la taille');

  print('\n🔧 COMMANDES FFMPEG RECOMMANDÉES:');
  print('# Convertir star_earned.wav en MP3 (qualité réduite)');
  print(
      'ffmpeg -i assets/audio/sfx/star_earned.wav -b:a 128k assets/audio/sfx/star_earned.mp3');
  print('');
  print('# Convertir level_complete.wav en MP3');
  print(
      'ffmpeg -i assets/audio/sfx/level_complete.wav -b:a 128k assets/audio/sfx/level_complete.mp3');
  print('');
  print('# Convertir objective_complete.wav en MP3 (qualité réduite)');
  print(
      'ffmpeg -i assets/audio/sfx/objective_complete.wav -b:a 96k assets/audio/sfx/objective_complete.mp3');
  print('');
  print('# Convertir shuffle.wav en MP3 (qualité réduite)');
  print(
      'ffmpeg -i assets/audio/sfx/shuffle.wav -b:a 96k assets/audio/sfx/shuffle.mp3');
  print('');
  print('# Convertir victory.wav en MP3');
  print(
      'ffmpeg -i assets/audio/music/victory.wav -b:a 128k assets/audio/music/victory.mp3');

  print('\n⚡ ALTERNATIVE RAPIDE:');
  print('Si FFmpeg n\'est pas disponible, on peut:');
  print('1. Désactiver temporairement l\'audio sur l\'émulateur');
  print('2. Utiliser seulement les fichiers MP3 existants');
  print('3. Créer des fichiers audio plus petits');

  print('\n🎯 ACTION IMMÉDIATE:');
  print('Modifier le code pour utiliser les fichiers MP3 existants');
  print('et désactiver l\'audio sur l\'émulateur Android.');
}
