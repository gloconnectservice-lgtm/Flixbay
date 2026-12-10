/// ============================================================
/// FlixBay - Modèles d'abonnement
/// ============================================================
/// Fichier prêt à être intégré dans une application Flutter.
/// Deux formules : Standard (300 FCFA) et Premium (500 FCFA).
/// ============================================================

enum SubscriptionPlan {
  free,
  standard,
  premium,
}

enum ContentType {
  /// Vidéos du domaine public / Creative Commons (toujours gratuites)
  publicDomainVideo,

  /// Films / séries classiques (nécessite Standard ou Premium)
  video,

  /// Téléchargement de vidéos
  download,

  /// Radio et chaînes radio
  radio,

  /// Chaînes de télévision
  tv,

  /// Webtoon
  webtoon,

  /// BD (bandes dessinées)
  comic,

  /// Accès total à toutes les fonctionnalités de l'application
  fullAccess,
}

class SubscriptionInfo {
  final SubscriptionPlan plan;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isActive;
  final String? transactionId;
  final String? paymentMethod;

  const SubscriptionInfo({
    required this.plan,
    this.startDate,
    this.endDate,
    this.isActive = false,
    this.transactionId,
    this.paymentMethod,
  });

  /// Abonnement gratuit par défaut
  factory SubscriptionInfo.free() {
    return const SubscriptionInfo(
      plan: SubscriptionPlan.free,
      isActive: true,
    );
  }

  /// Vérifie si l'abonnement est encore valide
  bool get isValid {
    if (plan == SubscriptionPlan.free) return true;
    if (!isActive) return false;
    if (endDate == null) return false;
    return DateTime.now().isBefore(endDate!);
  }

  /// Nombre de jours restants (0 si expiré ou gratuit)
  int get daysRemaining {
    if (!isValid || endDate == null) return 0;
    return endDate!.difference(DateTime.now()).inDays;
  }

  Map<String, dynamic> toJson() {
    return {
      'plan': plan.name,
      'startDate': startDate?.toIso8601String(),
      'endDate': endDate?.toIso8601String(),
      'isActive': isActive,
      'transactionId': transactionId,
      'paymentMethod': paymentMethod,
    };
  }

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) {
    return SubscriptionInfo(
      plan: SubscriptionPlan.values.firstWhere(
        (e) => e.name == json['plan'],
        orElse: () => SubscriptionPlan.free,
      ),
      startDate: json['startDate'] != null
          ? DateTime.tryParse(json['startDate'])
          : null,
      endDate:
          json['endDate'] != null ? DateTime.tryParse(json['endDate']) : null,
      isActive: json['isActive'] ?? false,
      transactionId: json['transactionId'],
      paymentMethod: json['paymentMethod'],
    );
  }

  SubscriptionInfo copyWith({
    SubscriptionPlan? plan,
    DateTime? startDate,
    DateTime? endDate,
    bool? isActive,
    String? transactionId,
    String? paymentMethod,
  }) {
    return SubscriptionInfo(
      plan: plan ?? this.plan,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isActive: isActive ?? this.isActive,
      transactionId: transactionId ?? this.transactionId,
      paymentMethod: paymentMethod ?? this.paymentMethod,
    );
  }
}

/// Catalogue des formules d'abonnement
class SubscriptionCatalog {
  static const String currency = 'FCFA';

  static const Map<SubscriptionPlan, SubscriptionOffer> offers = {
    SubscriptionPlan.standard: SubscriptionOffer(
      plan: SubscriptionPlan.standard,
      name: 'Standard',
      price: 300,
      currency: currency,
      durationDays: 30,
      description: 'Accès aux vidéos, téléchargements et radio',
      features: [
        'Lecture de toutes les vidéos',
        'Téléchargement des vidéos',
        'Accès à la radio et aux chaînes radio',
      ],
    ),
    SubscriptionPlan.premium: SubscriptionOffer(
      plan: SubscriptionPlan.premium,
      name: 'Premium (VIP)',
      price: 500,
      currency: currency,
      durationDays: 30,
      description: 'Accès total à toute l\'application',
      features: [
        'Tout ce qui est inclus dans Standard',
        'Chaînes de télévision',
        'Section Webtoon',
        'Bandes dessinées (BD)',
        'Accès total à l\'application',
      ],
    ),
  };

  static SubscriptionOffer? getOffer(SubscriptionPlan plan) {
    return offers[plan];
  }
}

class SubscriptionOffer {
  final SubscriptionPlan plan;
  final String name;
  final int price;
  final String currency;
  final int durationDays;
  final String description;
  final List<String> features;

  const SubscriptionOffer({
    required this.plan,
    required this.name,
    required this.price,
    required this.currency,
    required this.durationDays,
    required this.description,
    required this.features,
  });

  String get formattedPrice => '$price $currency / mois';
}
