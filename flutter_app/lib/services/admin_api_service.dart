import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants.dart';
import '../models/wallet.dart';
import 'auth_service.dart';

/// Client for the internal Super Admin endpoints (`/api/admin/**`).
///
/// Lives apart from `ApiService` so the staff console ships without touching the
/// shared client, but speaks the same contract: hosted base URL, Firebase ID
/// token as a Bearer header, `{success, message, data}` envelope, and the
/// server's own message surfaced on failure. Every call is gated on the Firebase
/// `admin` custom claim; the backend answers 403 for anything else.
class AdminApiService {
  final AuthService _authService;
  final String _baseUrl = AppConstants.apiBaseUrl;

  AdminApiService(this._authService);

  Future<Map<String, String>> _getHeaders() async {
    final token = await _authService.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Backend wraps responses in {success, message, data}.
  Map<String, dynamic> _unwrapMap(String body) {
    final decoded = json.decode(body);
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      final data = decoded['data'];
      if (data is Map<String, dynamic>) return data;
      return <String, dynamic>{};
    }
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  List<dynamic> _unwrapList(String body) {
    final decoded = json.decode(body);
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      return (decoded['data'] as List<dynamic>?) ?? [];
    }
    return decoded is List<dynamic> ? decoded : <dynamic>[];
  }

  /// A failure has to stay actionable: the backend explains refusals ("no open
  /// withdrawal for this advocate") far better than a generic client string.
  String _errorText(http.Response response, String fallback) {
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message'];
        if (message is String && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Non-JSON body (an HTML error page): fall through to the fallback.
    }
    return '$fallback (HTTP ${response.statusCode})';
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 30 seconds. Check your connection and retry.',
      );
    } on http.ClientException {
      throw Exception('Could not reach the server. Check your connection and retry.');
    }
  }

  /// 403 means the claim is missing or stale; saying which is more useful than
  /// echoing "Forbidden" at a reviewer who expected to be allowed in.
  Never _fail(http.Response response, String fallback) {
    if (response.statusCode == 403) {
      throw Exception(
        'This account does not have admin access. Sign in with a staff account '
        'that carries the admin permission.',
      );
    }
    throw Exception(_errorText(response, fallback));
  }

  // ---------------------------------------------------------------- summary --
  /// Counts behind the console landing page.
  Future<AdminSummary> getSummary() async {
    final headers = await _getHeaders();
    final response = await _send(
      () => http.get(Uri.parse('$_baseUrl/admin/summary'), headers: headers),
    );
    if (response.statusCode == 200) {
      return AdminSummary.fromJson(_unwrapMap(response.body));
    }
    _fail(response, 'Failed to load the operational summary');
  }

  // ------------------------------------------------------------------ users --
  /// Platform accounts, optionally narrowed by [query] (name/email/phone).
  Future<List<AdminUser>> getUsers({String? query, int limit = 50}) async {
    final headers = await _getHeaders();
    final params = <String>[
      if (query != null && query.trim().isNotEmpty)
        'q=${Uri.encodeQueryComponent(query.trim())}',
      'limit=$limit',
    ];
    final response = await _send(
      () => http.get(
        Uri.parse('$_baseUrl/admin/users?${params.join('&')}'),
        headers: headers,
      ),
    );
    if (response.statusCode == 200) {
      return _unwrapList(response.body)
          .whereType<Map>()
          .map((j) => AdminUser.fromJson(Map<String, dynamic>.from(j)))
          .toList();
    }
    _fail(response, 'Failed to load accounts');
  }

  // ---------------------------------------------------------- consultations --
  /// Every consultation on the platform, newest first as returned by the server.
  Future<List<AdminConsultation>> getConsultations({
    String? status,
    String? lawyerId,
    String? mode,
  }) async {
    final headers = await _getHeaders();
    final params = <String>[
      if (status != null && status.isNotEmpty) 'status=$status',
      if (lawyerId != null && lawyerId.isNotEmpty) 'lawyerId=$lawyerId',
      if (mode != null && mode.isNotEmpty) 'mode=$mode',
    ];
    final url = params.isEmpty
        ? '$_baseUrl/admin/bookings'
        : '$_baseUrl/admin/bookings?${params.join('&')}';
    final response = await _send(() => http.get(Uri.parse(url), headers: headers));
    if (response.statusCode == 200) {
      return _unwrapList(response.body)
          .whereType<Map>()
          .map((j) => AdminConsultation.fromJson(Map<String, dynamic>.from(j)))
          .toList();
    }
    _fail(response, 'Failed to load consultations');
  }

  // ------------------------------------------------------------ withdrawals --
  /// Every advocate withdrawal request, joined with the advocate's identity.
  Future<List<AdminWithdrawal>> getWithdrawals() async {
    final headers = await _getHeaders();
    final response = await _send(
      () => http.get(Uri.parse('$_baseUrl/admin/withdrawals'), headers: headers),
    );
    if (response.statusCode == 200) {
      return _unwrapList(response.body)
          .whereType<Map>()
          .map((j) => AdminWithdrawal.fromJson(Map<String, dynamic>.from(j)))
          .toList();
    }
    _fail(response, 'Failed to load withdrawal requests');
  }

  /// Records a settlement decision. This never moves money: the transfer is made
  /// by operations outside the app, and [AdminWithdrawal.status] only tracks the
  /// paperwork.
  Future<AdminWithdrawal> updateWithdrawalStatus({
    required String id,
    required String status,
    String? reviewNote,
  }) async {
    final headers = await _getHeaders();
    final response = await _send(
      () => http.put(
        Uri.parse('$_baseUrl/admin/withdrawals/$id'),
        headers: headers,
        body: json.encode({
          'status': status,
          if (reviewNote != null && reviewNote.isNotEmpty)
            'reviewNote': reviewNote,
        }),
      ),
    );
    if (response.statusCode == 200) {
      return AdminWithdrawal.fromJson(_unwrapMap(response.body));
    }
    _fail(response, 'Failed to update the withdrawal request');
  }
}

/// One platform account, as listed by `GET /api/admin/users`.
class AdminUser {
  final String uid;
  final String name;
  final String email;
  final String phone;
  final String role;
  final bool isVerified;
  final String lawyerId;

  AdminUser({
    this.uid = '',
    this.name = '',
    this.email = '',
    this.phone = '',
    this.role = 'client',
    this.isVerified = false,
    this.lawyerId = '',
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      uid: _text(json['uid'] ?? json['id']),
      name: _text(json['name']),
      email: _text(json['email']),
      phone: _text(json['phone']),
      role: _text(json['role'], fallback: 'client').toLowerCase(),
      isVerified: json['isVerified'] == true,
      lawyerId: _text(json['lawyerId']),
    );
  }

  String get displayName => name.isNotEmpty ? name : (email.isNotEmpty ? email : 'Unnamed account');

  String get initials {
    final parts = name.trim().split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    if (parts.isNotEmpty) return parts.first[0].toUpperCase();
    return '?';
  }

  /// Reviewers only need to tell two accounts apart, and this list gets
  /// screenshotted and pasted into tickets, so the number is cut to its last
  /// four digits.
  String get maskedPhone {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 'No phone on file';
    if (digits.length <= 4) return digits;
    return '••••••${digits.substring(digits.length - 4)}';
  }
}

/// One platform-wide consultation, as listed by `GET /api/admin/bookings`.
class AdminConsultation {
  final String id;
  final String lawyerId;
  final String advocateName;
  final String clientId;
  final String clientEmail;
  final String mode;
  final String status;
  final DateTime? scheduledStartsAt;
  final DateTime? createdAt;

  AdminConsultation({
    this.id = '',
    this.lawyerId = '',
    this.advocateName = '',
    this.clientId = '',
    this.clientEmail = '',
    this.mode = 'chat',
    this.status = 'requested',
    this.scheduledStartsAt,
    this.createdAt,
  });

  factory AdminConsultation.fromJson(Map<String, dynamic> json) {
    return AdminConsultation(
      id: _text(json['id'] ?? json['bookingId']),
      lawyerId: _text(json['lawyerId'] ?? json['advocateId']),
      advocateName: _text(json['advocateName'] ?? json['lawyerName']),
      clientId: _text(json['clientId'] ?? json['clientUserId']),
      clientEmail: _text(json['clientEmail']),
      mode: _text(json['mode'], fallback: 'chat').toLowerCase(),
      status: _text(json['status'], fallback: 'requested').toLowerCase(),
      scheduledStartsAt: parseWalletDate(json['scheduledStartsAt']),
      createdAt: parseWalletDate(json['createdAt']),
    );
  }

  String get reference {
    if (id.isEmpty) return '-';
    final tail = id.length >= 6 ? id.substring(id.length - 6) : id;
    return tail.toUpperCase();
  }

  String get modeLabel => mode == 'call' ? 'Call' : 'Chat';
}

/// One withdrawal request with the advocate it belongs to.
class AdminWithdrawal {
  final String id;
  final double amount;
  final String status; // REQUESTED, APPROVED, REJECTED, PAID
  final String advocateName;
  final String advocateEmail;
  final String lawyerId;
  final String? advocateNote;
  final String? reviewNote;
  final DateTime? requestedAt;
  final DateTime? reviewedAt;

  AdminWithdrawal({
    this.id = '',
    this.amount = 0,
    this.status = 'REQUESTED',
    this.advocateName = '',
    this.advocateEmail = '',
    this.lawyerId = '',
    this.advocateNote,
    this.reviewNote,
    this.requestedAt,
    this.reviewedAt,
  });

  factory AdminWithdrawal.fromJson(Map<String, dynamic> json) {
    // The advocate may arrive flattened or nested; read either shape.
    final nested = json['advocate'] ?? json['lawyer'];
    final advocate = nested is Map
        ? Map<String, dynamic>.from(nested)
        : const <String, dynamic>{};
    return AdminWithdrawal(
      id: _text(json['id'] ?? json['withdrawalId']),
      amount: asWalletDouble(json['amount']),
      status: _text(json['status'], fallback: 'REQUESTED').toUpperCase(),
      advocateName: _text(json['advocateName'] ?? advocate['name'], fallback: 'Advocate'),
      advocateEmail: _text(json['advocateEmail'] ?? advocate['email']),
      lawyerId: _text(json['lawyerId'] ?? advocate['id']),
      advocateNote: _nullableText(json['note']),
      reviewNote: _nullableText(json['reviewNote']),
      requestedAt: parseWalletDate(json['requestedAt'] ?? json['createdAt']),
      reviewedAt: parseWalletDate(json['reviewedAt']),
    );
  }

  /// Statuses are upper case on this endpoint; the rest of the app uses
  /// lower-case enums, so keep the comparison here in one place.
  String get statusLabel {
    switch (status) {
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

  bool get canApprove => status == 'REQUESTED';
  bool get canReject => status == 'REQUESTED' || status == 'APPROVED';
  /// Only an approved request can be settled, so the paperwork always precedes
  /// the transfer.
  bool get canMarkPaid => status == 'APPROVED';
}

/// Counts behind the console landing page.
///
/// Read defensively: the counts endpoint is being written in parallel, so a
/// missing, renamed or stringified figure must still render instead of crashing
/// the one screen staff open first.
class AdminSummary {
  final int users;
  final Map<String, int> advocatesByStatus;
  final Map<String, int> bookingsByStatus;
  final int completedConsultations;
  final double earningsAccrued;
  final int withdrawalsPending;

  /// What the pending requests are worth, so the panel can be checked against
  /// the Settlements list rather than reporting a count and no total.
  final double withdrawalsPendingAmount;

  AdminSummary({
    this.users = 0,
    this.advocatesByStatus = const {},
    this.bookingsByStatus = const {},
    this.completedConsultations = 0,
    this.earningsAccrued = 0,
    this.withdrawalsPending = 0,
    this.withdrawalsPendingAmount = 0,
  });

  int get totalAdvocates => _sum(advocatesByStatus);
  int get totalBookings => _sum(bookingsByStatus);

  factory AdminSummary.fromJson(Map<String, dynamic> json) {
    final advocates = _counts(json['advocates'] ?? json['advocatesByStatus']);
    final bookings = _counts(json['bookings'] ?? json['bookingsByStatus']);
    // Review item 1071: the server sends totalEarningsAccrued and
    // pendingWithdrawals. Neither name was among the keys read here, so both
    // figures fell to zero and the panel contradicted the Settlements list,
    // which parses its own endpoint. The real names are read first; the earlier
    // guesses stay as fallbacks for any older payload.
    final pendingWithdrawals =
        json['pendingWithdrawals'] ?? json['withdrawalsPending'];
    final pendingWithdrawalAmount = json['pendingWithdrawalAmount'];

    return AdminSummary(
      users: _count(json['users'] ?? json['totalUsers'] ?? json['userCount']),
      advocatesByStatus: advocates,
      bookingsByStatus: bookings,
      completedConsultations: _count(
        json['completedConsultations'] ??
            json['completed'] ??
            bookings['completed'],
      ),
      earningsAccrued: _amount(
        json['totalEarningsAccrued'] ??
            json['earningsAccrued'] ??
            json['earnings'] ??
            json['totalEarnings'],
      ),
      withdrawalsPending: _count(
        pendingWithdrawals is Map
            ? (pendingWithdrawals['count'] ??
                pendingWithdrawals['total'] ??
                pendingWithdrawals['pending'])
            : pendingWithdrawals,
      ),
      withdrawalsPendingAmount: _amount(
        pendingWithdrawalAmount is Map
            ? (pendingWithdrawalAmount['amount'] ??
                pendingWithdrawalAmount['total'])
            : pendingWithdrawalAmount,
      ),
    );
  }
}

String _text(dynamic value, {String fallback = ''}) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

String? _nullableText(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

int _sum(Map<String, int> counts) =>
    counts.values.fold(0, (running, value) => running + value);

/// A count may arrive as a number, a numeric string, or a sub-map of counts.
int _count(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  if (value is Map) {
    final total = value['total'] ?? value['count'];
    if (total != null) return _count(total);
    return value.values.fold(0, (running, entry) => running + _count(entry));
  }
  return 0;
}

double _amount(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? 0;
  if (value is Map) return _amount(value['total'] ?? value['amount']);
  return 0;
}

Map<String, int> _counts(dynamic value) {
  if (value is! Map) return const {};
  final counts = <String, int>{};
  value.forEach((key, entry) {
    final parsed = _count(entry);
    if (entry is Map || parsed != 0) {
      counts[key.toString().toLowerCase()] = parsed;
    }
  });
  return counts;
}
