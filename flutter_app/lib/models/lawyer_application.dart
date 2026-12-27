/// An advocate application as returned by the admin review endpoints.
///
/// Distinct from [Advocate], which is the public directory view: this keeps the
/// review-only fields (enrolment number, status, reviewer trail) out of the
/// client-facing model.
class LawyerApplication {
  final String id;
  final String name;
  final String email;
  final String barCouncil;
  final String enrolmentNumber;
  final String jurisdictionState;
  final String city;
  /// Whole years at the bar as declared on the application; 0 means the
  /// applicant left it blank ("not specified"), never "no experience".
  final int yearsOfExperience;
  final List<String> practiceAreas;
  final List<String> languages;
  /// Charges the advocate advertises; zero until they have set them.
  final double chatRatePerMinute;
  final double callRatePerMinute;
  final bool freeFirstConsultation;
  final String status; // pending, active, rejected, suspended
  final String? verificationNote;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  LawyerApplication({
    required this.id,
    required this.name,
    required this.email,
    this.barCouncil = '',
    this.enrolmentNumber = '',
    this.jurisdictionState = '',
    this.city = '',
    this.yearsOfExperience = 0,
    this.practiceAreas = const [],
    this.languages = const [],
    this.chatRatePerMinute = 0.0,
    this.callRatePerMinute = 0.0,
    this.freeFirstConsultation = false,
    this.status = 'pending',
    this.verificationNote,
    this.reviewedBy,
    this.reviewedAt,
    this.createdAt,
  });

  bool get isPending => status == 'pending';

  /// Same rule as `Advocate`: zero is "not specified", not "zero years".
  bool get hasExperience => yearsOfExperience > 0;

  String get experienceLabel =>
      hasExperience ? '$yearsOfExperience yrs exp' : 'Experience not specified';

  String get initials {
    final parts = name.trim().split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  /// Backend timestamps are epoch milliseconds; tolerate ISO strings too.
  static DateTime? _parseDate(dynamic value) {
    if (value is int && value > 0) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is num && value > 0) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    if (value is String && value.isNotEmpty) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
      final asInt = int.tryParse(value);
      if (asInt != null && asInt > 0) {
        return DateTime.fromMillisecondsSinceEpoch(asInt);
      }
    }
    return null;
  }

  /// Applications written before this field existed have no value, and the
  /// backend has sent both int and string forms; both settle on 0.
  static int _asYears(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  factory LawyerApplication.fromJson(Map<String, dynamic> json) {
    List<String> strings(dynamic raw) => (raw as List<dynamic>?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const [];

    return LawyerApplication(
      id: json['id']?.toString() ?? '',
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      barCouncil: (json['barCouncil'] ?? '').toString(),
      enrolmentNumber: (json['enrolmentNumber'] ?? '').toString(),
      jurisdictionState: (json['jurisdictionState'] ?? '').toString(),
      city: (json['city'] ?? '').toString(),
      yearsOfExperience: _asYears(json['yearsOfExperience']),
      practiceAreas: strings(json['practiceAreas']),
      languages: strings(json['languages']),
      chatRatePerMinute: (json['chatRatePerMinute'] as num? ?? 0).toDouble(),
      callRatePerMinute: (json['callRatePerMinute'] as num? ?? 0).toDouble(),
      freeFirstConsultation: json['freeFirstConsultation'] == true,
      status: (json['status'] ?? 'pending').toString().toLowerCase(),
      verificationNote: (json['verificationNote'] as String?)?.isNotEmpty == true
          ? json['verificationNote'] as String
          : null,
      reviewedBy: (json['reviewedBy'] as String?)?.isNotEmpty == true
          ? json['reviewedBy'] as String
          : null,
      reviewedAt: _parseDate(json['reviewedAt']),
      createdAt: _parseDate(json['createdAt']),
    );
  }

  /// Round-trips through local caches using the same keys [fromJson] reads.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'barCouncil': barCouncil,
      'enrolmentNumber': enrolmentNumber,
      'jurisdictionState': jurisdictionState,
      'city': city,
      'yearsOfExperience': yearsOfExperience,
      'practiceAreas': practiceAreas,
      'languages': languages,
      'chatRatePerMinute': chatRatePerMinute,
      'callRatePerMinute': callRatePerMinute,
      'freeFirstConsultation': freeFirstConsultation,
      'status': status,
      'verificationNote': verificationNote,
      'reviewedBy': reviewedBy,
      'reviewedAt': reviewedAt?.toIso8601String(),
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}

/// Outcome of an approve/reject action, including whether the applicant's
/// account could be linked to the decision.
class LawyerReviewOutcome {
  final LawyerApplication application;
  final bool accountLinked;
  final String message;

  LawyerReviewOutcome({
    required this.application,
    required this.accountLinked,
    required this.message,
  });
}
