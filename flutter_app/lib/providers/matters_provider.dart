import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import '../models/legal_matter.dart';
import '../models/matter_record.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

class MattersProvider with ChangeNotifier {
  final ApiService _apiService = ApiService(AuthService());

  List<LegalMatter> _matters = [];
  Map<String, List<MatterRecord>> _records = {};
  bool _isLoading = false;
  String? _error;

  /// Idempotency state for the submission currently being composed.
  ///
  /// One key is generated per intended submission and reused for every retry
  /// of that submission (failed request, double tap). It is cleared after a
  /// successful create or when the caller explicitly cancels, so the next
  /// submission starts with a fresh key.
  String? _pendingIdempotencyKey;
  String? _pendingSubmissionSignature;

  /// Creates that are on the wire, keyed by idempotency key, so a second tap
  /// for the same submission joins the first request instead of issuing one.
  final Map<String, Future<void>> _inFlightCreates = {};

  List<LegalMatter> get matters => _matters;
  Map<String, List<MatterRecord>> get records => _records;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Key that the next attempt of the pending submission will carry, or null
  /// when no submission is pending.
  String? get pendingIdempotencyKey => _pendingIdempotencyKey;

  Future<void> loadMatters() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _matters = await _apiService.getMatters();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Drops the pending submission key. Call when the compose form is
  /// dismissed without a successful create (Cancel, sheet closed) so an
  /// abandoned submission never borrows the next one's idempotency key.
  void cancelPendingCreation() {
    _pendingIdempotencyKey = null;
    _pendingSubmissionSignature = null;
  }

  String _generateIdempotencyKey() {
    final random = Random.secure();
    final randomBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final randomHex =
        randomBytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    return '$timestamp-$randomHex';
  }

  String _submissionSignature({
    required String title,
    required String practiceArea,
    required String state,
    required String language,
    required String urgency,
    required String clientId,
  }) {
    return json.encode({
      'title': title,
      'practiceArea': practiceArea,
      'state': state,
      'language': language,
      'urgency': urgency,
      'clientId': clientId,
    });
  }

  void _clearInFlight(String key, Future<void> future) {
    if (identical(_inFlightCreates[key], future)) {
      _inFlightCreates.remove(key);
    }
  }

  /// Creates a matter with at-most-once semantics for a submission.
  ///
  /// [idempotencyKey] is optional so existing call sites keep compiling: when
  /// omitted the provider owns the key lifecycle (generate on the first
  /// attempt, reuse on retries, rotate after success or
  /// [cancelPendingCreation]). A create already in flight for the same key
  /// returns that same future rather than starting a second request.
  Future<void> createMatter({
    required String title,
    required String practiceArea,
    required String state,
    required String language,
    required String urgency,
    required String clientId,
    String? idempotencyKey,
  }) {
    final signature = _submissionSignature(
      title: title,
      practiceArea: practiceArea,
      state: state,
      language: language,
      urgency: urgency,
      clientId: clientId,
    );

    final String key;
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      key = idempotencyKey;
    } else if (_pendingIdempotencyKey != null &&
        _pendingSubmissionSignature == signature) {
      key = _pendingIdempotencyKey!;
    } else {
      key = _generateIdempotencyKey();
      _pendingIdempotencyKey = key;
      _pendingSubmissionSignature = signature;
    }

    final inFlight = _inFlightCreates[key];
    if (inFlight != null) {
      return inFlight;
    }

    final future = _sendCreate(
      idempotencyKey: key,
      title: title,
      practiceArea: practiceArea,
      state: state,
      language: language,
      urgency: urgency,
      clientId: clientId,
    );
    _inFlightCreates[key] = future;
    // `then` (not `whenComplete`) so a failed create does not leave an
    // unhandled error on the derived future.
    future.then<void>(
      (_) => _clearInFlight(key, future),
      onError: (Object _) => _clearInFlight(key, future),
    );
    return future;
  }

  Future<void> _sendCreate({
    required String idempotencyKey,
    required String title,
    required String practiceArea,
    required String state,
    required String language,
    required String urgency,
    required String clientId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _apiService.createMatter(
        title: title,
        practiceArea: practiceArea,
        state: state,
        language: language,
        urgency: urgency,
        clientId: clientId,
        idempotencyKey: idempotencyKey,
      );
      if (_pendingIdempotencyKey == idempotencyKey) {
        cancelPendingCreation();
      }
      await loadMatters();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  /// Saves an edit to one matter.
  ///
  /// The failure is recorded for the screen's error state and then rethrown,
  /// because the caller is what tells the user whether the edit landed: while
  /// this swallowed the error, every failed edit was reported as a success.
  Future<void> updateMatter({
    required String matterId,
    String? cnrNumber,
    bool? hasConflict,
  }) async {
    try {
      await _apiService.updateMatter(
        matterId: matterId,
        cnrNumber: cnrNumber,
        hasConflict: hasConflict,
      );
      await loadMatters();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> loadRecords(String matterId) async {
    try {
      List<MatterRecord> records = await _apiService.getMatterRecords(matterId);
      _records[matterId] = records;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> addRecord({
    required String matterId,
    required String type,
    required String title,
    String? description,
    required String createdBy,
  }) async {
    try {
      await _apiService.createMatterRecord(
        matterId: matterId,
        type: type,
        title: title,
        description: description,
        createdBy: createdBy,
      );
      await loadRecords(matterId);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }
}
