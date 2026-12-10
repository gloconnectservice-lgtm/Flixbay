/// ============================================================
/// FlixBay - Service de paiement Mobile Money (version complète)
/// ============================================================
/// Opérateurs supportés :
///   - Orange Money
///   - Moov Money
///   - Wave
///   - MTN Mobile Money (MoMo)
///
/// Architecture :
///   1. Interface abstraite MobileMoneyGateway
///   2. Une implémentation par opérateur (structure réelle des appels API)
///   3. Un gateway unifié qui route vers le bon opérateur
///   4. PaymentService = façade utilisée par l'UI
///
/// IMPORTANT – « Branchement réel » :
///   Les classes ci-dessous contiennent la structure RÉELLE des appels
///   (URLs, headers, body, flux de confirmation).
///   Pour qu'elles fonctionnent en production il faut :
///     • Un compte marchand chez chaque opérateur
///     • Les clés API / secrets (à stocker côté BACKEND, jamais dans l'app)
///     • Un backend qui signe les requêtes et reçoit les webhooks
///   Sans ces éléments, le code utilise le mode simulation
///   (MobileMoneyConfig.useRealApis = false).
/// ============================================================

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'subscription_models.dart';

// ---------------------------------------------------------------------------
// Enums & modèles
// ---------------------------------------------------------------------------

enum MobileMoneyProvider {
  orangeMoney,
  moovMoney,
  wave,
  mtnMomo,
}

extension MobileMoneyProviderX on MobileMoneyProvider {
  String get displayName {
    switch (this) {
      case MobileMoneyProvider.orangeMoney:
        return 'Orange Money';
      case MobileMoneyProvider.moovMoney:
        return 'Moov Money';
      case MobileMoneyProvider.wave:
        return 'Wave';
      case MobileMoneyProvider.mtnMomo:
        return 'MTN Mobile Money';
    }
  }

  String get shortCode {
    switch (this) {
      case MobileMoneyProvider.orangeMoney:
        return 'OM';
      case MobileMoneyProvider.moovMoney:
        return 'MOOV';
      case MobileMoneyProvider.wave:
        return 'WAVE';
      case MobileMoneyProvider.mtnMomo:
        return 'MTN';
    }
  }

  String get iconAsset {
    switch (this) {
      case MobileMoneyProvider.orangeMoney:
        return 'assets/payments/orange_money.png';
      case MobileMoneyProvider.moovMoney:
        return 'assets/payments/moov_money.png';
      case MobileMoneyProvider.wave:
        return 'assets/payments/wave.png';
      case MobileMoneyProvider.mtnMomo:
        return 'assets/payments/mtn_momo.png';
    }
  }
}

enum PaymentStatus {
  idle,
  initiating,
  pendingUserConfirmation,
  processing,
  success,
  failed,
  cancelled,
}

class PaymentResult {
  final PaymentStatus status;
  final String? transactionId;
  final String? operatorReference;
  final String? errorMessage;
  final MobileMoneyProvider? provider;
  final SubscriptionPlan? plan;
  final int? amount;

  const PaymentResult({
    required this.status,
    this.transactionId,
    this.operatorReference,
    this.errorMessage,
    this.provider,
    this.plan,
    this.amount,
  });

  bool get isSuccess => status == PaymentStatus.success;
  bool get isFailed => status == PaymentStatus.failed;
  bool get isPending =>
      status == PaymentStatus.pendingUserConfirmation ||
      status == PaymentStatus.processing ||
      status == PaymentStatus.initiating;

  factory PaymentResult.success({
    required String transactionId,
    required MobileMoneyProvider provider,
    required SubscriptionPlan plan,
    required int amount,
    String? operatorReference,
  }) {
    return PaymentResult(
      status: PaymentStatus.success,
      transactionId: transactionId,
      operatorReference: operatorReference,
      provider: provider,
      plan: plan,
      amount: amount,
    );
  }

  factory PaymentResult.failed(String message) {
    return PaymentResult(
      status: PaymentStatus.failed,
      errorMessage: message,
    );
  }

  factory PaymentResult.cancelled() {
    return const PaymentResult(status: PaymentStatus.cancelled);
  }
}

class PaymentRequest {
  final SubscriptionPlan plan;
  final int amount;
  final String currency;
  final MobileMoneyProvider provider;
  final String phoneNumber;
  final String? customerName;
  final String? customerEmail;
  final String? externalId;

  const PaymentRequest({
    required this.plan,
    required this.amount,
    required this.currency,
    required this.provider,
    required this.phoneNumber,
    this.customerName,
    this.customerEmail,
    this.externalId,
  });
}

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

class MobileMoneyConfig {
  /// Passe à true UNIQUEMENT quand tu as les vraies clés + un backend.
  static const bool useRealApis = false;

  // ---- Orange Money ----
  static const String orangeBaseUrl = 'https://api.orange.com/orange-money-webpay';
  static const String orangeMerchantKey = 'YOUR_ORANGE_MERCHANT_KEY';
  static const String orangeReturnUrl = 'https://ton-backend.com/payments/orange/callback';
  static const String orangeCancelUrl = 'https://ton-backend.com/payments/orange/cancel';
  static const String orangeNotifUrl = 'https://ton-backend.com/payments/orange/notify';

  // ---- Moov Money ----
  static const String moovBaseUrl = 'https://api.moov-africa.com';
  static const String moovApiKey = 'YOUR_MOOV_API_KEY';
  static const String moovMerchantId = 'YOUR_MOOV_MERCHANT_ID';

  // ---- Wave ----
  static const String waveBaseUrl = 'https://api.wave.com';
  static const String waveApiKey = 'YOUR_WAVE_API_KEY';
  static const String waveWebhookSecret = 'YOUR_WAVE_WEBHOOK_SECRET';

  // ---- MTN Mobile Money (MoMo API) ----
  // Doc : https://momodeveloper.mtn.com
  static const String mtnBaseUrl = 'https://sandbox.momodeveloper.mtn.com';
  static const String mtnSubscriptionKey = 'YOUR_MTN_SUBSCRIPTION_KEY';
  static const String mtnApiUser = 'YOUR_MTN_API_USER';
  static const String mtnApiKey = 'YOUR_MTN_API_KEY';
  static const String mtnTargetEnvironment = 'sandbox'; // ou mtnci, mtngo...
  static const String mtnCallbackUrl = 'https://ton-backend.com/payments/mtn/callback';
}

// ---------------------------------------------------------------------------
// Interface
// ---------------------------------------------------------------------------

abstract class MobileMoneyGateway {
  Future<PaymentResult> initiatePayment(PaymentRequest request);
  Future<PaymentResult> checkStatus(String transactionId);
  Future<bool> cancelTransaction(String transactionId);
}

// ---------------------------------------------------------------------------
// Orange Money
// ---------------------------------------------------------------------------

class OrangeMoneyGateway implements MobileMoneyGateway {
  @override
  Future<PaymentResult> initiatePayment(PaymentRequest request) async {
    if (!MobileMoneyConfig.useRealApis) return _simulate(request);

    try {
      final orderId = request.externalId ??
          'FLIX_${DateTime.now().millisecondsSinceEpoch}';

      final body = {
        'merchant_key': MobileMoneyConfig.orangeMerchantKey,
        'currency': request.currency,
        'order_id': orderId,
        'amount': request.amount,
        'return_url': MobileMoneyConfig.orangeReturnUrl,
        'cancel_url': MobileMoneyConfig.orangeCancelUrl,
        'notif_url': MobileMoneyConfig.orangeNotifUrl,
        'lang': 'fr',
        'reference': orderId,
      };

      final response = await http.post(
        Uri.parse('${MobileMoneyConfig.orangeBaseUrl}/v1/webpayment'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final payToken = data['pay_token'] as String?;
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: payToken ?? orderId,
          provider: MobileMoneyProvider.orangeMoney,
          plan: request.plan,
          amount: request.amount,
        );
      }
      return PaymentResult.failed(
        'Orange Money : ${response.statusCode} – ${response.body}',
      );
    } catch (e) {
      return PaymentResult.failed('Orange Money erreur : $e');
    }
  }

  @override
  Future<PaymentResult> checkStatus(String transactionId) async {
    if (!MobileMoneyConfig.useRealApis) return _simulateCheck(transactionId);

    try {
      final response = await http.get(
        Uri.parse(
          '${MobileMoneyConfig.orangeBaseUrl}/v1/webpayment/$transactionId',
        ),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final status = data['status'] as String?;
        if (status == 'SUCCESS' || status == 'SUCCESSFUL') {
          return PaymentResult.success(
            transactionId: transactionId,
            provider: MobileMoneyProvider.orangeMoney,
            plan: SubscriptionPlan.standard,
            amount: data['amount'] as int? ?? 0,
            operatorReference: data['txnid'] as String?,
          );
        }
        if (status == 'FAILED' || status == 'EXPIRED') {
          return PaymentResult.failed('Paiement Orange refusé ou expiré');
        }
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: transactionId,
          provider: MobileMoneyProvider.orangeMoney,
        );
      }
      return PaymentResult.failed('Impossible de vérifier le statut Orange');
    } catch (e) {
      return PaymentResult.failed('Erreur vérification Orange : $e');
    }
  }

  @override
  Future<bool> cancelTransaction(String transactionId) async => true;

  Future<PaymentResult> _simulate(PaymentRequest r) async {
    await Future.delayed(const Duration(milliseconds: 700));
    return PaymentResult(
      status: PaymentStatus.pendingUserConfirmation,
      transactionId: 'OM_SIM_${DateTime.now().millisecondsSinceEpoch}',
      provider: MobileMoneyProvider.orangeMoney,
      plan: r.plan,
      amount: r.amount,
    );
  }

  Future<PaymentResult> _simulateCheck(String txId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return PaymentResult.success(
      transactionId: txId,
      provider: MobileMoneyProvider.orangeMoney,
      plan: SubscriptionPlan.standard,
      amount: 300,
      operatorReference: 'OM_REF_$txId',
    );
  }
}

// ---------------------------------------------------------------------------
// Moov Money
// ---------------------------------------------------------------------------

class MoovMoneyGateway implements MobileMoneyGateway {
  @override
  Future<PaymentResult> initiatePayment(PaymentRequest request) async {
    if (!MobileMoneyConfig.useRealApis) return _simulate(request);

    try {
      final body = {
        'amount': request.amount,
        'currency': request.currency,
        'customer_phone': request.phoneNumber,
        'merchant_id': MobileMoneyConfig.moovMerchantId,
        'external_id': request.externalId ??
            'FLIX_${DateTime.now().millisecondsSinceEpoch}',
        'description': 'Abonnement FlixBay ${request.plan.name}',
      };

      final response = await http.post(
        Uri.parse('${MobileMoneyConfig.moovBaseUrl}/v1/payments'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${MobileMoneyConfig.moovApiKey}',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: data['transaction_id'] as String? ?? data['id'] as String?,
          provider: MobileMoneyProvider.moovMoney,
          plan: request.plan,
          amount: request.amount,
        );
      }
      return PaymentResult.failed(
        'Moov Money : ${response.statusCode} – ${response.body}',
      );
    } catch (e) {
      return PaymentResult.failed('Moov Money erreur : $e');
    }
  }

  @override
  Future<PaymentResult> checkStatus(String transactionId) async {
    if (!MobileMoneyConfig.useRealApis) return _simulateCheck(transactionId);

    try {
      final response = await http.get(
        Uri.parse('${MobileMoneyConfig.moovBaseUrl}/v1/payments/$transactionId'),
        headers: {'Authorization': 'Bearer ${MobileMoneyConfig.moovApiKey}'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final status = (data['status'] as String?)?.toUpperCase();
        if (status == 'SUCCESS' || status == 'SUCCESSFUL') {
          return PaymentResult.success(
            transactionId: transactionId,
            provider: MobileMoneyProvider.moovMoney,
            plan: SubscriptionPlan.standard,
            amount: data['amount'] as int? ?? 0,
            operatorReference: data['operator_ref'] as String?,
          );
        }
        if (status == 'FAILED') {
          return PaymentResult.failed('Paiement Moov refusé');
        }
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: transactionId,
          provider: MobileMoneyProvider.moovMoney,
        );
      }
      return PaymentResult.failed('Impossible de vérifier le statut Moov');
    } catch (e) {
      return PaymentResult.failed('Erreur vérification Moov : $e');
    }
  }

  @override
  Future<bool> cancelTransaction(String transactionId) async => true;

  Future<PaymentResult> _simulate(PaymentRequest r) async {
    await Future.delayed(const Duration(milliseconds: 700));
    return PaymentResult(
      status: PaymentStatus.pendingUserConfirmation,
      transactionId: 'MOOV_SIM_${DateTime.now().millisecondsSinceEpoch}',
      provider: MobileMoneyProvider.moovMoney,
      plan: r.plan,
      amount: r.amount,
    );
  }

  Future<PaymentResult> _simulateCheck(String txId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return PaymentResult.success(
      transactionId: txId,
      provider: MobileMoneyProvider.moovMoney,
      plan: SubscriptionPlan.standard,
      amount: 300,
      operatorReference: 'MOOV_REF_$txId',
    );
  }
}

// ---------------------------------------------------------------------------
// Wave
// ---------------------------------------------------------------------------

class WaveGateway implements MobileMoneyGateway {
  @override
  Future<PaymentResult> initiatePayment(PaymentRequest request) async {
    if (!MobileMoneyConfig.useRealApis) return _simulate(request);

    try {
      final body = {
        'amount': '${request.amount}',
        'currency': request.currency,
        'error_url': 'https://ton-backend.com/payments/wave/error',
        'success_url': 'https://ton-backend.com/payments/wave/success',
        'client_reference': request.externalId ??
            'FLIX_${DateTime.now().millisecondsSinceEpoch}',
      };

      final response = await http.post(
        Uri.parse('${MobileMoneyConfig.waveBaseUrl}/v1/checkout/sessions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${MobileMoneyConfig.waveApiKey}',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: data['id'] as String?,
          provider: MobileMoneyProvider.wave,
          plan: request.plan,
          amount: request.amount,
        );
      }
      return PaymentResult.failed(
        'Wave : ${response.statusCode} – ${response.body}',
      );
    } catch (e) {
      return PaymentResult.failed('Wave erreur : $e');
    }
  }

  @override
  Future<PaymentResult> checkStatus(String transactionId) async {
    if (!MobileMoneyConfig.useRealApis) return _simulateCheck(transactionId);

    try {
      final response = await http.get(
        Uri.parse(
          '${MobileMoneyConfig.waveBaseUrl}/v1/checkout/sessions/$transactionId',
        ),
        headers: {'Authorization': 'Bearer ${MobileMoneyConfig.waveApiKey}'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final status = data['checkout_status'] as String?;
        if (status == 'complete') {
          return PaymentResult.success(
            transactionId: transactionId,
            provider: MobileMoneyProvider.wave,
            plan: SubscriptionPlan.standard,
            amount: int.tryParse(data['amount']?.toString() ?? '0') ?? 0,
            operatorReference: data['transaction_id'] as String?,
          );
        }
        if (status == 'expired' || status == 'cancelled') {
          return PaymentResult.failed('Session Wave expirée ou annulée');
        }
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: transactionId,
          provider: MobileMoneyProvider.wave,
        );
      }
      return PaymentResult.failed('Impossible de vérifier le statut Wave');
    } catch (e) {
      return PaymentResult.failed('Erreur vérification Wave : $e');
    }
  }

  @override
  Future<bool> cancelTransaction(String transactionId) async => true;

  Future<PaymentResult> _simulate(PaymentRequest r) async {
    await Future.delayed(const Duration(milliseconds: 700));
    return PaymentResult(
      status: PaymentStatus.pendingUserConfirmation,
      transactionId: 'WAVE_SIM_${DateTime.now().millisecondsSinceEpoch}',
      provider: MobileMoneyProvider.wave,
      plan: r.plan,
      amount: r.amount,
    );
  }

  Future<PaymentResult> _simulateCheck(String txId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return PaymentResult.success(
      transactionId: txId,
      provider: MobileMoneyProvider.wave,
      plan: SubscriptionPlan.standard,
      amount: 300,
      operatorReference: 'WAVE_REF_$txId',
    );
  }
}

// ---------------------------------------------------------------------------
// MTN Mobile Money (MoMo Collection API)
// ---------------------------------------------------------------------------

class MtnMomoGateway implements MobileMoneyGateway {
  Future<String?> _getAccessToken() async {
    if (!MobileMoneyConfig.useRealApis) return 'SIMULATED_TOKEN';

    final credentials = base64Encode(
      utf8.encode(
        '${MobileMoneyConfig.mtnApiUser}:${MobileMoneyConfig.mtnApiKey}',
      ),
    );

    final response = await http.post(
      Uri.parse('${MobileMoneyConfig.mtnBaseUrl}/collection/token/'),
      headers: {
        'Authorization': 'Basic $credentials',
        'Ocp-Apim-Subscription-Key': MobileMoneyConfig.mtnSubscriptionKey,
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['access_token'] as String?;
    }
    return null;
  }

  @override
  Future<PaymentResult> initiatePayment(PaymentRequest request) async {
    if (!MobileMoneyConfig.useRealApis) return _simulate(request);

    try {
      final token = await _getAccessToken();
      if (token == null) {
        return PaymentResult.failed('Impossible d\'obtenir le token MTN');
      }

      final referenceId = request.externalId ??
          'FLIX-${DateTime.now().millisecondsSinceEpoch}';

      final body = {
        'amount': '${request.amount}',
        'currency': request.currency,
        'externalId': referenceId,
        'payer': {
          'partyIdType': 'MSISDN',
          'partyId': request.phoneNumber.replaceAll(RegExp(r'\D'), ''),
        },
        'payerMessage': 'Abonnement FlixBay',
        'payeeNote': 'FlixBay ${request.plan.name}',
      };

      final response = await http.post(
        Uri.parse(
          '${MobileMoneyConfig.mtnBaseUrl}/collection/v1_0/requesttopay',
        ),
        headers: {
          'Authorization': 'Bearer $token',
          'X-Reference-Id': referenceId,
          'X-Target-Environment': MobileMoneyConfig.mtnTargetEnvironment,
          'Ocp-Apim-Subscription-Key': MobileMoneyConfig.mtnSubscriptionKey,
          'Content-Type': 'application/json',
          'X-Callback-Url': MobileMoneyConfig.mtnCallbackUrl,
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 202) {
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: referenceId,
          provider: MobileMoneyProvider.mtnMomo,
          plan: request.plan,
          amount: request.amount,
        );
      }

      return PaymentResult.failed(
        'MTN MoMo : ${response.statusCode} – ${response.body}',
      );
    } catch (e) {
      return PaymentResult.failed('MTN MoMo erreur : $e');
    }
  }

  @override
  Future<PaymentResult> checkStatus(String transactionId) async {
    if (!MobileMoneyConfig.useRealApis) return _simulateCheck(transactionId);

    try {
      final token = await _getAccessToken();
      if (token == null) {
        return PaymentResult.failed('Token MTN indisponible');
      }

      final response = await http.get(
        Uri.parse(
          '${MobileMoneyConfig.mtnBaseUrl}/collection/v1_0/requesttopay/$transactionId',
        ),
        headers: {
          'Authorization': 'Bearer $token',
          'X-Target-Environment': MobileMoneyConfig.mtnTargetEnvironment,
          'Ocp-Apim-Subscription-Key': MobileMoneyConfig.mtnSubscriptionKey,
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final status = data['status'] as String?;

        if (status == 'SUCCESSFUL') {
          return PaymentResult.success(
            transactionId: transactionId,
            provider: MobileMoneyProvider.mtnMomo,
            plan: SubscriptionPlan.standard,
            amount: int.tryParse(data['amount']?.toString() ?? '0') ?? 0,
            operatorReference: data['financialTransactionId'] as String?,
          );
        }
        if (status == 'FAILED') {
          return PaymentResult.failed(
            data['reason'] as String? ?? 'Paiement MTN échoué',
          );
        }
        return PaymentResult(
          status: PaymentStatus.pendingUserConfirmation,
          transactionId: transactionId,
          provider: MobileMoneyProvider.mtnMomo,
        );
      }
      return PaymentResult.failed('Impossible de vérifier le statut MTN');
    } catch (e) {
      return PaymentResult.failed('Erreur vérification MTN : $e');
    }
  }

  @override
  Future<bool> cancelTransaction(String transactionId) async => true;

  Future<PaymentResult> _simulate(PaymentRequest r) async {
    await Future.delayed(const Duration(milliseconds: 700));
    return PaymentResult(
      status: PaymentStatus.pendingUserConfirmation,
      transactionId: 'MTN_SIM_${DateTime.now().millisecondsSinceEpoch}',
      provider: MobileMoneyProvider.mtnMomo,
      plan: r.plan,
      amount: r.amount,
    );
  }

  Future<PaymentResult> _simulateCheck(String txId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return PaymentResult.success(
      transactionId: txId,
      provider: MobileMoneyProvider.mtnMomo,
      plan: SubscriptionPlan.standard,
      amount: 300,
      operatorReference: 'MTN_REF_$txId',
    );
  }
}

// ---------------------------------------------------------------------------
// Gateway unifié
// ---------------------------------------------------------------------------

class UnifiedMobileMoneyGateway implements MobileMoneyGateway {
  final Map<MobileMoneyProvider, MobileMoneyGateway> _gateways = {
    MobileMoneyProvider.orangeMoney: OrangeMoneyGateway(),
    MobileMoneyProvider.moovMoney: MoovMoneyGateway(),
    MobileMoneyProvider.wave: WaveGateway(),
    MobileMoneyProvider.mtnMomo: MtnMomoGateway(),
  };

  MobileMoneyGateway _for(MobileMoneyProvider provider) =>
      _gateways[provider]!;

  @override
  Future<PaymentResult> initiatePayment(PaymentRequest request) {
    return _for(request.provider).initiatePayment(request);
  }

  @override
  Future<PaymentResult> checkStatus(String transactionId) {
    if (transactionId.startsWith('OM_')) {
      return _gateways[MobileMoneyProvider.orangeMoney]!
          .checkStatus(transactionId);
    }
    if (transactionId.startsWith('MOOV_')) {
      return _gateways[MobileMoneyProvider.moovMoney]!
          .checkStatus(transactionId);
    }
    if (transactionId.startsWith('WAVE_')) {
      return _gateways[MobileMoneyProvider.wave]!.checkStatus(transactionId);
    }
    if (transactionId.startsWith('MTN_')) {
      return _gateways[MobileMoneyProvider.mtnMomo]!.checkStatus(transactionId);
    }
    return _gateways[MobileMoneyProvider.mtnMomo]!.checkStatus(transactionId);
  }

  @override
  Future<bool> cancelTransaction(String transactionId) async => true;
}

// ---------------------------------------------------------------------------
// Service de haut niveau
// ---------------------------------------------------------------------------

class PaymentService {
  final MobileMoneyGateway gateway;

  /// Formule choisie par l'utilisateur pour chaque transaction. Les simulations
  /// (et les vérifications d'opérateur) ne renvoient pas la formule : on
  /// retient donc celle qui a été demandée au lancement du paiement.
  static final Map<String, SubscriptionPlan> _plansByTx = {};

  PaymentService({MobileMoneyGateway? gateway})
      : gateway = gateway ?? UnifiedMobileMoneyGateway();

  Future<PaymentResult> payForPlan({
    required SubscriptionPlan plan,
    required MobileMoneyProvider provider,
    required String phoneNumber,
    String? customerName,
    String? customerEmail,
  }) async {
    final offer = SubscriptionCatalog.getOffer(plan);
    if (offer == null) {
      return PaymentResult.failed('Formule d\'abonnement inconnue');
    }

    final cleaned = phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (cleaned.length < 8) {
      return PaymentResult.failed('Numéro de téléphone invalide');
    }

    final request = PaymentRequest(
      plan: plan,
      amount: offer.price,
      currency: offer.currency,
      provider: provider,
      phoneNumber: phoneNumber,
      customerName: customerName,
      customerEmail: customerEmail,
      externalId: 'FLIX_${plan.name}_${DateTime.now().millisecondsSinceEpoch}',
    );

    final result = await gateway.initiatePayment(request);
    final tx = result.transactionId;
    if (tx != null && !result.isFailed) _plansByTx[tx] = plan;
    return result.isSuccess ? _withChosenPlan(result, plan) : result;
  }

  /// Renvoie le résultat avec la formule réellement choisie et son vrai prix.
  PaymentResult _withChosenPlan(PaymentResult r, SubscriptionPlan chosen) {
    return PaymentResult.success(
      transactionId: r.transactionId ?? '',
      provider: r.provider ?? MobileMoneyProvider.orangeMoney,
      plan: chosen,
      amount: SubscriptionCatalog.getOffer(chosen)?.price ?? r.amount ?? 0,
      operatorReference: r.operatorReference,
    );
  }

  Future<PaymentResult> checkPaymentStatus(String transactionId) async {
    final result = await gateway.checkStatus(transactionId);
    final chosen = _plansByTx[transactionId];
    if (!result.isSuccess || chosen == null) return result;
    _plansByTx.remove(transactionId);
    // La formule achetée = celle choisie (Standard reste Standard, Premium reste Premium).
    return _withChosenPlan(result, chosen);
  }

  Future<bool> cancelPayment(String transactionId) {
    return gateway.cancelTransaction(transactionId);
  }

  List<MobileMoneyProvider> get availableProviders =>
      MobileMoneyProvider.values;
}
