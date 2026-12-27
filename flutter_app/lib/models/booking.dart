class Booking {
  final String id;
  final String advocateId;
  final String advocateName;
  final String clientId;
  final String mode; // 'chat' or 'call'
  final DateTime scheduledStartsAt;
  /// Supplied by the backend for advocate-side earnings; may be absent.
  final DateTime? scheduledEndsAt;
  final String status; // requested, accepted, completed, cancelled, declined
  final String? clientNote;
  /// Why the consultation was cancelled. The record is retained, so this is
  /// history rather than a deletion marker; null until a cancellation happens.
  final String? cancellationReason;
  /// When the cancellation was recorded, when the backend reports it.
  final DateTime? cancelledAt;
  final DateTime createdAt;
  /// The name the advocate sees for this client. The backend supplies it with
  /// the booking, so it is absent on records created earlier.
  final String? clientAlias;
  /// True when this consultation was the advocate's free first one.
  final bool freeFirstApplied;
  /// The per-minute charge the backend applied to this consultation; zero when
  /// it stated none, which must not be read as "free".
  final double appliedRatePerMinute;
  /// When and by whom the request was declined. A declined consultation is
  /// kept like a cancelled one: it stays in the history, it is just not held.
  final DateTime? declinedAt;
  final String? declinedBy;
  /// True when the server found this consultation's slot already behind the
  /// clock. It is read from the response and never re-derived here.
  final bool pastDue;
  /// The status the server derives at read time: a stored requested, accepted
  /// or confirmed consultation whose slot has passed comes back as "missed".
  /// Null against a backend that predates the derived fields.
  final String? effectiveStatus;

  Booking({
    required this.id,
    required this.advocateId,
    required this.advocateName,
    required this.clientId,
    required this.mode,
    required this.scheduledStartsAt,
    this.scheduledEndsAt,
    this.status = 'requested',
    this.clientNote,
    this.cancellationReason,
    this.cancelledAt,
    required this.createdAt,
    this.clientAlias,
    this.freeFirstApplied = false,
    this.appliedRatePerMinute = 0,
    this.declinedAt,
    this.declinedBy,
    this.pastDue = false,
    this.effectiveStatus,
  });

  /// Null-preserving variant, for optional timestamps such as [cancelledAt]
  /// where falling back to `now` would invent a time that never happened.
  static DateTime? _parseNullableDate(dynamic v) {
    if (v == null) return null;
    if (v is int) return v > 0 ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    if (v is num) {
      return v > 0 ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;
    }
    if (v is String && v.isNotEmpty) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed;
      final asInt = int.tryParse(v);
      if (asInt != null && asInt > 0) {
        return DateTime.fromMillisecondsSinceEpoch(asInt);
      }
    }
    return null;
  }

  static String? _text(dynamic v) {
    final text = v?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  /// Charges arrive as numbers or as strings depending on the field, and a
  /// figure the backend did not state stays zero rather than becoming a guess.
  static double _amount(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static DateTime _parseDate(dynamic v) {
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    if (v is String && v.isNotEmpty) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed;
      final asInt = int.tryParse(v);
      if (asInt != null) return DateTime.fromMillisecondsSinceEpoch(asInt);
    }
    return DateTime.now();
  }

  factory Booking.fromJson(Map<String, dynamic> json) {
    return Booking(
      id: json['id']?.toString() ?? '',
      advocateId: json['advocateId'] ?? json['lawyerId'] ?? '',
      advocateName: (json['advocateName'] as String?)?.trim().isNotEmpty == true
          ? json['advocateName']
          : 'Consultation request',
      clientId: json['clientId'] ?? json['clientUserId'] ?? '',
      mode: json['mode'] ?? 'chat',
      scheduledStartsAt: _parseDate(json['scheduledStartsAt']),
      scheduledEndsAt: json['scheduledEndsAt'] == null
          ? null
          : _parseDate(json['scheduledEndsAt']),
      status: json['status'] ?? 'requested',
      clientNote: json['clientNote'],
      // The cancellation trail is read leniently: field names differed between
      // iterations of the backend, and a missing reason must read as absent
      // rather than be filled with a guess.
      cancellationReason: _text(json['cancellationReason']) ??
          _text(json['cancelReason']) ??
          _text(json['reason']),
      cancelledAt: _parseNullableDate(json['cancelledAt']) ??
          _parseNullableDate(json['canceledAt']),
      createdAt: _parseDate(json['createdAt']),
      clientAlias: _text(json['clientAlias']),
      // Review item 1052: the free-first flag and the applied rate are the
      // server's record of what this consultation cost. Neither is inferred
      // here, so a consultation the app cannot price stays unpriced.
      freeFirstApplied: json['freeFirstApplied'] == true,
      appliedRatePerMinute: _amount(json['appliedRatePerMinute']) > 0
          ? _amount(json['appliedRatePerMinute'])
          : _amount(json['ratePerMinute']),
      declinedAt: _parseNullableDate(json['declinedAt']),
      declinedBy: _text(json['declinedBy']),
      // Review items 1060 and 1064: the backend derives the missed state at
      // read time. Both fields are absent against an older backend, which is
      // why the getters below tolerate a null effectiveStatus.
      pastDue: json['pastDue'] == true,
      effectiveStatus: _text(json['effectiveStatus']),
    );
  }

  /// Short reference shown next to a booking so it can be quoted to support.
  String get reference {
    if (id.isEmpty) return '-';
    final tail = id.length >= 6 ? id.substring(id.length - 6) : id;
    return tail.toUpperCase();
  }

  bool get isCancelled => status == 'cancelled';

  /// The advocate refused the request. The record is kept, so it is read as an
  /// outcome rather than as a deletion (review item 1050 keeps the matter
  /// history intact for the same reason).
  bool get isDeclined => status == 'declined';

  /// The statuses the backend holds open until their slot passes; the same set
  /// it turns into "missed".
  static const Set<String> _heldStatuses = {
    'pending',
    'requested',
    'accepted',
    'confirmed',
  };

  /// The status to render. [effectiveStatus] from the server always wins, so
  /// this app cannot present a consultation as still to come when the server
  /// says its slot has gone by. The local clock is a fallback for a backend
  /// that sends no derived status at all, and even then [pastDue] from the
  /// server wins over anything worked out here.
  String get displayStatus {
    final derived = effectiveStatus?.trim();
    if (derived != null && derived.isNotEmpty) return derived;
    if (pastDue) return 'missed';
    if (!_heldStatuses.contains(status)) return status;
    // The contract measures the slot by its end, so a record without an end is
    // left alone rather than guessed at from its start.
    final end = scheduledEndsAt;
    if (end != null && end.isBefore(DateTime.now())) return 'missed';
    return status;
  }

  /// A consultation whose slot passed without being completed or closed.
  bool get isMissedStatus => displayStatus == 'missed';

  /// Nothing is owed for a consultation that was cancelled or declined: it was
  /// never held, so it never becomes a charge.
  bool get isBillable => status != 'cancelled' && status != 'declined';

  /// What this consultation costs. A free first consultation is zero; anything
  /// else is the billable minutes at the rate the backend applied. When either
  /// figure is missing the total is zero rather than invented.
  double get chargeAmount {
    if (freeFirstApplied) return 0;
    if (!isBillable) return 0;
    return billableMinutes * appliedRatePerMinute;
  }

  /// Statuses a client may still change: the consultation has not happened yet.
  bool get canBeManaged => status == 'requested' || status == 'accepted';

  /// Billable length in minutes; zero until the backend supplies an end.
  int get billableMinutes {
    final end = scheduledEndsAt;
    if (end == null) return 0;
    final minutes = end.difference(scheduledStartsAt).inMinutes;
    return minutes > 0 ? minutes : 0;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'advocateId': advocateId,
      'advocateName': advocateName,
      'clientId': clientId,
      'mode': mode,
      'scheduledStartsAt': scheduledStartsAt.toIso8601String(),
      'scheduledEndsAt': scheduledEndsAt?.toIso8601String(),
      'status': status,
      'clientNote': clientNote,
      'cancellationReason': cancellationReason,
      'cancelledAt': cancelledAt?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'clientAlias': clientAlias,
      'freeFirstApplied': freeFirstApplied,
      'appliedRatePerMinute': appliedRatePerMinute,
      'declinedAt': declinedAt?.toIso8601String(),
      'declinedBy': declinedBy,
    };
  }
}
