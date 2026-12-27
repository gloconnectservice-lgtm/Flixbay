/// ============================================================
/// FlixBay - Écran d'abonnement (Paywall)
/// ============================================================
/// UI complète présentant Standard (300 FCFA) et Premium (500 FCFA)
/// + sélection de l'opérateur Mobile Money.
/// ============================================================

import '../../providers/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'subscription_riverpod.dart';
import 'package:flutter/services.dart';
import 'subscription_models.dart';
import 'subscription_service.dart';
import 'payment_service.dart';

class PaywallScreen extends ConsumerStatefulWidget {
  final ContentType? lockedContent;
  final VoidCallback? onSubscriptionSuccess;

  const PaywallScreen({
    super.key,
    this.lockedContent,
    this.onSubscriptionSuccess,
  });

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  SubscriptionPlan? _selectedPlan = SubscriptionPlan.premium;
  MobileMoneyProvider _selectedProvider = MobileMoneyProvider.wave;
  final _phoneController = TextEditingController();
  bool _isProcessing = false;
  String? _errorMessage;
  String? _pendingTxId;

  final _paymentService = PaymentService();

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _startPayment() async {
    final plan = _selectedPlan;
    if (plan == null || plan == SubscriptionPlan.free) return;

    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _errorMessage = 'Veuillez saisir votre numéro de téléphone');
      return;
    }

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final result = await _paymentService.payForPlan(
        plan: plan,
        provider: _selectedProvider,
        phoneNumber: phone,
      );

      if (!mounted) return;

      if (result.status == PaymentStatus.pendingUserConfirmation) {
        _pendingTxId = result.transactionId;
        _showPendingDialog(result);
      } else if (result.isSuccess) {
        _onPaymentSuccess(result);
      } else {
        setState(() {
          _errorMessage = result.errorMessage ?? 'Paiement échoué';
          _isProcessing = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Erreur : $e';
        _isProcessing = false;
      });
    }
  }

  void _showPendingDialog(PaymentResult result) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Confirmation requise'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.phone_android, size: 48),
              const SizedBox(height: 16),
              Text(
                'Une demande a été envoyée via ${result.provider?.displayName ?? "Mobile Money"}.\n\n'
                'Validez le paiement sur votre téléphone, puis appuyez sur « J\'ai payé ».',
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                setState(() => _isProcessing = false);
              },
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _verifyPayment();
              },
              child: const Text('J\'ai payé'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _verifyPayment() async {
    if (_pendingTxId == null) return;

    setState(() => _isProcessing = true);

    final result = await _paymentService.checkPaymentStatus(_pendingTxId!);

    if (!mounted) return;

    if (result.isSuccess) {
      _onPaymentSuccess(result);
    } else {
      setState(() {
        _errorMessage = result.errorMessage ??
            'Paiement non confirmé. Réessayez ou contactez le support.';
        _isProcessing = false;
      });
    }
  }

  Future<void> _onPaymentSuccess(PaymentResult result) async {
    final plan = result.plan ?? _selectedPlan!;
    // Le serveur enregistre l'abonnement sur le compte : c'est lui qui fait foi, pas l'appareil
    final r = await ref.read(apiProvider).activateSubscription(
          plan == SubscriptionPlan.premium ? 'premium' : 'standard',
          result.transactionId,
        );
    if (!mounted) return;
    if (r.data == null) {
      setState(() {
        _errorMessage = r.error ?? 'Abonnement non enregistré. Réessayez.';
        _isProcessing = false;
      });
      return;
    }
    final now = DateTime.now();
    final end = DateTime.tryParse('${r.data!['endsAt']}')?.toLocal() ?? now.add(const Duration(days: 30));

    ref.read(subscriptionProvider.notifier).activateSubscription(
      SubscriptionInfo(
        plan: plan,
        startDate: now,
        endDate: end,
        isActive: true,
        transactionId: result.transactionId,
        paymentMethod: result.provider?.displayName,
      ),
    );

    setState(() => _isProcessing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Abonnement ${plan == SubscriptionPlan.premium ? "Premium" : "Standard"} activé !',
        ),
        backgroundColor: Colors.green,
      ),
    );

    widget.onSubscriptionSuccess?.call();
    if (Navigator.of(context).canPop()) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Choisir un abonnement'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // En-tête
              Text(
                'Débloquez tout FlixBay',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Les vidéos du domaine public restent gratuites.\nTout le reste nécessite un abonnement.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),

              // Carte Standard
              _PlanCard(
                offer: SubscriptionCatalog.offers[SubscriptionPlan.standard]!,
                isSelected: _selectedPlan == SubscriptionPlan.standard,
                onTap: () => setState(() => _selectedPlan = SubscriptionPlan.standard),
              ),
              const SizedBox(height: 16),

              // Carte Premium (recommandée)
              _PlanCard(
                offer: SubscriptionCatalog.offers[SubscriptionPlan.premium]!,
                isSelected: _selectedPlan == SubscriptionPlan.premium,
                isRecommended: true,
                onTap: () => setState(() => _selectedPlan = SubscriptionPlan.premium),
              ),
              const SizedBox(height: 32),

              // Sélection opérateur
              Text(
                'Moyen de paiement',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: MobileMoneyProvider.values.map((provider) {
                  final selected = _selectedProvider == provider;
                  return ChoiceChip(
                    label: Text(provider.displayName),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _selectedProvider = provider);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Numéro de téléphone
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d+\s]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Numéro Mobile Money',
                  hintText: 'Ex: 07 00 00 00 00',
                  prefixIcon: const Icon(Icons.phone),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: TextStyle(color: theme.colorScheme.error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
              ],

              // Bouton payer
              ElevatedButton(
                onPressed: _isProcessing ? null : _startPayment,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isProcessing
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _selectedPlan == SubscriptionPlan.premium
                            ? 'Payer 500 FCFA – Premium'
                            : 'Payer 300 FCFA – Standard',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              Text(
                'Paiement sécurisé via Orange Money, Moov Money ou Wave.\nAbonnement valable 30 jours.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final SubscriptionOffer offer;
  final bool isSelected;
  final bool isRecommended;
  final VoidCallback onTap;

  const _PlanCard({
    required this.offer,
    required this.isSelected,
    this.isRecommended = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: isSelected ? 2.5 : 1,
          ),
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : theme.colorScheme.surface,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  offer.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (isRecommended) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'RECOMMANDÉ',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  offer.formattedPrice,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              offer.description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ...offer.features.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(f)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
