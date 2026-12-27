import 'package:flutter/material.dart';
import '../models/booking.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

class BookingsProvider with ChangeNotifier {
  final ApiService _apiService = ApiService(AuthService());

  List<Booking> _bookings = [];
  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _error;
  String? _statusFilter;

  List<Booking> get bookings => _bookings;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get statusFilter => _statusFilter;

  /// True once the list has been fetched successfully. Callers that reason
  /// about "no booking yet" (the free-first rule) must be able to tell an empty
  /// list apart from a list that simply has not arrived.
  bool get hasLoaded => _hasLoaded;

  List<Booking> get filteredBookings {
    if (_statusFilter == null || _statusFilter!.isEmpty) {
      return _bookings;
    }
    return _bookings.where((b) => b.status == _statusFilter).toList();
  }

  Future<void> loadBookings() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _bookings = await _apiService.getMyBookings();
      _hasLoaded = true;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> createBooking({
    required String advocateId,
    required String advocateName,
    required String clientId,
    required String mode,
    required DateTime scheduledStartsAt,
    String? clientNote,
    String? practiceArea,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _apiService.createBooking(
        advocateId: advocateId,
        advocateName: advocateName,
        clientId: clientId,
        mode: mode,
        scheduledStartsAt: scheduledStartsAt,
        clientNote: clientNote,
        practiceArea: practiceArea,
      );
      await loadBookings();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateBookingStatus({
    required String bookingId,
    required String status,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _apiService.updateBookingStatus(
        bookingId: bookingId,
        status: status,
      );
      await loadBookings();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  /// Re-reads one consultation so a detail view reflects the server's state.
  /// Returns null when the refresh fails: the caller already holds a snapshot.
  Future<Booking?> refreshBooking(String bookingId) async {
    try {
      final booking = await _apiService.getBooking(bookingId);
      _replace(booking);
      return booking;
    } catch (_) {
      return null;
    }
  }

  /// Cancels but never deletes: the backend retains the record with the reason.
  Future<Booking> cancelBooking({
    required String bookingId,
    required String reason,
  }) async {
    final booking = await _apiService.cancelBooking(
      bookingId: bookingId,
      reason: reason,
    );
    _replace(booking);
    return booking;
  }

  Future<Booking> rescheduleBooking({
    required String bookingId,
    required DateTime scheduledStartsAt,
    required DateTime scheduledEndsAt,
  }) async {
    final booking = await _apiService.rescheduleBooking(
      bookingId: bookingId,
      scheduledStartsAt: scheduledStartsAt,
      scheduledEndsAt: scheduledEndsAt,
    );
    _replace(booking);
    return booking;
  }

  /// Keeps the list in step with a single-record change without clearing it, so
  /// cancelling or rescheduling never flashes an empty list behind the user.
  void _replace(Booking booking) {
    final index = _bookings.indexWhere((b) => b.id == booking.id);
    final next = List<Booking>.from(_bookings);
    if (index == -1) {
      next.add(booking);
    } else {
      next[index] = booking;
    }
    _bookings = next;
    _hasLoaded = true;
    notifyListeners();
  }

  void setStatusFilter(String? status) {
    _statusFilter = status;
    notifyListeners();
  }
}
