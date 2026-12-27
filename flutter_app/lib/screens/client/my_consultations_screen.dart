import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../providers/bookings_provider.dart';
import '../../models/booking.dart';
import '../../widgets/booking_status_chip.dart';
import '../../widgets/app_scaffold.dart';
import 'client_wallet_screen.dart';
import 'consultation_detail_screen.dart';

class MyConsultationsScreen extends StatefulWidget {
  const MyConsultationsScreen({super.key});

  @override
  State<MyConsultationsScreen> createState() => _MyConsultationsScreenState();
}

class _MyConsultationsScreenState extends State<MyConsultationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookingsProvider>().loadBookings();
    });
  }

  Future<void> _refresh() async {
    await context.read<BookingsProvider>().loadBookings();
  }

  /// Pushes the detail screen directly: the consultations list owns this entry
  /// point, so no top-level route has to be added to the shared router.
  Future<void> _openDetail(Booking booking) async {
    final provider = context.read<BookingsProvider>();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConsultationDetailScreen(booking: booking),
      ),
    );
    // The detail screen can cancel or reschedule, so reconcile the list with the
    // server once it closes rather than trusting the copy rendered before.
    await provider.loadBookings();
  }

  /// Review item 1052: the consultation payments record, opened for one
  /// consultation where it came from a card, or for the whole list from the
  /// header. Pushed directly, so no route is added to the shared router.
  Future<void> _openWallet({String? bookingId}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClientWalletScreen(focusBookingId: bookingId),
      ),
    );
    if (!mounted) return;
    // Recording a payment changes nothing on the booking itself, but the list is
    // re-read anyway so a status changed elsewhere is not left on screen.
    await context.read<BookingsProvider>().loadBookings();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BookingsProvider>();

    return AppScaffold(
      currentIndex: 2,
      title: 'My Consultations',
      child: Column(
        children: [
          _buildBookNewAction(context),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: _buildBookingsList(provider),
            ),
          ),
        ],
      ),
    );
  }

  /// Repeat-booking entry point: the list previously offered no way to
  /// start another consultation.
  Widget _buildBookNewAction(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => context.go('/advocates'),
              icon: const Icon(Icons.add),
              label: const Text('Book new consultation'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.saffron,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _openWallet(),
              icon: const Icon(
                Icons.account_balance_wallet_outlined,
                size: 18,
              ),
              label: const Text('Consultation payments'),
              style: TextButton.styleFrom(foregroundColor: AppTheme.navy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingsList(BookingsProvider provider) {
    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null) {
      return ListView(
        children: [
          const SizedBox(height: 100),
          Center(
            child: Column(
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text('Error: ${provider.error}'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => provider.loadBookings(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final bookings = provider.bookings;

    if (bookings.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Center(
            child: Column(
              children: [
                const Icon(Icons.event_busy, size: 64, color: Colors.grey),
                const SizedBox(height: 16),
                const Text(
                  'No consultations yet',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Book a consultation with an advocate',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () => context.go('/advocates'),
                  icon: const Icon(Icons.search),
                  label: const Text('Find an Advocate'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.saffron,
                    foregroundColor: Colors.white,
                  ),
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
      itemBuilder: (context, index) {
        final booking = bookings[index];
        return Card(
          // Stable per-consultation key: the QA agent addresses one row rather
          // than a position in a list the server may reorder.
          key: ValueKey('consultation_row_${booking.id}'),
          margin: const EdgeInsets.only(bottom: 12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            // Review item 1039: the whole card is the way in, so an existing
            // consultation can be opened, moved or cancelled.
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
                          _getInitials(booking.advocateName),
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
                              booking.advocateName,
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
                      BookingStatusChip(
                        key: const Key('consultation_status_chip'),
                        status: booking.displayStatus,
                      ),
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
                  const SizedBox(height: 8),
                  _buildChargeLine(booking),
                  if (booking.clientNote != null &&
                      booking.clientNote!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Note: ${booking.clientNote}',
                      style: TextStyle(color: Colors.grey[700], fontSize: 14),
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
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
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
      },
    );
  }

  /// Review items 1060 and 1064: a consultation whose slot has passed says so
  /// on the row, so the derived "missed" chip is not the only thing carrying it
  /// and the row stops reading as if the consultation were still ahead.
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

  /// What tapping the row offers. A passed slot cannot be rescheduled as if it
  /// were still to come, so the hint names moving it instead.
  String _rowHint(Booking booking) {
    if (booking.isMissedStatus) {
      return 'The scheduled time has passed - tap to view or reschedule';
    }
    if (booking.canBeManaged) {
      return 'Tap to view, reschedule or cancel';
    }
    return 'Tap to view details';
  }

  /// Review item 1052: what this consultation costs, on the row itself, plus
  /// the way into its payment record.
  ///
  /// A declined or cancelled consultation is never billed, and the free-first
  /// case reads as zero because the backend said so - neither is a missing
  /// figure dressed up as a price.
  Widget _buildChargeLine(Booking booking) {
    return Row(
      children: [
        Icon(
          booking.isBillable
              ? Icons.receipt_long_outlined
              : Icons.do_not_disturb_on_outlined,
          size: 14,
          color: booking.isBillable ? AppTheme.saffron : Colors.grey[600],
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            _chargeLabel(booking),
            style: TextStyle(fontSize: 12, color: Colors.grey[800]),
          ),
        ),
        TextButton(
          onPressed: () => _openWallet(bookingId: booking.id),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.navy,
            minimumSize: const Size(0, 28),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('Payments', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  String _chargeLabel(Booking booking) {
    if (!booking.isBillable) {
      return booking.isDeclined
          ? 'Declined by the advocate - not billable'
          : 'Cancelled - not billable';
    }
    if (booking.freeFirstApplied) {
      return 'First consultation free - ₹0';
    }
    if (booking.appliedRatePerMinute > 0 && booking.billableMinutes > 0) {
      final rate = booking.appliedRatePerMinute.toStringAsFixed(0);
      return '${booking.billableMinutes} min × ₹$rate/min = '
          '₹${booking.chargeAmount.toStringAsFixed(0)}';
    }
    return 'Charge not stated';
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}
