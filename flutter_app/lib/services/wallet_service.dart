import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants.dart';
import '../models/wallet.dart';
import 'auth_service.dart';

/// Advocate wallet calls.
///
/// These live outside `ApiService` so this feature can ship without touching
/// the shared client, but they use the very same backend contract: the hosted
/// base URL from [AppConstants] and the Firebase ID token that [AuthService]
/// hands to `ApiService`.
class WalletService {
  final AuthService _authService;
  final String _baseUrl = AppConstants.apiBaseUrl;

  WalletService(this._authService);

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
    return decoded as Map<String, dynamic>;
  }

  List<dynamic> _unwrapList(String body) {
    final decoded = json.decode(body);
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      return (decoded['data'] as List<dynamic>?) ?? [];
    }
    return decoded as List<dynamic>;
  }

  String _errorText(http.Response response, String fallback) {
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message'];
        if (message is String && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Non-JSON error page: fall through to the fallback.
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

  /// Balances plus one row per completed consultation.
  Future<AdvocateWallet> getWallet() async {
    final headers = await _getHeaders();
    final response = await _send(
      () => http.get(Uri.parse('$_baseUrl/advocate/wallet'), headers: headers),
    );
    if (response.statusCode == 200) {
      return AdvocateWallet.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to load your wallet'));
  }

  /// The advocate's withdrawal requests, newest first.
  Future<List<WithdrawalRecord>> getWithdrawals() async {
    final headers = await _getHeaders();
    final response = await _send(
      () => http.get(
        Uri.parse('$_baseUrl/advocate/wallet/withdrawals'),
        headers: headers,
      ),
    );
    if (response.statusCode == 200) {
      final data = _unwrapList(response.body);
      return data
          .whereType<Map>()
          .map((j) => WithdrawalRecord.fromJson(Map<String, dynamic>.from(j)))
          .toList();
    }
    throw Exception(_errorText(response, 'Failed to load your withdrawal requests'));
  }

  /// Records a request for manual review; it does not trigger a payout.
  Future<WithdrawalRecord> requestWithdrawal({
    required double amount,
    String? note,
  }) async {
    final headers = await _getHeaders();
    final response = await _send(
      () => http.post(
        Uri.parse('$_baseUrl/advocate/wallet/withdrawals'),
        headers: headers,
        body: json.encode({
          'amount': amount,
          if (note != null && note.isNotEmpty) 'note': note,
        }),
      ),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return WithdrawalRecord.fromJson(_unwrapMap(response.body));
    }
    throw Exception(_errorText(response, 'Failed to submit the withdrawal request'));
  }
}
