/// ============================================================
/// FlixBay - Intégration Riverpod
/// ============================================================
/// Alternative à Provider. Ajoute dans pubspec.yaml :
///   flutter_riverpod: ^2.5.1
///   (ou riverpod: ^2.5.1 + flutter_riverpod)
/// ============================================================

import '../../providers/data.dart';
import '../../providers/session.dart';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'subscription_models.dart';
import 'subscription_service.dart';
import 'payment_service.dart';

/// Provider du service d'abonnement (singleton logique)
final subscriptionServiceProvider = Provider<SubscriptionService>((ref) {
  return subscriptionService;
});

/// Provider du service de paiement
final paymentServiceProvider = Provider<PaymentService>((ref) {
  return PaymentService();
});

/// État observable de l'abonnement
class SubscriptionState {
  final SubscriptionInfo info;
  final bool isLoading;
  final String? error;

  const SubscriptionState({
    required this.info,
    this.isLoading = false,
    this.error,
  });

  SubscriptionPlan get plan =>
      info.isValid ? info.plan : SubscriptionPlan.free;

  bool get isPremium => plan == SubscriptionPlan.premium;
  bool get isStandardOrHigher =>
      plan == SubscriptionPlan.standard || plan == SubscriptionPlan.premium;

  SubscriptionState copyWith({
    SubscriptionInfo? info,
    bool? isLoading,
    String? error,
  }) {
    return SubscriptionState(
      info: info ?? this.info,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

/// Notifier Riverpod
class SubscriptionNotifier extends StateNotifier<SubscriptionState> {
  final SubscriptionService _service;
  final PaymentService _paymentService;

  SubscriptionNotifier(this._service, this._paymentService)
      : super(SubscriptionState(info: _restore(_service)));

  /// Relit l'abonnement enregistré sur l'appareil (Hive, boîte « app »).
  static SubscriptionInfo _restore(SubscriptionService service) {
    try {
      final raw = Hive.box('app').get('subscription');
      if (raw is String) {
        final info = SubscriptionInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        service.updateSubscription(info);
        return info;
      }
    } catch (_) {}
    return service.current;
  }

  bool canAccess(ContentType type) => _service.canAccess(type);

  String accessDeniedMessage(ContentType type) =>
      _service.getAccessDeniedMessage(type);

  List<String> get unlockedFeatures => _service.getUnlockedFeatures();

  void activateSubscription(SubscriptionInfo info) {
    _service.updateSubscription(info);
    Hive.box('app').put('subscription', jsonEncode(info.toJson()));
    state = state.copyWith(info: info, isLoading: false, error: null);
  }

  /// Aligne l'abonnement local sur celui enregistré par le serveur sur le compte.
  void applyServer(Map<String, dynamic> j) {
    final plan = '${j['plan']}';
    final end = DateTime.tryParse('${j['endsAt']}')?.toLocal();
    if (plan == 'free' || end == null || !end.isAfter(DateTime.now())) {
      resetToFree();
      return;
    }
    activateSubscription(SubscriptionInfo(
      plan: plan == 'premium' ? SubscriptionPlan.premium : SubscriptionPlan.standard,
      startDate: DateTime.now(),
      endDate: end,
      isActive: true,
    ));
  }

  void resetToFree() {
    _service.resetToFree();
    Hive.box('app').delete('subscription');
    state = state.copyWith(info: SubscriptionInfo.free(), isLoading: false, error: null);
  }

  Future<PaymentResult> pay({
    required SubscriptionPlan plan,
    required MobileMoneyProvider provider,
    required String phoneNumber,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    final result = await _paymentService.payForPlan(
      plan: plan,
      provider: provider,
      phoneNumber: phoneNumber,
    );
    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<PaymentResult> verifyPayment(String transactionId) async {
    state = state.copyWith(isLoading: true, error: null);
    final result = await _paymentService.checkPaymentStatus(transactionId);

    if (result.isSuccess && result.plan != null) {
      final now = DateTime.now();
      activateSubscription(
        SubscriptionInfo(
          plan: result.plan!,
          startDate: now,
          endDate: now.add(const Duration(days: 30)),
          isActive: true,
          transactionId: result.transactionId,
          paymentMethod: result.provider?.displayName,
        ),
      );
    } else {
      state = state.copyWith(
        isLoading: false,
        error: result.errorMessage,
      );
    }
    return result;
  }
}

/// Message affiché dans « Mon compte » quand l'abonnement est déjà utilisé sur trop d'appareils.
final deviceLimitProvider = StateProvider<String?>((ref) => null);

/// Synchronise l'abonnement avec le serveur : à l'ouverture de l'appli et à chaque connexion ou déconnexion.
/// Déconnecté : gratuit. Hors ligne : on garde la dernière valeur connue.
final subscriptionSyncProvider = FutureProvider<void>((ref) async {
  final token = ref.watch(sessionProvider)?.token;
  final notifier = ref.read(subscriptionProvider.notifier);
  if (token == null || token.isEmpty) {
    notifier.resetToFree();
    return;
  }
  final j = await ref.read(apiProvider).mySubscription();
  if (j == null) return;
  notifier.applyServer(j);
  final dev = j['devices'];
  final max = dev is Map ? dev['max'] : 2;
  ref.read(deviceLimitProvider.notifier).state = j['deviceBlocked'] == true
      ? 'Cet abonnement est déjà utilisé sur $max appareils. Sur cet appareil, vous restez en compte gratuit.'
      : null;
});

/// Provider principal à utiliser dans l'UI
final subscriptionProvider =
    StateNotifierProvider<SubscriptionNotifier, SubscriptionState>((ref) {
  return SubscriptionNotifier(
    ref.watch(subscriptionServiceProvider),
    ref.watch(paymentServiceProvider),
  );
});

/// ============================================================
/// Exemple d'utilisation
/// ============================================================
///
/// void main() {
///   runApp(
///     const ProviderScope(
///       child: MyApp(),
///     ),
///   );
/// }
///
/// // Dans un ConsumerWidget / Consumer :
/// final sub = ref.watch(subscriptionProvider);
/// if (!sub.canAccess via notifier) { ... }
///
/// // Accès aux méthodes :
/// ref.read(subscriptionProvider.notifier).canAccess(ContentType.tv);
/// ============================================================
