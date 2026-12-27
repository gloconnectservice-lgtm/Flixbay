import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/session.dart';
import 'subscription_guard.dart';
import 'subscription_models.dart';
import 'subscription_riverpod.dart';

/// Aperçu administrateur : quand il est actif, l'admin est traité comme un compte gratuit,
/// dans l'appli (ci-dessous) et sur le serveur (en-tête X-Preview-Plan). Remis à zéro à chaque démarrage.
final previewFreeProvider = StateProvider<bool>((ref) => false);

/// Droit d'accès, réactif (l'écran se met à jour après un paiement).
/// L'administrateur a accès à tout, pour pouvoir tester les sections.
bool canAccessContent(WidgetRef ref, ContentType type) {
  if (ref.watch(sessionProvider)?.isAdmin == true && !ref.watch(previewFreeProvider)) return true;
  ref.watch(subscriptionProvider);
  return ref.read(subscriptionServiceProvider).canAccess(type);
}

/// À appeler avant d'ouvrir un contenu protégé. Renvoie true si l'accès est
/// accordé ; sinon explique pourquoi et propose l'écran d'abonnement.
Future<bool> ensureAccess(BuildContext context, WidgetRef ref, ContentType type) async {
  if (ref.read(sessionProvider)?.isAdmin == true && !ref.read(previewFreeProvider)) return true;
  final service = ref.read(subscriptionServiceProvider);
  if (service.canAccess(type)) return true;
  if (!context.mounted) return false;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Contenu réservé'),
      content: Text(service.getAccessDeniedMessage(type)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Plus tard')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Voir les abonnements')),
      ],
    ),
  );
  if (go == true && context.mounted) {
    await context.push('/paywall', extra: type);
  }
  return false;
}

/// Enveloppe une section : affiche le contenu, ou l'écran verrouillé + paywall.
class AccessGate extends ConsumerWidget {
  const AccessGate({super.key, required this.type, required this.child});
  final ContentType type;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (canAccessContent(ref, type)) return child;
    return SubscriptionGuard(
      requiredContent: type,
      onSubscribePressed: () => context.push('/paywall', extra: type),
      child: child,
    );
  }
}

String planLabel(SubscriptionPlan p) {
  switch (p) {
    case SubscriptionPlan.free:
      return 'Gratuit';
    case SubscriptionPlan.standard:
      return 'Standard';
    case SubscriptionPlan.premium:
      return 'Premium (VIP)';
  }
}
