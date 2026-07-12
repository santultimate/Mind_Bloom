import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// IDs produits (à créer aussi dans Play Console / App Store Connect)
class IapProducts {
  static const removeAds = 'mindbloom_remove_ads';
  static const gems100 = 'mindbloom_gems_100';
  static const gems500 = 'mindbloom_gems_500';
  static const gems1200 = 'mindbloom_gems_1200';

  static const Set<String> all = {
    removeAds,
    gems100,
    gems500,
    gems1200,
  };

  static int gemsForProduct(String id) {
    switch (id) {
      case gems100:
        return 100;
      case gems500:
        return 500;
      case gems1200:
        return 1200;
      default:
        return 0;
    }
  }
}

enum IapPurchaseResult {
  success,
  canceled,
  pending,
  unavailable,
  error,
}

class IapProvider extends ChangeNotifier {
  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool _available = false;
  bool _loading = false;
  String? _lastError;
  final Map<String, ProductDetails> _products = {};

  bool get isAvailable => _available;
  bool get isLoading => _loading;
  String? get lastError => _lastError;
  List<ProductDetails> get products => _products.values.toList();

  ProductDetails? product(String id) => _products[id];

  Future<void> Function(String productId)? onPurchaseSuccess;

  Future<void> initialize({
    Future<void> Function(String productId)? onPurchaseSuccess,
  }) async {
    this.onPurchaseSuccess = onPurchaseSuccess;

    if (kIsWeb) {
      _available = false;
      notifyListeners();
      return;
    }

    _available = await _iap.isAvailable();
    if (!_available) {
      notifyListeners();
      return;
    }

    _subscription = _iap.purchaseStream.listen(
      _onPurchaseUpdates,
      onError: (Object e) {
        _lastError = e.toString();
        notifyListeners();
      },
    );

    await loadProducts();
  }

  Future<void> loadProducts() async {
    if (!_available) return;
    _loading = true;
    notifyListeners();

    try {
      final response = await _iap.queryProductDetails(IapProducts.all);
      _products
        ..clear()
        ..addEntries(
          response.productDetails.map((p) => MapEntry(p.id, p)),
        );
      if (response.notFoundIDs.isNotEmpty && kDebugMode) {
        debugPrint('IAP products not found: ${response.notFoundIDs}');
      }
      _lastError = null;
    } catch (e) {
      _lastError = e.toString();
    }

    _loading = false;
    notifyListeners();
  }

  Future<IapPurchaseResult> buy(String productId) async {
    if (!_available) return IapPurchaseResult.unavailable;

    final details = _products[productId];
    if (details == null) {
      await loadProducts();
      if (!_products.containsKey(productId)) {
        return IapPurchaseResult.unavailable;
      }
    }

    final product = _products[productId]!;
    final param = PurchaseParam(productDetails: product);

    try {
      final isConsumable = productId != IapProducts.removeAds;
      final ok = isConsumable
          ? await _iap.buyConsumable(purchaseParam: param)
          : await _iap.buyNonConsumable(purchaseParam: param);
      return ok ? IapPurchaseResult.pending : IapPurchaseResult.error;
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
      return IapPurchaseResult.error;
    }
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await onPurchaseSuccess?.call(purchase.productID);
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          break;
        case PurchaseStatus.error:
          _lastError = purchase.error?.message ?? 'Purchase error';
          notifyListeners();
          break;
        case PurchaseStatus.canceled:
          break;
        case PurchaseStatus.pending:
          break;
      }
    }
  }

  Future<void> restorePurchases() async {
    if (!_available) {
      _lastError = 'Store unavailable';
      notifyListeners();
      return;
    }
    _loading = true;
    _lastError = null;
    notifyListeners();
    try {
      await _iap.restorePurchases();
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
