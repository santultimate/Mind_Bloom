import 'package:mind_bloom/models/tile.dart';

enum SpecialCombinationType {
  horizontal, // 3+ en ligne horizontale
  vertical, // 3+ en ligne verticale
  lShape, // Forme en L
  tShape, // Forme en T
  plusShape, // Forme en +
  fiveInLine, // 5 en ligne (power-up)
  cross, // Croix (power-up)
}

class SpecialCombination {
  final SpecialCombinationType type;
  final List<Tile> tiles;
  final int scoreMultiplier;
  final String description;

  SpecialCombination({
    required this.type,
    required this.tiles,
    required this.scoreMultiplier,
    required this.description,
  });

  // Calculer le score de base
  int get baseScore => tiles.length * 100;

  // Calculer le score avec multiplicateur
  int get totalScore => (baseScore * scoreMultiplier).round();

  // Vérifier si c'est un power-up
  bool get isPowerUp =>
      type == SpecialCombinationType.fiveInLine ||
      type == SpecialCombinationType.cross;

  // Obtenir le type de power-up généré
  PowerUpType? get powerUpType {
    switch (type) {
      case SpecialCombinationType.fiveInLine:
        return PowerUpType.colorBomb;
      case SpecialCombinationType.cross:
        return PowerUpType.crossBomb;
      case SpecialCombinationType.horizontal:
        return tiles.length >= 4 ? PowerUpType.lineHorizontal : null;
      case SpecialCombinationType.vertical:
        return tiles.length >= 4 ? PowerUpType.lineVertical : null;
      case SpecialCombinationType.lShape:
      case SpecialCombinationType.tShape:
      case SpecialCombinationType.plusShape:
        return PowerUpType.crossBomb;
    }
  }
}

enum PowerUpType {
  lineHorizontal, // Efface toute la ligne
  lineVertical, // Efface toute la colonne
  crossBomb, // Efface ligne + colonne
  colorBomb, // Efface toutes les tuiles d'une couleur
}

class PowerUp {
  final PowerUpType type;
  final Tile? targetTile; // Tuile cible pour certains power-ups
  final int radius; // Rayon d'effet

  PowerUp({
    required this.type,
    this.targetTile,
    this.radius = 1,
  });

  // Obtenir la description du power-up
  String get description {
    switch (type) {
      case PowerUpType.lineHorizontal:
        return 'Bombe ligne';
      case PowerUpType.lineVertical:
        return 'Bombe colonne';
      case PowerUpType.crossBomb:
        return 'Bombe croix';
      case PowerUpType.colorBomb:
        return 'Bombe couleur';
    }
  }

  // Obtenir l'icône du power-up
  String get icon {
    switch (type) {
      case PowerUpType.lineHorizontal:
        return '➡️';
      case PowerUpType.lineVertical:
        return '⬇️';
      case PowerUpType.crossBomb:
        return '✖️';
      case PowerUpType.colorBomb:
        return '🌈';
    }
  }
}
