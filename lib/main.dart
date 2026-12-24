import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:mind_bloom/providers/game_provider.dart';
import 'package:mind_bloom/providers/audio_provider.dart';
import 'package:mind_bloom/providers/user_provider.dart';
import 'package:mind_bloom/providers/ad_provider.dart';
import 'package:mind_bloom/providers/collection_provider.dart';
import 'package:mind_bloom/providers/language_provider.dart';
import 'package:mind_bloom/providers/theme_provider.dart';
import 'package:mind_bloom/providers/rewards_provider.dart';
import 'package:mind_bloom/providers/world_provider.dart';
import 'package:mind_bloom/providers/level_provider.dart';
import 'package:mind_bloom/providers/game_progression_provider.dart';
import 'package:mind_bloom/providers/event_provider.dart';
import 'package:mind_bloom/providers/iap_provider.dart';
import 'package:mind_bloom/screens/splash_screen.dart';
import 'package:mind_bloom/generated/l10n/app_localizations.dart';
import 'package:mind_bloom/firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Android 15+: edge-to-edge. Do not set statusBarColor / systemNavigationBarColor —
  // those map to deprecated Window APIs flagged by Play Console on API 35+.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    systemNavigationBarContrastEnforced: false,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));

  await _initializeFirebase();

  // ✅ Initialiser AdMob en arrière-plan pour éviter les ANR
  // Avec le flag OPTIMIZE_INITIALIZATION dans AndroidManifest.xml,
  // l'initialisation se fait automatiquement de manière optimisée
  unawaited(_initializeAdMob());

  runApp(const MindBloomApp());
}

/// Initialise AdMob en arrière-plan
Future<void> _initializeAdMob() async {
  try {
    await MobileAds.instance.initialize();
  } catch (error) {
    // AdMob initialization error handled silently in production
  }
}

Future<void> _initializeFirebase() async {
  if (kIsWeb) {
    return;
  }

  if (defaultTargetPlatform != TargetPlatform.android) {
    // Configuration iOS et autres plateformes à ajouter ultérieurement.
    return;
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Initialiser Firebase Crashlytics
    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };

    // Passer les erreurs non-Flutter à Crashlytics
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };

    // Désactiver Crashlytics en mode debug (optionnel)
    if (kDebugMode) {
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false);
    } else {
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);
    }
  } catch (error) {
    if (kDebugMode) {
      debugPrint('Firebase initialization failed: $error');
    }
  }
}

class MindBloomApp extends StatelessWidget {
  const MindBloomApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => GameProvider()),
        ChangeNotifierProvider(create: (_) => AudioProvider()),
        ChangeNotifierProvider(create: (_) => UserProvider()),
        ChangeNotifierProvider(create: (_) => AdProvider()),
        ChangeNotifierProvider(create: (_) => CollectionProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => RewardsProvider()),
        ChangeNotifierProvider(create: (_) => WorldProvider()),
        ChangeNotifierProvider(create: (_) => LevelProvider()),
        ChangeNotifierProvider(create: (_) => GameProgressionProvider()),
        ChangeNotifierProvider(create: (_) => EventProvider()),
        ChangeNotifierProvider(create: (_) => IapProvider()),
      ],
      child: Consumer2<LanguageProvider, ThemeProvider>(
        builder: (context, languageProvider, themeProvider, child) {
          return MaterialApp(
            title: 'Mind Bloom',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.lightTheme,
            darkTheme: themeProvider.darkTheme,
            themeMode: themeProvider.themeMode,
            locale: languageProvider.currentLocale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('en'), // English
              Locale('fr'), // French
            ],
            home: const AppLifecycleWrapper(
                child: ProviderInitializer(child: SplashScreen())),
            builder: (context, child) {
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.0)),
                child: child!,
              );
            },
          );
        },
      ),
    );
  }
}

class AppLifecycleWrapper extends StatefulWidget {
  final Widget child;

  const AppLifecycleWrapper({super.key, required this.child});

  @override
  State<AppLifecycleWrapper> createState() => _AppLifecycleWrapperState();
}

class _AppLifecycleWrapperState extends State<AppLifecycleWrapper>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // 🔧 CORRECTION: Vérification de vie optimisée
    if (state == AppLifecycleState.resumed) {
      // L'application est revenue au premier plan
      try {
        if (mounted) {
          final userProvider =
              Provider.of<UserProvider>(context, listen: false);
          userProvider.checkLifeRegeneration();
        }
      } catch (e) {
        // Life regeneration error handled silently
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

/// Widget pour initialiser les providers et les connecter
class ProviderInitializer extends StatefulWidget {
  final Widget child;

  const ProviderInitializer({super.key, required this.child});

  @override
  State<ProviderInitializer> createState() => _ProviderInitializerState();
}

class _ProviderInitializerState extends State<ProviderInitializer> {
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _initializeProviders();
  }

  Future<void> _initializeProviders() async {
    try {
      // Initialiser le UserProvider
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      await userProvider.initializeUser();

      if (!mounted) return;

      // Initialiser le WorldProvider et le connecter au UserProvider
      final worldProvider = Provider.of<WorldProvider>(context, listen: false);
      await worldProvider.initialize(userProvider);

      if (!mounted) return;

      // Initialiser le GameProgressionProvider
      final gameProgressionProvider =
          Provider.of<GameProgressionProvider>(context, listen: false);
      gameProgressionProvider.initialize(userProvider, worldProvider);

      if (!mounted) return;

      // Obtenir le CollectionProvider
      final collectionProvider =
          Provider.of<CollectionProvider>(context, listen: false);

      // Connecter les providers
      userProvider.setWorldProvider(worldProvider);
      userProvider.setGameProgressionProvider(gameProgressionProvider);
      userProvider.setCollectionProvider(collectionProvider);
      worldProvider.setGameProgressionProvider(gameProgressionProvider);

      // Initialiser les récompenses quotidiennes / quêtes
      final rewardsProvider =
          Provider.of<RewardsProvider>(context, listen: false);
      await rewardsProvider.initialize();

      if (!mounted) return;

      unawaited(_initializePurchases(userProvider));

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      // Provider initialization error handled gracefully
      // Continue with default state
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    }
  }

  /// Boutique : connectée après l'affichage du jeu. La liaison au service de
  /// facturation occupe le thread principal ; au démarrage, sur un appareil
  /// lent, elle provoquait un ANR et retenait l'écran de chargement.
  Future<void> _initializePurchases(UserProvider userProvider) async {
    await Future<void>.delayed(const Duration(seconds: 5));
    if (!mounted) return;
    try {
      // Lire IapProvider le crée, et ouvre déjà la connexion.
      final iapProvider = Provider.of<IapProvider>(context, listen: false);
      final adProvider = Provider.of<AdProvider>(context, listen: false);
      await iapProvider.initialize(
        onPurchaseSuccess: (productId) async {
          if (productId == IapProducts.removeAds) {
            await adProvider.purchaseAdFree();
          } else {
            final gems = IapProducts.gemsForProduct(productId);
            if (gems > 0) {
              await userProvider.addGems(gems);
            }
          }
        },
      );

      // Restauration silencieuse des non-consommables (remove-ads)
      if (iapProvider.isAvailable && !adProvider.isAdFreePurchased) {
        await iapProvider.restorePurchases();
      }
    } catch (_) {
      // Ignoré : le joueur peut restaurer ses achats depuis les réglages.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return widget.child;
  }
}
