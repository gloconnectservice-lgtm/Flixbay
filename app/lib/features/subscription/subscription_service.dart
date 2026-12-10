/// ============================================================
/// FlixBay - Service d'abonnement & contrôle d'accès
/// ============================================================
/// Centralise la logique de vérification des droits.
/// À utiliser partout dans l'application Flutter.
/// ============================================================

import 'subscription_models.dart';

class SubscriptionService {
  SubscriptionInfo _current = SubscriptionInfo.free();

  /// Abonnement actuel de l'utilisateur
  SubscriptionInfo get current => _current;

  /// Plan actuel
  SubscriptionPlan get plan => _current.isValid ? _current.plan : SubscriptionPlan.free;

  /// Met à jour l'abonnement (après paiement réussi ou restauration)
  void updateSubscription(SubscriptionInfo info) {
    _current = info;
  }

  /// Réinitialise à l'abonnement gratuit
  void resetToFree() {
    _current = SubscriptionInfo.free();
  }

  // ------------------------------------------------------------------
  // Matrice des droits
  // ------------------------------------------------------------------

  /// Vérifie si l'utilisateur a le droit d'accéder à un type de contenu
  bool canAccess(ContentType type) {
    // Les vidéos du domaine public / Creative Commons sont TOUJOURS gratuites
    if (type == ContentType.publicDomainVideo) {
      return true;
    }

    final currentPlan = plan;

    switch (type) {
      case ContentType.publicDomainVideo:
        return true;

      case ContentType.video:
      case ContentType.download:
      case ContentType.radio:
        // Standard et Premium
        return currentPlan == SubscriptionPlan.standard ||
            currentPlan == SubscriptionPlan.premium;

      case ContentType.tv:
      case ContentType.webtoon:
      case ContentType.comic:
      case ContentType.fullAccess:
        // Uniquement Premium
        return currentPlan == SubscriptionPlan.premium;
    }
  }

  /// Message à afficher quand l'accès est refusé
  String getAccessDeniedMessage(ContentType type) {
    if (canAccess(type)) return '';

    switch (type) {
      case ContentType.video:
      case ContentType.download:
      case ContentType.radio:
        return 'Cette fonctionnalité nécessite un abonnement Standard (300 FCFA/mois) ou Premium (500 FCFA/mois).';

      case ContentType.tv:
      case ContentType.webtoon:
      case ContentType.comic:
      case ContentType.fullAccess:
        return 'Cette fonctionnalité est réservée aux abonnés Premium (500 FCFA/mois).';

      case ContentType.publicDomainVideo:
        return '';
    }
  }

  /// Indique si l'utilisateur doit être redirigé vers l'écran d'abonnement
  bool shouldShowPaywall(ContentType type) {
    return !canAccess(type);
  }

  /// Retourne le plan minimum requis pour un type de contenu
  SubscriptionPlan getMinimumRequiredPlan(ContentType type) {
    switch (type) {
      case ContentType.publicDomainVideo:
        return SubscriptionPlan.free;
      case ContentType.video:
      case ContentType.download:
      case ContentType.radio:
        return SubscriptionPlan.standard;
      case ContentType.tv:
      case ContentType.webtoon:
      case ContentType.comic:
      case ContentType.fullAccess:
        return SubscriptionPlan.premium;
    }
  }

  /// Liste des fonctionnalités débloquées selon le plan actuel
  List<String> getUnlockedFeatures() {
    switch (plan) {
      case SubscriptionPlan.free:
        return [
          'Vidéos du domaine public / Creative Commons (gratuit)',
        ];
      case SubscriptionPlan.standard:
        return [
          'Vidéos du domaine public / Creative Commons',
          'Lecture de toutes les vidéos',
          'Téléchargement des vidéos',
          'Radio et chaînes radio',
        ];
      case SubscriptionPlan.premium:
        return [
          'Vidéos du domaine public / Creative Commons',
          'Lecture de toutes les vidéos',
          'Téléchargement des vidéos',
          'Radio et chaînes radio',
          'Chaînes de télévision',
          'Webtoon',
          'Bandes dessinées (BD)',
          'Accès total à l\'application',
        ];
    }
  }
}

/// Instance globale (ou à injecter via Provider / Riverpod / GetIt)
final subscriptionService = SubscriptionService();
