import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/booking.dart';
import '../../models/lawyer_application.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/advocate_scaffold.dart';
import '../../widgets/booking_status_chip.dart';
import 'advocate_consultation_detail_screen.dart';

/// Advocate-side workspace: consultation requests, accept/complete actions and
/// an earnings summary derived from completed, billable minutes.
///
/// Review item 1026: advocates previously landed on the client consultation
/// list, which offered no way to accept or decline work. Review item 1010: the
/// figures here are arithmetic on real bookings and the advocate's own rates —
/// no balance is invented. Review item 1030: the wallet screen carries the
/// settled view, including withdrawal requests that are reviewed by hand.
/// Review item 1041: the summary is no longer conditional on both calls
/// succeeding. The application and the bookings list load independently, so an
/// advocate whose application is still pending (the bookings endpoint answers
/// 403 "Not an active lawyer" for them) still sees the earnings section, at zero,
/// with the failure stated inline.
///
/// Review item 1047: this is the advocate's landing page. It used to carry
/// a back arrow that fell through to the client home path, where the role
/// guard bounced an advocate straight back here - a button wired to
/// nowhere. The screen now sits in [AdvocateScaffold], whose four tabs are
/// root destinations, so there is no arrow because there is nothing to pop.
/// Review item 1049: a card opens the consultation itself, so a request can
/// be declined or moved to another slot and an accepted consultation
/// cancelled - actions the dashboard alone did not offer. Accept and Mark
/// complete stay on the card, where they were.
class AdvocateDashboardScreen extends StatefulWidget {
  const AdvocateDashboardScreen({super.key});

  @override
  State<AdvocateDashboardScreen> createState() => _AdvocateDashboardScreenState();
}

class _AdvocateDashboardScreenState extends State<AdvocateDashboardScreen> {
  final ApiService _api = ApiService(AuthService());

  List<Booking> _bookings = [];
  LawyerApplication? _application;
  bool _isLoading = true;
  /// Tracked per call: a failure in one half must not blank the other half.
  String? _applicationError;
  String? _bookingsError;
  String? _statusFilter;
  String? _busyBookingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _applicationError = null;
      _bookingsError = null;
    });

    // Deliberately two awaits rather than one try block: these calls fail
    // independently, and a pending application only breaks the bookings one.
    // Both are awaited so the screen never renders half-loaded state.
    LawyerApplication? application;
    String? applicationError;
    List<Booking> bookings = const [];
    String? bookingsError;

    try {
      application = await _api.getMyApplication();
    } catch (e) {
      applicationError = _message(e);
    }

    try {
      bookings = await _api.getAdvocateBookings();
    } catch (e) {
      bookingsError = _message(e);
    }

    if (!mounted) return;
    setState(() {
      // Keep the last good copy when a call fails: a refresh must not erase
      // figures the advocate was already reading.
      if (applicationError == null) _application = application;
      if (bookingsError == null) _bookings = bookings;
      _applicationError = applicationError;
      _bookingsError = bookingsError;
      _isLoading = false;
    });
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  /// A pending application makes the bookings endpoint answer 403
  /// "Not an active lawyer". That is a state to explain, not a crash.
  bool get _awaitingApproval {
    final message = (_bookingsError ?? '').toLowerCase();
    return message.contains('active lawyer') || message.contains('403');
  }

  Future<void> _accept(Booking booking) async {
    setState(() => _busyBookingId = booking.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.acceptAdvocateBooking(booking.id);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Consultation accepted'),
          backgroundColor: AppTheme.green,
        ),
      );
      await _load();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busyBookingId = null);
    }
  }

  Future<void> _complete(Booking booking) async {
    setState(() => _busyBookingId = booking.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.completeAdvocateBooking(booking.id);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Consultation marked complete'),
          backgroundColor: AppTheme.green,
        ),
      );
      await _load();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busyBookingId = null);
    }
  }

  List<Booking> get _visibleBookings {
    if (_statusFilter == null || _statusFilter!.isEmpty) return _bookings;
    return _bookings.where((b) => b.status == _statusFilter).toList();
  }

  double get _chatRate => _application?.chatRatePerMinute ?? 0;
  double get _callRate => _application?.callRatePerMinute ?? 0;
  bool get _ratesKnown => _application != null;

  /// Accrued is completed minutes multiplied by the advocate's own rate. When
  /// the rates could not be loaded while completed minutes exist, a rupee figure
  /// would be invented, so a dash is shown instead of a false zero.
  String get _accruedLabel {
    if (!_ratesKnown && _billableMinutes > 0) return '—';
    return '₹${_accruedRupees.toStringAsFixed(0)}';
  }

  String get _chargesLine {
    if (!_ratesKnown) {
      return _applicationError == null
          ? 'You have not set consultation charges yet.'
          : 'Your charges could not be loaded, so accrued cannot be calculated.';
    }
    if (_chatRate <= 0 && _callRate <= 0) {
      return 'You have not set consultation charges yet.';
    }
    return 'Your charges: chat ₹${_chatRate.toStringAsFixed(0)}/min · '
        'call ₹${_callRate.toStringAsFixed(0)}/min'
        '${_application?.freeFirstConsultation == true ? ' · first consultation free' : ''}';
  }

  /// Completed minutes multiplied by the advocate's own advertised rate.
  double get _accruedRupees {
    var total = 0.0;
    for (final booking in _bookings) {
      if (booking.status != 'completed') continue;
      final rate = booking.mode == 'call' ? _callRate : _chatRate;
      total += booking.billableMinutes * rate;
    }
    return total;
  }

  int get _billableMinutes {
    var total = 0;
    for (final booking in _bookings) {
      if (booking.status != 'completed') continue;
      total += booking.billableMinutes;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    // Review item 1047: the dashboard is the advocate's root screen, so its
    // chrome is the shared shell. The four destinations live in the bottom bar
    // and the old back arrow - which pointed at a client-only path and bounced
    // an advocate straight back here - is removed rather than rewired.
    return AdvocateScaffold(
      currentIndex: 0,
      title: 'Advocate dashboard',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _isLoading ? null : _load,
        ),
      ],
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _buildSummary(),
            _buildStatusFilters(),
            _buildBookings(),
          ],
        ),
      ),
    );
  }

  /// Review item 1049: the card and the Consultations tab open the same detail
  /// screen, so the two entry points cannot drift apart. The list is reloaded on
  /// the way back because the detail screen can accept, decline, reschedule,
  /// complete or cancel.
  Future<void> _openDetail(Booking booking) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdvocateConsultationDetailScreen(booking: booking),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  Widget _buildSummary() {
    final application = _application;
    final status = application?.status ?? 'pending';
    final approved = status == 'active';
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                approved ? Icons.verified_user_outlined : Icons.hourglass_empty,
                color: approved ? AppTheme.green : Colors.orange,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  approved
                      ? 'Approved - you are listed in the directory'
                      : application == null && _applicationError != null
                          ? 'Application status unavailable'
                          : 'Application ${status == 'pending' ? 'under review' : status}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              TextButton(
                onPressed: () => context.go('/my-application'),
                child: const Text('Status'),
              ),
            ],
          ),
          if (_applicationError != null) ...[
            const SizedBox(height: 8),
            _inlineProblem(
              'Application status could not be loaded',
              _applicationError!,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _metric(
                  'Billable minutes',
                  '$_billableMinutes',
                  Icons.timer_outlined,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metric(
                  'Accrued',
                  _accruedLabel,
                  Icons.account_balance_wallet_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Accrued is completed minutes x your agreed rate. The wallet holds '
            'the settled view: total earned, consultation-wise revenue, balance '
            'and withdrawal requests.',
            style: TextStyle(fontSize: 11, color: Colors.grey[600], height: 1.4),
          ),
          if (_bookingsError != null) ...[
            const SizedBox(height: 10),
            _inlineProblem(
              'Consultations and earnings could not be loaded',
              _awaitingApproval
                  ? '${_bookingsError!} No consultation request can reach you '
                      'until your application is approved.'
                  : _bookingsError!,
            ),
          ] else if (_billableMinutes == 0) ...[
            const SizedBox(height: 10),
            // Review item 1041: this section exists from the first login, so an
            // advocate with no finished work sees an empty state rather than
            // nothing at all.
            Text(
              'No completed consultations yet. Earnings appear here as soon as '
              'you mark one complete.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[700],
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(_chargesLine, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          _buildWalletEntry(),
        ],
      ),
    );
  }

  /// One failed call, stated where its figures are, with its own Retry. The
  /// rest of the screen keeps working.
  Widget _inlineProblem(String title, String detail) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, size: 16, color: Colors.orange),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              TextButton(
                onPressed: _isLoading ? null : _load,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('Retry', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          Text(
            detail,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey[800],
              height: 1.4,
            ),
          ),
          if (_awaitingApproval) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => context.go('/my-application'),
              child: const Text('Check application status'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metric(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.saffron.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppTheme.saffron),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  /// Review item 1030: entry point to earnings, consultation-wise revenue and
  /// withdrawal requests. The route is registered with the rest of the advocate
  /// routes; pushing keeps the dashboard underneath when the user goes Back.
  Widget _buildWalletEntry() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.push('/advocate/wallet'),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.navy.withOpacity(0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.navy.withOpacity(0.15)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppTheme.navy,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Wallet & earnings',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Balance, consultation-wise revenue and withdrawal requests',
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppTheme.navy),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildStatusFilter('All', null),
            _buildStatusFilter('Requested', 'requested'),
            _buildStatusFilter('Accepted', 'accepted'),
            _buildStatusFilter('Completed', 'completed'),
            _buildStatusFilter('Declined', 'declined'),
            _buildStatusFilter('Cancelled', 'cancelled'),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusFilter(String label, String? status) {
    final isSelected = _statusFilter == status;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          setState(() => _statusFilter = selected ? status : null);
        },
        selectedColor: AppTheme.saffron.withOpacity(0.2),
        checkmarkColor: AppTheme.saffron,
      ),
    );
  }

  Widget _buildBookings() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_bookingsError != null) {
      // The reason and the Retry already sit in the summary above; this keeps
      // the list area honest instead of repeating the same failure twice.
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(Icons.event_busy, size: 56, color: Colors.grey),
            const SizedBox(height: 12),
            const Text(
              'Consultation requests unavailable',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              _awaitingApproval
                  ? 'Requests appear here once your application is approved. '
                      'The earnings summary above stays available meanwhile.'
                  : 'This list could not be loaded. Retry from the summary '
                      'above.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    final bookings = _visibleBookings;
    if (bookings.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(Icons.event_busy, size: 56, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              _bookings.isEmpty
                  ? 'No consultation requests yet'
                  : 'No ${_statusFilter ?? ''} requests',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            const Text(
              'Requests appear here as soon as a client books with you.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Column(
      children: bookings.map(_buildBookingCard).toList(),
    );
  }

  Widget _buildBookingCard(Booking booking) {
    final isBusy = _busyBookingId == booking.id;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      clipBehavior: Clip.antiAlias,
      // Review item 1049: the whole card is the way in, so a request can be
      // declined or moved to another slot and an accepted consultation
      // cancelled from one place, rather than only being acceptable and
      // completable here.
      child: InkWell(
        onTap: isBusy ? null : () => _openDetail(booking),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      DateFormat('EEE, d MMM yyyy · h:mm a')
                          .format(booking.scheduledStartsAt),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  // Round 7 (1060/1064): the server derives a missed state for
                  // a slot that has passed, so this must read the derived
                  // status or the dashboard keeps calling it Accepted.
                  BookingStatusChip(status: booking.displayStatus),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    booking.mode == 'chat' ? Icons.chat : Icons.call,
                    size: 16,
                    color: AppTheme.saffron,
                  ),
                  const SizedBox(width: 6),
                  Text(booking.mode.toUpperCase()),
                  const SizedBox(width: 12),
                  Text(
                    'Ref ${booking.reference}',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ),
              if (booking.clientNote != null &&
                  booking.clientNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Client note: ${booking.clientNote}',
                  style: TextStyle(color: Colors.grey[800], fontSize: 13),
                ),
              ],
              if (booking.status == 'requested' ||
                  booking.status == 'accepted') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (booking.status == 'requested')
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isBusy ? null : () => _accept(booking),
                          icon: const Icon(Icons.check, size: 18),
                          label: const Text('Accept'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.green,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    if (booking.status == 'accepted')
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isBusy ? null : () => _complete(booking),
                          icon: const Icon(Icons.done_all, size: 18),
                          label: const Text('Mark complete'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.navy,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              // Review item 1049: Accept and Mark complete are two of the five
              // transitions; declining, rescheduling and cancelling live one tap
              // away, so the card says the rest are there.
              Row(
                children: [
                  const Icon(
                    Icons.touch_app_outlined,
                    size: 14,
                    color: AppTheme.saffron,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _cardHint(booking),
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 18, color: Colors.grey[500]),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _cardHint(Booking booking) {
    switch (booking.status) {
      case 'requested':
        return 'Tap to decline or reschedule this request';
      case 'accepted':
        return 'Tap to reschedule or cancel this consultation';
      default:
        return 'Tap to view this consultation';
    }
  }
}
