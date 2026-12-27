import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/booking.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/advocate_scaffold.dart';
import '../../widgets/booking_status_chip.dart';
import 'advocate_consultation_detail_screen.dart';

/// Every consultation booked with the signed-in advocate, and the way into each
/// one.
///
/// Review item 1049: the dashboard listed requests but a card opened nothing,
/// so an advocate could accept or complete and nothing else. This is the full
/// list — every status, filterable — and each row opens the detail screen where
/// a request can be declined or rescheduled and an accepted consultation
/// completed or cancelled.
class AdvocateConsultationsScreen extends StatefulWidget {
  const AdvocateConsultationsScreen({super.key});

  @override
  State<AdvocateConsultationsScreen> createState() =>
      _AdvocateConsultationsScreenState();
}

class _AdvocateConsultationsScreenState
    extends State<AdvocateConsultationsScreen> {
  final ApiService _api = ApiService(AuthService());

  List<Booking> _bookings = [];
  bool _isLoading = true;
  String? _error;
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final bookings = await _api.getAdvocateBookings();
      if (!mounted) return;
      setState(() {
        _bookings = bookings;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // The last good list is kept when a refresh fails: an error is not a
        // reason to erase consultations the advocate was already reading.
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  /// A pending application makes the bookings endpoint answer 403
  /// "Not an active lawyer". That is a state to explain, not a crash.
  bool get _awaitingApproval {
    final message = (_error ?? '').toLowerCase();
    return message.contains('active lawyer') || message.contains('403');
  }

  List<Booking> get _visibleBookings {
    if (_statusFilter == null || _statusFilter!.isEmpty) return _bookings;
    return _bookings.where((b) => b.status == _statusFilter).toList();
  }

  /// Opens one consultation and reconciles the list on the way back: the detail
  /// screen can accept, decline, reschedule, complete or cancel.
  Future<void> _openDetail(Booking booking) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdvocateConsultationDetailScreen(booking: booking),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return AdvocateScaffold(
      currentIndex: 1,
      title: 'Consultations',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _isLoading ? null : _load,
        ),
      ],
      child: Column(
        children: [
          _buildStatusFilters(),
          if (_error != null && _bookings.isNotEmpty) _buildStaleNotice(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _buildBody(),
            ),
          ),
        ],
      ),
    );
  }

  /// A refresh that failed on top of a good list: the list is still worth
  /// reading, so it stays, and the failure is named rather than swallowed.
  Widget _buildStaleNotice() {
    return Container(
      width: double.infinity,
      color: Colors.orange.withOpacity(0.08),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 16, color: Colors.orange),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'This list may be out of date: ${_error!}',
              style: TextStyle(fontSize: 11, color: Colors.grey[800]),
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
    );
  }

  Widget _buildStatusFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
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

  Widget _buildBody() {
    if (_isLoading && _bookings.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _bookings.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                const Icon(Icons.event_busy, size: 56, color: Colors.grey),
                const SizedBox(height: 12),
                Text(
                  _awaitingApproval
                      ? 'Consultations appear here once your application is '
                          'approved'
                      : 'Your consultations could not be loaded',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _awaitingApproval
                      ? '${_error!} No consultation request can reach you until '
                          'your application is approved.'
                      : _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, height: 1.4),
                ),
                const SizedBox(height: 16),
                ElevatedButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ],
      );
    }

    final bookings = _visibleBookings;
    if (bookings.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                const Icon(Icons.event_busy, size: 56, color: Colors.grey),
                const SizedBox(height: 12),
                Text(
                  _bookings.isEmpty
                      ? 'No consultations yet'
                      : 'No ${_statusFilter ?? ''} consultations',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Consultations appear here as soon as a client books with you.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: bookings.length,
      itemBuilder: (context, index) => _buildBookingCard(bookings[index]),
    );
  }

  /// The client's alias where the backend supplies one, and a neutral label
  /// where it does not, rather than a guessed name.
  String _clientLabel(Booking booking) {
    final alias = (booking.clientAlias ?? '').trim();
    return alias.isEmpty ? 'Client' : alias;
  }

  Widget _buildBookingCard(Booking booking) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(booking),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppTheme.saffron,
                    child: Text(
                      _getInitials(_clientLabel(booking)),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _clientLabel(booking),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('EEE, MMM d, yyyy • h:mm a')
                              .format(booking.scheduledStartsAt),
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  BookingStatusChip(status: booking.displayStatus),
                ],
              ),
              if (booking.isMissedStatus) ...[
                const SizedBox(height: 8),
                _buildMissedLine(booking),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    booking.mode == 'chat' ? Icons.chat : Icons.call,
                    size: 16,
                    color: AppTheme.saffron,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    booking.mode.toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const Spacer(),
                  Text(
                    'Ref ${booking.reference}',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ),
              if (booking.clientNote != null && booking.clientNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Client note: ${booking.clientNote}',
                  style: TextStyle(color: Colors.grey[800], fontSize: 13),
                ),
              ],
              const SizedBox(height: 10),
              // States the affordance explicitly: the actions used to be
              // unreachable because nothing looked tappable.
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
                      _rowHint(booking),
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Colors.grey[500],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Review items 1060 and 1064: a row whose slot has gone by says so, so the
  /// derived "missed" chip is not the only thing telling the advocate.
  Widget _buildMissedLine(Booking booking) {
    final slot = DateFormat('EEE, MMM d, yyyy \u2022 h:mm a')
        .format(booking.scheduledStartsAt);
    return Row(
      children: [
        const Icon(Icons.history_toggle_off, size: 14, color: Colors.brown),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            'Scheduled $slot - this time has passed',
            style: const TextStyle(fontSize: 12, color: Colors.brown),
          ),
        ),
      ],
    );
  }

  String _rowHint(Booking booking) {
    // A request whose slot has gone by cannot be accepted as though it were
    // still ahead, so the hint offers to move it instead.
    if (booking.isMissedStatus) {
      return 'The scheduled time has passed - tap to view or reschedule';
    }
    switch (booking.status) {
      case 'requested':
        return 'Tap to accept, decline or reschedule';
      case 'accepted':
        return 'Tap to complete, reschedule or cancel';
      default:
        return 'Tap to view details';
    }
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}