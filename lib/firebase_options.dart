import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Configuration Firebase générée pour les plateformes supportées.
///
/// Seule la configuration Android est fournie pour le moment. Les autres
/// plateformes lèvent une [UnsupportedError] afin d'éviter une initialisation
/// partielle.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions is not configured for web.',
      );
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        throw UnsupportedError(
          'DefaultFirebaseOptions has not been configured for ${defaultTargetPlatform.name}.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBczetcKqrSwNTtE7gp90fXGkyEZGrak3I',
    appId: '1:425660710510:android:64b437e78860bcc8bdf07f',
    messagingSenderId: '425660710510',
    projectId: 'mind-bloom-d8fbe',
    storageBucket: 'mind-bloom-d8fbe.firebasestorage.app',
  );
}

