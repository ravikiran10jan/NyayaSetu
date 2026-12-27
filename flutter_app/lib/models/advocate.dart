class Advocate {
  final String id;
  final String name;
  final String email;
  final String practiceArea;
  final double rating;
  final int yearsOfExperience;
  final double pricePerMinute;
  final bool isAvailable;
  final List<String> languages;
  final String? barCouncilId;
  final String? jurisdictionState;
  final String? city;
  final bool isVerified;
  /// Every practice area the advocate lists; [practiceArea] is the display
  /// string, so filtering has to use this list to match them all.
  final List<String> practiceAreas;
  /// Charges the advocate advertises, per consultation mode (rupees/minute).
  final double chatRatePerMinute;
  final double callRatePerMinute;
  /// True when the advocate offers the first consultation at no charge.
  final bool freeFirstConsultation;

  Advocate({
    required this.id,
    required this.name,
    required this.email,
    required this.practiceArea,
    this.rating = 0.0,
    this.yearsOfExperience = 0,
    this.pricePerMinute = 0.0,
    this.isAvailable = true,
    this.languages = const [],
    this.barCouncilId,
    this.jurisdictionState,
    this.city,
    this.isVerified = false,
    this.practiceAreas = const [],
    this.chatRatePerMinute = 0.0,
    this.callRatePerMinute = 0.0,
    this.freeFirstConsultation = false,
  });

  String get initials {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  /// Rows have carried this both as a number and as a string; anything
  /// unusable falls back to 0, which the UI reads as "not specified".
  static int _asYears(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  factory Advocate.fromJson(Map<String, dynamic> json) {
    // Backend (Lawyer entity) uses practiceAreas/barCouncil/status naming;
    // map them onto the fields this app's UI expects.
    final practiceAreas = (json['practiceAreas'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .toList();
    final status = json['status']?.toString().toLowerCase();
    return Advocate(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      practiceArea: json['practiceArea'] ??
          (practiceAreas != null && practiceAreas.isNotEmpty
              ? practiceAreas.join(', ')
              : ''),
      rating: (json['rating'] ?? 0).toDouble(),
      yearsOfExperience: _asYears(json['yearsOfExperience']),
      pricePerMinute: (json['pricePerMinute'] ?? 0).toDouble(),
      isAvailable: json['isAvailable'] ?? true,
      languages: (json['languages'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      barCouncilId: json['barCouncilId'] ?? json['barCouncil'],
      jurisdictionState: json['jurisdictionState'],
      city: json['city'],
      isVerified: json['isVerified'] ?? (status == 'active'),
      practiceAreas: practiceAreas ?? const [],
      chatRatePerMinute: (json['chatRatePerMinute'] as num? ?? 0).toDouble(),
      callRatePerMinute: (json['callRatePerMinute'] as num? ?? 0).toDouble(),
      freeFirstConsultation: json['freeFirstConsultation'] == true,
    );
  }

  /// Zero is the default and means the advocate never stated a figure, so
  /// it must never be read as "0 yrs exp" (defect 1040).
  bool get hasExperience => yearsOfExperience > 0;

  /// Directory label; the one place the zero-means-unstated rule is applied.
  String get experienceLabel =>
      hasExperience ? '$yearsOfExperience yrs exp' : 'Experience not specified';

  bool get hasRates => chatRatePerMinute > 0 || callRatePerMinute > 0;

  /// One-line charge summary for cards; never invents a figure.
  String get rateSummary {
    if (!hasRates) return 'Rates on request';
    final parts = <String>[];
    if (chatRatePerMinute > 0) {
      parts.add('Chat ₹${chatRatePerMinute.toStringAsFixed(0)}/min');
    }
    if (callRatePerMinute > 0) {
      parts.add('Call ₹${callRatePerMinute.toStringAsFixed(0)}/min');
    }
    return parts.join('  ·  ');
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'practiceArea': practiceArea,
      'rating': rating,
      'yearsOfExperience': yearsOfExperience,
      'pricePerMinute': pricePerMinute,
      'isAvailable': isAvailable,
      'languages': languages,
      'barCouncilId': barCouncilId,
      'jurisdictionState': jurisdictionState,
      'city': city,
      'isVerified': isVerified,
      'practiceAreas': practiceAreas,
      'chatRatePerMinute': chatRatePerMinute,
      'callRatePerMinute': callRatePerMinute,
      'freeFirstConsultation': freeFirstConsultation,
    };
  }
}
