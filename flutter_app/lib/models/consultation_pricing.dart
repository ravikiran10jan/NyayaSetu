/// The charges that apply to one client booking one advocate (review item 1048).
///
/// Whether the free first consultation still applies is a server decision: only
/// the backend can tell whether this client has already used it with this
/// advocate. The booking screen renders this record and nothing else, instead of
/// guessing from a cached directory list plus the client's booking history.
class ConsultationPricing {
  final String advocateId;
  final String advocateName;

  /// Charges the advocate advertises, per consultation mode (rupees/minute).
  final double chatRatePerMinute;
  final double callRatePerMinute;

  /// False when the advocate has published no per-minute charge at all, which
  /// reads as "on request" and never as "free".
  final bool hasRates;

  /// True when the advocate offers a free first consultation at all.
  final bool freeFirstConsultation;

  /// True when this client still has that offer available with this advocate.
  final bool freeFirstEligible;

  /// Why the offer does not apply, in the server's own words; null when it does.
  final String? freeFirstReason;

  /// What one minute of each mode costs this client, as decided by the server
  /// (zero while the free first consultation applies).
  final double effectiveChatRatePerMinute;
  final double effectiveCallRatePerMinute;

  final String currency;

  ConsultationPricing({
    this.advocateId = '',
    this.advocateName = '',
    this.chatRatePerMinute = 0,
    this.callRatePerMinute = 0,
    this.hasRates = false,
    this.freeFirstConsultation = false,
    this.freeFirstEligible = false,
    this.freeFirstReason,
    this.effectiveChatRatePerMinute = 0,
    this.effectiveCallRatePerMinute = 0,
    this.currency = 'INR',
  });

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static bool _asBool(dynamic v) => v == true || v?.toString() == 'true';

  static String? _text(dynamic v) {
    final text = v?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  factory ConsultationPricing.fromJson(Map<String, dynamic> json) {
    final chatRate = _asDouble(json['chatRatePerMinute']);
    final callRate = _asDouble(json['callRatePerMinute']);
    return ConsultationPricing(
      advocateId: json['advocateId']?.toString() ?? '',
      advocateName: json['advocateName']?.toString() ?? '',
      chatRatePerMinute: chatRate,
      callRatePerMinute: callRate,
      // The server's flag is authoritative when it is present; without it the
      // figures decide, so an unpublished charge is not mistaken for a free one.
      hasRates: json['hasRates'] == null
          ? (chatRate > 0 || callRate > 0)
          : _asBool(json['hasRates']),
      freeFirstConsultation: _asBool(json['freeFirstConsultation']),
      freeFirstEligible: _asBool(json['freeFirstEligible']),
      freeFirstReason: _text(json['freeFirstReason']),
      effectiveChatRatePerMinute: _asDouble(json['effectiveChatRatePerMinute']),
      effectiveCallRatePerMinute: _asDouble(json['effectiveCallRatePerMinute']),
      currency: _text(json['currency']) ?? 'INR',
    );
  }

  /// The free first consultation is not mode-specific, so this reads the
  /// server's single answer rather than repeating the guess per mode.
  bool get isFreeForMode => freeFirstEligible;

  /// The per-minute charge the advocate advertises for [mode]. This is what
  /// applies after a free first consultation; it is never borrowed from the
  /// other mode, because the two can differ.
  double standardRateFor(String mode) =>
      mode == 'call' ? callRatePerMinute : chatRatePerMinute;

  /// What one minute of [mode] costs this client right now: zero while the free
  /// first consultation applies, otherwise the mode's effective rate.
  double effectiveRateFor(String mode) {
    if (freeFirstEligible) return 0;
    final effective = mode == 'call'
        ? effectiveCallRatePerMinute
        : effectiveChatRatePerMinute;
    if (effective > 0) return effective;
    // No effective figure from the server: fall back to the advertised rate for
    // this same mode rather than to the other mode's price.
    return standardRateFor(mode);
  }
}
