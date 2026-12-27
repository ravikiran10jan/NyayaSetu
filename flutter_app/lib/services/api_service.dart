import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants.dart';
import '../models/advocate.dart';
import '../models/booking.dart';
import '../models/client_wallet.dart';
import '../models/consultation_pricing.dart';
import '../models/lawyer_application.dart';
import '../models/legal_matter.dart';
import '../models/matter_record.dart';
import 'auth_service.dart';

class ApiService {
  final AuthService _authService;
  final String _baseUrl = AppConstants.apiBaseUrl;

  ApiService(this._authService);

  Future<Map<String, String>> _getHeaders() async {
    String? token = await _authService.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Backend wraps all responses in {success, message, data}.
  /// Unwrap the [data] field; accepts either the envelope or a raw list.
  List<dynamic> _unwrapList(String body) {
    final decoded = json.decode(body);
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      return (decoded['data'] as List<dynamic>?) ?? [];
    }
    return decoded as List<dynamic>;
  }

  /// Unwrap a single object from the envelope.
  Map<String, dynamic> _unwrapMap(String body) {
    final decoded = json.decode(body);
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      final data = decoded['data'];
      if (data is Map<String, dynamic>) return data;
      return <String, dynamic>{};
    }
    return decoded as Map<String, dynamic>;
  }

  /// Backend errors carry a {success, message} envelope; surfacing that text
  /// keeps a failure actionable instead of a generic client-side string.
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

  /// Reports a response that should have succeeded.
  ///
  /// The server's own sentence is the only text that explains a 400, 403 or 409
  /// (a blank title, another owner's matter, an unknown id), so it is raised
  /// verbatim; [operation] names what failed when the body carries no message
  /// at all.
  Never _throwResponseFailure(http.Response response, String operation) {
    throw Exception(_errorText(response, operation));
  }

  // Advocates
  Future<List<Advocate>> getAdvocates({
    String? practiceArea,
    String? language,
  }) async {
    String url = '$_baseUrl/advocates';
    List<String> queryParams = [];
    if (practiceArea != null && practiceArea.isNotEmpty) {
      queryParams.add('practiceArea=$practiceArea');
    }
    if (language != null && language.isNotEmpty) {
      queryParams.add('language=$language');
    }
    if (queryParams.isNotEmpty) {
      url += '?${queryParams.join('&')}';
    }

    final response = await http.get(
      Uri.parse(url),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data.map((j) => Advocate.fromJson(j as Map<String, dynamic>)).toList();
    }
    throw Exception('Failed to load advocates');
  }

  // Bookings
  Future<Booking> createBooking({
    required String advocateId,
    required String advocateName,
    required String clientId,
    required String mode,
    required DateTime scheduledStartsAt,
    String? clientNote,
    String? practiceArea,
  }) async {
    // Backend contract (BookingRequest): lawyerId + epoch millis start/end.
    final startMs = scheduledStartsAt.millisecondsSinceEpoch;
    final endMs = startMs + const Duration(minutes: 30).inMilliseconds;
    // Firestore writes plus a cold start can make this the slowest call in the
    // app. Without a cap the button spins indefinitely and the user never learns
    // that the request failed.
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$_baseUrl/bookings'),
            headers: await _getHeaders(),
            body: json.encode({
              'lawyerId': advocateId,
              'practiceArea': practiceArea ?? '',
              'mode': mode,
              'scheduledStartsAt': startMs,
              'scheduledEndsAt': endMs,
              'clientNote': clientNote ?? '',
            }),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 45 seconds, so the booking was not '
        'confirmed. Please check My Consultations before retrying.',
      );
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to create booking'));
  }

  Future<List<Booking>> getMyBookings() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/bookings/my'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data.map((j) => Booking.fromJson(j as Map<String, dynamic>)).toList();
    }
    throw Exception(_errorText(response, 'Failed to load bookings'));
  }

  Future<Booking> updateBookingStatus({
    required String bookingId,
    required String status,
  }) async {
    final response = await http.patch(
      Uri.parse('$_baseUrl/bookings/$bookingId/status'),
      headers: await _getHeaders(),
      body: json.encode({'status': status}),
    );

    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception('Failed to update booking status');
  }

  /// One consultation. A detail view reloads this rather than trusting the copy
  /// the list handed over, which may predate an advocate's accept.
  Future<Booking> getBooking(String bookingId) async {
    final http.Response response;
    try {
      response = await http
          .get(
            Uri.parse('$_baseUrl/bookings/$bookingId'),
            headers: await _getHeaders(),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 30 seconds while loading this '
        'consultation. Please retry.',
      );
    }

    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to load the consultation'));
  }

  /// Cancels a consultation without deleting it. [reason] is required so the
  /// retained history explains why it was cancelled.
  Future<Booking> cancelBooking({
    required String bookingId,
    required String reason,
  }) async {
    // Same cap as the booking POST: this writes, so an unbounded wait would
    // leave the user staring at a spinner with no idea whether it took effect.
    final http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('$_baseUrl/bookings/$bookingId/cancel'),
            headers: await _getHeaders(),
            body: json.encode({'reason': reason}),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 45 seconds, so the cancellation may '
        'not have been recorded. Check this consultation before retrying.',
      );
    }

    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to cancel the consultation'));
  }

  /// Moves an existing consultation. The backend enforces the rolling window
  /// (at least 15 minutes ahead, at most 90 days), so its rejection message is
  /// surfaced verbatim instead of being replaced by a client-side string.
  Future<Booking> rescheduleBooking({
    required String bookingId,
    required DateTime scheduledStartsAt,
    required DateTime scheduledEndsAt,
  }) async {
    final http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('$_baseUrl/bookings/$bookingId/reschedule'),
            headers: await _getHeaders(),
            body: json.encode({
              'scheduledStartsAt': scheduledStartsAt.millisecondsSinceEpoch,
              'scheduledEndsAt': scheduledEndsAt.millisecondsSinceEpoch,
            }),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 45 seconds, so the new time may not '
        'have been saved. Check this consultation before retrying.',
      );
    }

    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(
      _errorText(response, 'Failed to reschedule the consultation'),
    );
  }

  /// The charges that actually apply to this client for one advocate.
  ///
  /// Review item 1048: whether a free first consultation is still available is
  /// a server decision - only the backend knows this client's history with this
  /// advocate - so the booking screen asks here instead of guessing from a
  /// cached directory list.
  Future<ConsultationPricing> getConsultationPricing(String advocateId) async {
    final http.Response response;
    try {
      response = await http
          .get(
            Uri.parse('$_baseUrl/bookings/pricing/$advocateId'),
            headers: await _getHeaders(),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 30 seconds while loading these '
        'charges, so they are not confirmed yet. Please retry.',
      );
    }

    if (response.statusCode == 200) {
      return ConsultationPricing.fromJson(_unwrapMap(response.body));
    }
    throw Exception(
      _errorText(response, 'Failed to load the consultation charges'),
    );
  }

  /// The signed-in client's consultation charges and recorded payments.
  ///
  /// Review item 1052: the totals and each row's payment status are the
  /// server's, so the screen can show what is owed without recomputing it.
  Future<ClientWallet> getClientWallet() async {
    final http.Response response;
    try {
      response = await http
          .get(
            Uri.parse('$_baseUrl/client/wallet'),
            headers: await _getHeaders(),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 30 seconds while loading your '
        'consultation charges. Please retry.',
      );
    }

    if (response.statusCode == 200) {
      return ClientWallet.fromJson(_unwrapMap(response.body));
    }
    throw Exception(
      _errorText(response, 'Failed to load your consultation charges'),
    );
  }

  /// Notes a payment the client already made to the advocate.
  ///
  /// No money moves through the app: the backend only records the method and
  /// reference against the consultation. It answers 400 for a wrong amount, a
  /// bad method or a missing reference, 403 when the booking belongs to someone
  /// else and 409 when the consultation is not confirmed or already recorded -
  /// each with a message that is passed straight through to the client.
  Future<ClientPaymentRecord> recordPayment({
    required String bookingId,
    required double amount,
    required String method,
    String? reference,
  }) async {
    final trimmedReference = reference?.trim() ?? '';
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$_baseUrl/client/wallet/payments'),
            headers: await _getHeaders(),
            body: json.encode({
              'bookingId': bookingId,
              'amount': amount,
              'method': method,
              if (trimmedReference.isNotEmpty) 'reference': trimmedReference,
            }),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 45 seconds, so the payment may not '
        'have been recorded. Please reopen your consultation charges before '
        'retrying.',
      );
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      return ClientPaymentRecord.fromJson(_unwrapMap(response.body));
    }
    _throwResponseFailure(response, 'Failed to record the payment');
  }

  /// The signed-in applicant's own advocate application (null when none).
  /// Keeps the application status reachable after submitting it.
  Future<LawyerApplication?> getMyApplication() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/lawyer-applications/my'),
      headers: await _getHeaders(),
    );
    if (response.statusCode == 200) {
      return LawyerApplication.fromJson(_unwrapMap(response.body));
    }
    if (response.statusCode == 404) return null;
    throw Exception(_errorText(response, 'Failed to load application status'));
  }

  /// Sets the charges an advocate advertises for chat and call consultations.
  Future<Advocate> updateAdvocateRates({
    required String advocateId,
    double? chatRatePerMinute,
    double? callRatePerMinute,
    bool? freeFirstConsultation,
    bool? isAvailable,
  }) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/advocates/$advocateId/rates'),
      headers: await _getHeaders(),
      body: json.encode({
        if (chatRatePerMinute != null) 'chatRatePerMinute': chatRatePerMinute,
        if (callRatePerMinute != null) 'callRatePerMinute': callRatePerMinute,
        if (freeFirstConsultation != null)
          'freeFirstConsultation': freeFirstConsultation,
        if (isAvailable != null) 'isAvailable': isAvailable,
      }),
    );
    if (response.statusCode == 200) {
      return Advocate.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to update consultation charges'));
  }

  /// Consultations booked with the signed-in advocate (advocate dashboard).
  Future<List<Booking>> getAdvocateBookings() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/advocate/bookings'),
      headers: await _getHeaders(),
    );
    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data.map((j) => Booking.fromJson(j as Map<String, dynamic>)).toList();
    }
    throw Exception(_errorText(response, 'Failed to load your consultations'));
  }

  Future<Booking> acceptAdvocateBooking(String bookingId) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/advocate/bookings/$bookingId/accept'),
      headers: await _getHeaders(),
    );
    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to accept the consultation'));
  }

  Future<Booking> completeAdvocateBooking(String bookingId) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/advocate/bookings/$bookingId/complete'),
      headers: await _getHeaders(),
    );
    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to complete the consultation'));
  }

  /// Declines a consultation request. The record is kept, so the client still
  /// sees what was declined and why; [reason] is what they are shown.
  Future<Booking> declineAdvocateBooking(
    String bookingId, {
    String? reason,
  }) async {
    final http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('$_baseUrl/advocate/bookings/$bookingId/decline'),
            headers: await _getHeaders(),
            body: json.encode({'reason': reason?.trim() ?? ''}),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 45 seconds, so the decline may not '
        'have been recorded. Check this consultation before retrying.',
      );
    }

    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(
      _errorText(response, 'Failed to decline the consultation'),
    );
  }

  /// Moves a consultation the signed-in advocate owns. The backend enforces the
  /// rolling window, so its rejection message is surfaced verbatim instead of
  /// being replaced by a client-side string.
  Future<Booking> rescheduleAdvocateBooking(
    String bookingId, {
    required DateTime startsAt,
    required DateTime endsAt,
    String? reason,
  }) async {
    final trimmedReason = reason?.trim() ?? '';
    final http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('$_baseUrl/advocate/bookings/$bookingId/reschedule'),
            headers: await _getHeaders(),
            body: json.encode({
              'scheduledStartsAt': startsAt.millisecondsSinceEpoch,
              'scheduledEndsAt': endsAt.millisecondsSinceEpoch,
              if (trimmedReason.isNotEmpty) 'reason': trimmedReason,
            }),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'The server did not respond within 45 seconds, so the new time may not '
        'have been saved. Check this consultation before retrying.',
      );
    }

    if (response.statusCode == 200) {
      return Booking.fromJson(_unwrapMap(response.body));
    }
    throw Exception(
      _errorText(response, 'Failed to reschedule the consultation'),
    );
  }

  // Matters
  /// POST /api/matters.
  ///
  /// [idempotencyKey] travels as an `Idempotency-Key` header so the backend can
  /// collapse retries of one intended submission into a single matter. The
  /// backend answers 201 for a new record and 200 when replaying an existing
  /// one; both carry the matter, so the client treats them alike.
  Future<LegalMatter> createMatter({
    required String title,
    required String practiceArea,
    required String state,
    required String language,
    required String urgency,
    required String clientId,
    String? idempotencyKey,
  }) async {
    final headers = await _getHeaders();
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      headers['Idempotency-Key'] = idempotencyKey;
    }

    final response = await http.post(
      Uri.parse('$_baseUrl/matters'),
      headers: headers,
      body: json.encode({
        'title': title,
        'practiceArea': practiceArea,
        'state': state,
        'language': language,
        'urgency': urgency,
        'clientId': clientId,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      return LegalMatter.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to create matter'));
  }

  Future<List<LegalMatter>> getMatters() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/matters/my'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data.map((j) => LegalMatter.fromJson(j as Map<String, dynamic>)).toList();
    }
    throw Exception('Failed to load matters');
  }

  /// PUT /api/matters/{id}.
  ///
  /// The controller maps PUT; it answered the PATCH this used to send with 500
  /// "Request method 'PATCH' is not supported", so every edit failed. Only the
  /// fields the caller set travel, so saving the CNR leaves the conflict flag
  /// alone and vice versa.
  Future<LegalMatter> updateMatter({
    required String matterId,
    String? cnrNumber,
    bool? hasConflict,
  }) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/matters/$matterId'),
      headers: await _getHeaders(),
      body: json.encode({
        if (cnrNumber != null) 'cnrNumber': cnrNumber,
        if (hasConflict != null) 'hasConflict': hasConflict,
      }),
    );

    if (response.statusCode == 200) {
      return LegalMatter.fromJson(_unwrapMap(response.body));
    }
    _throwResponseFailure(response, 'Failed to update the matter');
  }

  // Matter Records
  /// POST /api/matters/{id}/records.
  ///
  /// The record is sent as type/description, the spelling this app speaks; the
  /// backend also stores kind/body and accepts both, so either deployment reads
  /// the request.
  Future<MatterRecord> createMatterRecord({
    required String matterId,
    required String type,
    required String title,
    String? description,
    required String createdBy,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/matters/$matterId/records'),
      headers: await _getHeaders(),
      body: json.encode({
        'matterId': matterId,
        'type': type,
        'title': title,
        'description': description,
        'createdBy': createdBy,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      try {
        return MatterRecord.fromJson(_unwrapMap(response.body));
      } catch (_) {
        // A 2xx means the record is stored even when the echo cannot be read,
        // so this reports what was sent instead of failing an add that worked.
        return MatterRecord(
          id: '',
          matterId: matterId,
          type: type,
          title: title,
          description: description,
          createdAt: DateTime.now(),
          createdBy: createdBy,
        );
      }
    }
    _throwResponseFailure(response, 'Failed to add the record');
  }

  Future<List<MatterRecord>> getMatterRecords(String matterId) async {
    final response = await http.get(
      Uri.parse('$_baseUrl/matters/$matterId/records'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data.map((j) => MatterRecord.fromJson(j as Map<String, dynamic>)).toList();
    }
    throw Exception('Failed to load matter records');
  }

  // Admin review
  /// Lists every advocate application. Requires the Firebase `admin` claim;
  /// the backend answers 403 for anything else.
  Future<List<LawyerApplication>> getLawyerApplications() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/admin/lawyers'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data
          .map((j) => LawyerApplication.fromJson(j as Map<String, dynamic>))
          .toList();
    }
    if (response.statusCode == 403) {
      throw Exception('This account does not have reviewer access.');
    }
    throw Exception('Failed to load advocate applications');
  }

  /// Approves, rejects or suspends an application. The backend also reconciles
  /// the applicant's account, so the returned outcome says whether the
  /// verification badge could actually be applied.
  Future<LawyerReviewOutcome> reviewLawyerApplication({
    required String applicationId,
    required String status,
    String? verificationNote,
  }) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/admin/lawyers/$applicationId/verify'),
      headers: await _getHeaders(),
      body: json.encode({
        'status': status,
        if (verificationNote != null && verificationNote.isNotEmpty)
          'verificationNote': verificationNote,
      }),
    );

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body) as Map<String, dynamic>;
      final data = (decoded['data'] as Map<String, dynamic>?) ?? const {};
      final lawyer = data['lawyer'];
      return LawyerReviewOutcome(
        application: LawyerApplication.fromJson(
            lawyer is Map<String, dynamic> ? lawyer : const {}),
        accountLinked: data['accountLinked'] == true,
        message: (decoded['message'] ?? '').toString(),
      );
    }
    if (response.statusCode == 403) {
      throw Exception('This account does not have reviewer access.');
    }
    throw Exception('Failed to update the application');
  }
}
