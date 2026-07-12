import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:mind_bloom/providers/ad_provider.dart';

class BannerAdWidget extends StatefulWidget {
  final String placement; // 'home', 'level_select', 'level_complete', 'shop'
  final double? height;
  final EdgeInsets? margin;

  const BannerAdWidget({
    super.key,
    required this.placement,
    this.height,
    this.margin,
  });

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isAdLoaded = false;
  bool _isAdFailed = false;

  @override
  void initState() {
    super.initState();
    // Après le premier frame pour avoir un MediaQuery fiable (adaptive)
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBannerAd());
  }

  Future<void> _loadBannerAd() async {
    if (!mounted) return;

    final adProvider = Provider.of<AdProvider>(context, listen: false);

    if (!adProvider.adsEnabled) {
      setState(() => _isAdFailed = true);
      return;
    }

    // Une seule bannière : load → show (pas de create/dispose fantôme)
    AdSize size = AdSize.banner;
    try {
      final width = MediaQuery.sizeOf(context).width.truncate();
      final adaptive = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
        width,
      );
      if (adaptive != null) size = adaptive;
    } catch (_) {
      // Fallback AdSize.banner
    }

    if (!mounted) return;

    _bannerAd = adProvider.createBannerAd(
      size: size,
      onLoaded: () {
        if (mounted) {
          setState(() {
            _isAdLoaded = true;
            _isAdFailed = false;
          });
        }
      },
      onFailed: (_) {
        if (mounted) {
          setState(() {
            _isAdFailed = true;
            _isAdLoaded = false;
          });
        }
      },
    );
    await _bannerAd?.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    _bannerAd = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AdProvider>(
      builder: (context, adProvider, child) {
        if (!adProvider.adsEnabled) {
          return const SizedBox.shrink();
        }

        if (_isAdFailed) {
          return _buildPlaceholder();
        }

        if (!_isAdLoaded || _bannerAd == null) {
          return _buildLoadingPlaceholder();
        }

        final adHeight = _bannerAd!.size.height.toDouble();
        return Container(
          width: double.infinity,
          height: widget.height ?? adHeight,
          margin: widget.margin ?? const EdgeInsets.all(8),
          alignment: Alignment.center,
          child: SizedBox(
            width: _bannerAd!.size.width.toDouble(),
            height: adHeight,
            child: AdWidget(ad: _bannerAd!),
          ),
        );
      },
    );
  }

  Widget _buildLoadingPlaceholder() {
    return SizedBox(
      width: double.infinity,
      height: widget.height ?? 50,
      // Pas de placeholder décoratif : évite de « réserver » sans impression
    );
  }

  Widget _buildPlaceholder() {
    return SizedBox(
      width: double.infinity,
      height: 0,
    );
  }
}

// Widget spécialisé pour l'écran d'accueil
class HomeBannerAd extends StatelessWidget {
  const HomeBannerAd({super.key});

  @override
  Widget build(BuildContext context) {
    return const BannerAdWidget(
      placement: 'home',
      height: 60,
      margin: EdgeInsets.fromLTRB(16, 8, 16, 16),
    );
  }
}

// Widget spécialisé pour la sélection de niveau
class LevelSelectBannerAd extends StatelessWidget {
  const LevelSelectBannerAd({super.key});

  @override
  Widget build(BuildContext context) {
    return const BannerAdWidget(
      placement: 'level_select',
      height: 50,
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    );
  }
}

// Widget spécialisé pour la fin de niveau
class LevelCompleteBannerAd extends StatelessWidget {
  const LevelCompleteBannerAd({super.key});

  @override
  Widget build(BuildContext context) {
    return const BannerAdWidget(
      placement: 'level_complete',
      height: 50,
      margin: EdgeInsets.fromLTRB(16, 16, 16, 8),
    );
  }
}

// Widget spécialisé pour la boutique
class ShopBannerAd extends StatelessWidget {
  const ShopBannerAd({super.key});

  @override
  Widget build(BuildContext context) {
    return const BannerAdWidget(
      placement: 'shop',
      height: 50,
      margin: EdgeInsets.fromLTRB(16, 8, 16, 16),
    );
  }
}
