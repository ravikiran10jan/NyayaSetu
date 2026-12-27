import 'package:intl/intl.dart';

/// One completed consultation as an advocate revenue line.
class WalletTransaction {
  final String bookingId;
  final String reference;
  final DateTime? date;
  final String? clientName;
  final String mode;
  final String practiceArea;
  final int durationMinutes;
  final double ratePerMinute;
  final double amount;
  final String status;

  WalletTransaction({
    required this.bookingId,
    required this.reference,
    this.date,
    this.clientName,
    this.mode = 'chat',
    this.practiceArea = '',
    this.durationMinutes = 0,
    this.ratePerMinute = 0,
    this.amount = 0,
    this.status = 'completed',
  });

  factory WalletTransaction.fromJson(Map<String, dynamic> json) {
    return WalletTransaction(
      bookingId: json['bookingId']?.toString() ?? '',
      reference: json['reference']?.toString() ?? '',
      date: parseWalletDate(json['date']),
      clientName: (json['clientName'] as String?)?.trim(),
      mode: json['mode']?.toString() ?? 'chat',
      practiceArea: json['practiceArea']?.toString() ?? '',
      durationMinutes: asWalletInt(json['durationMinutes']),
      ratePerMinute: asWalletDouble(json['ratePerMinute']),
      amount: asWalletDouble(json['amount']),
      status: json['status']?.toString() ?? 'completed',
    );
  }

  String get displayClient =>
      clientName != null && clientName!.isNotEmpty ? clientName! : 'Client';
}

/// Balances for the signed-in advocate, derived server-side from completed
/// consultations and recorded withdrawal requests.
class AdvocateWallet {
  final String lawyerId;
  final String advocateName;
  final String currency;
  final double totalEarned;
  final double pendingAmount;
  final double availableBalance;
  final double paidOutTotal;
  final int completedConsultations;
  final int totalBillableMinutes;
  final List<WalletTransaction> transactions;

  AdvocateWallet({
    this.lawyerId = '',
    this.advocateName = '',
    this.currency = 'INR',
    this.totalEarned = 0,
    this.pendingAmount = 0,
    this.availableBalance = 0,
    this.paidOutTotal = 0,
    this.completedConsultations = 0,
    this.totalBillableMinutes = 0,
    this.transactions = const [],
  });

  factory AdvocateWallet.fromJson(Map<String, dynamic> json) {
    final raw = json['transactions'];
    final transactions = <WalletTransaction>[];
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          transactions
              .add(WalletTransaction.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
    }
    return AdvocateWallet(
      lawyerId: json['lawyerId']?.toString() ?? '',
      advocateName: json['advocateName']?.toString() ?? '',
      currency: json['currency']?.toString() ?? 'INR',
      totalEarned: asWalletDouble(json['totalEarned']),
      pendingAmount: asWalletDouble(json['pendingAmount']),
      availableBalance: asWalletDouble(json['availableBalance']),
      paidOutTotal: asWalletDouble(json['paidOutTotal']),
      completedConsultations: asWalletInt(json['completedConsultations']),
      totalBillableMinutes: asWalletInt(json['totalBillableMinutes']),
      transactions: transactions,
    );
  }
}

/// A withdrawal request. `status` is REQUESTED until a reviewer acts on it;
/// the backend never pays out automatically.
class WithdrawalRecord {
  final String id;
  final double amount;
  final String status;
  final String? note;
  final DateTime? requestedAt;
  final DateTime? reviewedAt;
  final String? reviewNote;

  WithdrawalRecord({
    required this.id,
    this.amount = 0,
    this.status = 'REQUESTED',
    this.note,
    this.requestedAt,
    this.reviewedAt,
    this.reviewNote,
  });

  factory WithdrawalRecord.fromJson(Map<String, dynamic> json) {
    return WithdrawalRecord(
      id: json['id']?.toString() ?? '',
      amount: asWalletDouble(json['amount']),
      status: json['status']?.toString() ?? 'REQUESTED',
      note: (json['note'] as String?)?.trim(),
      requestedAt: parseWalletDate(json['requestedAt']),
      reviewedAt: parseWalletDate(json['reviewedAt']),
      reviewNote: (json['reviewNote'] as String?)?.trim(),
    );
  }

  String get statusLabel {
    switch (status.toUpperCase()) {
      case 'REQUESTED':
        return 'Pending review';
      case 'APPROVED':
        return 'Approved';
      case 'PAID':
        return 'Paid';
      case 'REJECTED':
        return 'Rejected';
      default:
        return status;
    }
  }
}

double asWalletDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

int asWalletInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// Epoch millis (the backend convention) or an ISO-8601 string.
DateTime? parseWalletDate(dynamic value) {
  if (value is int) {
    return value > 0 ? DateTime.fromMillisecondsSinceEpoch(value) : null;
  }
  if (value is num) {
    return value > 0
        ? DateTime.fromMillisecondsSinceEpoch(value.toInt())
        : null;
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

final NumberFormat _rupeeFormat = NumberFormat.decimalPattern('en_IN');

/// Renders a derived amount without inventing precision it does not have.
String formatRupees(double value) {
  final normalized = value == value.roundToDouble()
      ? value.round()
      : double.parse(value.toStringAsFixed(2));
  return '₹${_rupeeFormat.format(normalized)}';
}
