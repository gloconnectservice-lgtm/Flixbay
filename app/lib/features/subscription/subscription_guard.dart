/// ============================================================
/// FlixBay - Widget de protection d'accès
/// ============================================================
/// Utilise ce widget pour envelopper n'importe quelle section
/// qui nécessite un abonnement.
/// ============================================================

import 'package:flutter/material.dart';
import 'subscription_models.dart';
import 'subscription_service.dart';

/// Enveloppe un widget et affiche un paywall si l'utilisateur
/// n'a pas le droit d'accès au ContentType demandé.
class SubscriptionGuard extends StatelessWidget {
  final ContentType requiredContent;
  final Widget child;
  final Widget? lockedChild;
  final VoidCallback? onSubscribePressed;

  const SubscriptionGuard({
    super.key,
    required this.requiredContent,
    required this.child,
    this.lockedChild,
    this.onSubscribePressed,
  });

  @override
  Widget build(BuildContext context) {
    final canAccess = subscriptionService.canAccess(requiredContent);

    if (canAccess) {
      return child;
    }

    // Affiche le widget verrouillé personnalisé ou le défaut
    return lockedChild ??
        _DefaultLockedView(
          contentType: requiredContent,
          onSubscribe: onSubscribePressed,
        );
  }
}

class _DefaultLockedView extends StatelessWidget {
  final ContentType contentType;
  final VoidCallback? onSubscribe;

  const _DefaultLockedView({
    required this.contentType,
    this.onSubscribe,
  });

  @override
  Widget build(BuildContext context) {
    final message = subscriptionService.getAccessDeniedMessage(contentType);
    final minPlan = subscriptionService.getMinimumRequiredPlan(contentType);
    final offer = SubscriptionCatalog.getOffer(minPlan);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 64,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'Contenu réservé',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (offer != null) ...[
              const SizedBox(height: 8),
              Text(
                offer.formattedPrice,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onSubscribe,
              icon: const Icon(Icons.workspace_premium),
              label: const Text('Voir les abonnements'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Extension pratique pour vérifier rapidement un droit
extension SubscriptionAccess on BuildContext {
  bool canAccess(ContentType type) => subscriptionService.canAccess(type);

  String accessDeniedMessage(ContentType type) =>
      subscriptionService.getAccessDeniedMessage(type);
}
