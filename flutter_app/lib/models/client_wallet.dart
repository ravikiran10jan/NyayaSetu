import 'package:intl/intl.dart';

/// One consultation as the client's own charge line (review item 1052).
///
/// Every figure comes from the server. Nothing is recomputed locally except
/// [expectedAmount], and that only when the server sent no amount at all, so a
/// total the app cannot back up is never shown.
class ClientChargeView {
  final String bookingId;
  final String advocateId;
  final String advocateName;
  final String mode;
  final String status;
  final DateTime? scheduledStartsAt;
  final int minutes;
  final double ratePerMinute;
  final double amount;
  /// True when this consultation is the free first one with that advocate.
  final bool freeFirstApplied;
  /// Server wording: "not_billable", "unpaid" or "recorded".
  final String paymentStatus;
  final double paidAmount;
  final String? paymentMethod;
  final String? paymentReference;

  ClientChargeView({
    this.bookingId = '',
    this.advocateId = '',
    this.advocateName = '',
    this.mode = 'chat',
    this.status = 'completed',
    this.scheduledStartsAt,
    this.minutes = 0,
    this.ratePerMinute = 0,
    this.amount = 0,
    this.freeFirstApplied = false,
    this.paymentStatus = 'not_billable',
    this.paidAmount = 0,
    this.paymentMethod,
    this.paymentReference,
  });

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static int _asInt(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static bool _asBool(dynamic v) => v == true || v?.toString() == 'true';

  static String? _text(dynamic v) {
    final text = v?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  /// Null-preserving: a missing timestamp must read as absent, not as "now".
  static DateTime? _parseDate(dynamic v) {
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

  factory ClientChargeView.fromJson(Map<String, dynamic> json) {
    return ClientChargeView(
      bookingId: json['bookingId']?.toString() ?? '',
      advocateId: json['advocateId']?.toString() ?? '',
      advocateName: json['advocateName']?.toString() ?? '',
      mode: json['mode']?.toString() ?? 'chat',
      status: json['status']?.toString() ?? 'completed',
      scheduledStartsAt: _parseDate(json['scheduledStartsAt']),
      minutes: _asInt(json['minutes']),
      ratePerMinute: _asDouble(json['ratePerMinute']),
      amount: _asDouble(json['amount']),
      freeFirstApplied: _asBool(json['freeFirstApplied']),
      paymentStatus: _text(json['paymentStatus']) ?? 'not_billable',
      paidAmount: _asDouble(json['paidAmount']),
      paymentMethod: _text(json['paymentMethod']),
      paymentReference: _text(json['paymentReference']),
    );
  }

  /// A cancelled or declined consultation was never attended, so it is not
  /// billable however it was priced.
  bool get isBillable => status != 'cancelled' && status != 'declined';

  bool get isRecorded => paymentStatus == 'recorded';

  /// The server refuses a payment for anything that is not an unpaid, billable
  /// consultation (409), so the action is only offered where it can succeed.
  /// It records only a confirmed one, so [status] must be "accepted" or
  /// "completed": anything earlier, a request still to be confirmed
  /// included, comes back 409 "Only a confirmed consultation can be recorded
  /// as paid". The raw [status] is used, never a display status, so the
  /// client and the server cannot disagree.
  bool get canRecordPayment =>
      isBillable &&
      paymentStatus == 'unpaid' &&
      (status == 'accepted' || status == 'completed');

  String get paymentStatusLabel {
    switch (paymentStatus) {
      case 'not_billable':
        return 'No charge';
      case 'unpaid':
        return 'Payment not recorded';
      case 'recorded':
        return 'Payment recorded';
      default:
        return paymentStatus;
    }
  }

  /// What this consultation costs. The server's amount wins; the arithmetic is
  /// only used when it sent none, so no total is invented.
  double get expectedAmount {
    if (amount > 0) return amount;
    if (freeFirstApplied || !isBillable) return 0;
    if (minutes > 0 && ratePerMinute > 0) return minutes * ratePerMinute;
    return 0;
  }
}

/// The signed-in client's consultation charges (review item 1052).
///
/// [inAppPaymentsEnabled] is false today: the app takes no card, UPI or wallet
/// payment, so a recorded payment is book-keeping for money already paid to the
/// advocate, and [paymentNotice] is the server's own wording of that.
class ClientWallet {
  final bool inAppPaymentsEnabled;
  final String paymentNotice;
  final String currency;
  final List<ClientChargeView> consultations;
  final double totalCharges;
  final double totalPaid;
  final double outstanding;

  ClientWallet({
    this.inAppPaymentsEnabled = false,
    this.paymentNotice = '',
    this.currency = 'INR',
    this.consultations = const [],
    this.totalCharges = 0,
    this.totalPaid = 0,
    this.outstanding = 0,
  });

  factory ClientWallet.fromJson(Map<String, dynamic> json) {
    final consultations = <ClientChargeView>[];
    final raw = json['consultations'];
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          consultations
              .add(ClientChargeView.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
    }
    return ClientWallet(
      inAppPaymentsEnabled: ClientChargeView._asBool(
        json['inAppPaymentsEnabled'],
      ),
      paymentNotice: json['paymentNotice']?.toString().trim() ?? '',
      currency: ClientChargeView._text(json['currency']) ?? 'INR',
      consultations: consultations,
      totalCharges: ClientChargeView._asDouble(json['totalCharges']),
      totalPaid: ClientChargeView._asDouble(json['totalPaid']),
      outstanding: ClientChargeView._asDouble(json['outstanding']),
    );
  }
}

/// What the backend recorded after a payment was noted against a consultation.
///
/// This is a record, not a transaction: no money moves through Nyaygen.
class ClientPaymentRecord {
  final String bookingId;
  final double amount;
  final String method;
  final String? reference;
  final String paymentStatus;
  final DateTime? paidAt;

  ClientPaymentRecord({
    this.bookingId = '',
    this.amount = 0,
    this.method = '',
    this.reference,
    this.paymentStatus = 'recorded',
    this.paidAt,
  });

  factory ClientPaymentRecord.fromJson(Map<String, dynamic> json) {
    return ClientPaymentRecord(
      bookingId: json['bookingId']?.toString() ?? '',
      amount: ClientChargeView._asDouble(json['amount']),
      method: json['method']?.toString() ?? '',
      reference: ClientChargeView._text(json['reference']),
      paymentStatus:
          ClientChargeView._text(json['paymentStatus']) ?? 'recorded',
      paidAt: ClientChargeView._parseDate(json['paidAt']) ??
          ClientChargeView._parseDate(json['recordedAt']),
    );
  }
}

final NumberFormat _rupeeFormat = NumberFormat.decimalPattern('en_IN');

/// Renders an amount without inventing precision it does not have.
String formatClientRupees(double value) {
  final normalized =
      value == value.roundToDouble() ? value.round() : double.parse(value.toStringAsFixed(2));
  return '₹${_rupeeFormat.format(normalized)}';
}
