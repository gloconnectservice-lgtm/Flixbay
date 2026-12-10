# FlixBay – Spécification des abonnements

## Formules

| Formule | Prix | Contenu |
|---------|------|---------|
| Gratuit | 0 FCFA | Vidéos domaine public / Creative Commons uniquement |
| Standard | **300 FCFA / mois** | Vidéos + Téléchargement + Radio |
| Premium (VIP) | **500 FCFA / mois** | Tout (TV + Webtoon + BD + accès total) |

## Matrice des droits

| Fonctionnalité | Gratuit | Standard | Premium |
|----------------|:-------:|:--------:|:-------:|
| Vidéos domaine public / CC | ✅ | ✅ | ✅ |
| Lecture vidéos classiques | ❌ | ✅ | ✅ |
| Téléchargement | ❌ | ✅ | ✅ |
| Radio | ❌ | ✅ | ✅ |
| TV | ❌ | ❌ | ✅ |
| Webtoon | ❌ | ❌ | ✅ |
| BD | ❌ | ❌ | ✅ |
| Accès total | ❌ | ❌ | ✅ |

## Paiements Mobile Money

Opérateurs : **Orange Money**, **Moov Money**, **Wave**, **MTN Mobile Money**.

Le fichier `payment_service.dart` contient la structure réelle des appels API de chaque opérateur + un mode simulation (`useRealApis = false` par défaut).

Les clés API doivent être gérées côté **backend**, jamais dans l’application Flutter.

## Fichiers

- `subscription_models.dart`
- `subscription_service.dart`
- `subscription_guard.dart`
- `payment_service.dart` (Orange, Moov, Wave, MTN)
- `paywall_screen.dart`
- `subscription_riverpod.dart` (Riverpod)
- `README.md`

## Prompt

