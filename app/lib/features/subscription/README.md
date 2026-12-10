# FlixBay – Module d’abonnement (Flutter)

Système d’abonnement complet + paiements Mobile Money pour l’application Flutter FlixBay.

## Formules

| Formule | Prix | Accès |
|---------|------|-------|
| **Gratuit** | 0 FCFA | Uniquement vidéos domaine public / Creative Commons |
| **Standard** | **300 FCFA / mois** | Vidéos + Téléchargement + Radio |
| **Premium (VIP)** | **500 FCFA / mois** | Accès total (TV, Webtoon, BD inclus) |

## Opérateurs de paiement

- Orange Money
- Moov Money
- Wave
- **MTN Mobile Money (MoMo)**

## Fichiers

| Fichier | Rôle |
|---------|------|
| `subscription_models.dart` | Modèles |
| `subscription_service.dart` | Droits d’accès |
| `subscription_guard.dart` | Widget de protection |
| `payment_service.dart` | Paiements (Orange, Moov, Wave, MTN) – structure réelle + simulation |
| `paywall_screen.dart` | Écran d’abonnement |
| `subscription_riverpod.dart` | Intégration **Riverpod** |
| `SUBSCRIPTION_SPEC.md` | Spécification |
| `README.md` | Ce fichier |

## Branchement réel vs simulation

Le fichier `payment_service.dart` contient **la structure réelle** des appels API de chaque opérateur (URLs, headers, body, flux RequestToPay / WebPayment).

Par défaut `MobileMoneyConfig.useRealApis = false` → mode simulation (pour tester l’UI sans clés).

Pour activer le mode réel :
1. Créer un compte marchand chez chaque opérateur
2. Récupérer les clés API
3. **Les stocker côté backend** (jamais dans l’app Flutter)
4. Passer `useRealApis = true` (idéalement via un flag remote / backend)
5. Faire transiter les appels par ton backend pour la sécurité

## Utilisation rapide

```dart
// Droit d’accès
if (subscriptionService.canAccess(ContentType.tv)) { ... }

// Protection d’écran
SubscriptionGuard(
  requiredContent: ContentType.webtoon,
  onSubscribePressed: () => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const PaywallScreen()),
  ),
  child: WebtoonPage(),
)
```

## State management

- **Riverpod** → `subscription_riverpod.dart`


