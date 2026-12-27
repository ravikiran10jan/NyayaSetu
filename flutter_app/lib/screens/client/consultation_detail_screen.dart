import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/booking.dart';
import '../../providers/bookings_provider.dart';
import '../../widgets/booking_status_chip.dart';
import 'client_wallet_screen.dart';

/// One consultation, with the actions that are valid for its status.
///
/// Review item 1039: a card in My Consultations opened nothing, so an existing
/// consultation could not be inspected, moved or cancelled. This screen is
/// pushed directly from that list with [Navigator.push] instead of being
/// registered as a route, which keeps the consultations list the only owner of
/// this entry point and leaves the shared router untouched.
class ConsultationDetailScreen extends StatefulWidget {
  final Booking booking;

  const ConsultationDetailScreen({super.key, required this.booking});

  @override
  State<ConsultationDetailScreen> createState() =>
      _ConsultationDetailScreenState();
}

class _ConsultationDetailScreenState extends State<ConsultationDetailScreen> {
  // Mirrors the window the backend enforces on both create and reschedule.
  static const Duration _minimumLeadTime = Duration(minutes: 15);
  static const Duration _maximumHorizon = Duration(days: 90);
  // Suggestions start comfortably past the floor: a slot that only just clears
  // 15 minutes ages out of the rolling window while the pickers are still open,
  // which is what produced the earlier "Scheduled time must be between 15
  // minutes and 90 days from now" rejection on an accepted slot.
  static const Duration _comfortableLeadTime = Duration(minutes: 30);

  static final DateFormat _slotFormat =
      DateFormat("EEE, MMM d, yyyy \u2022 h:mm a");
  static final DateFormat _stampFormat = DateFormat("d MMM yyyy, h:mm a");

  late Booking _booking = widget.booking;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // The list may be older than the server (an advocate can accept at any
      // time), so pull the authoritative copy. A failure is silent: the
      // snapshot we were handed is still worth showing.
      final provider = context.read<BookingsProvider>();
      final fresh = await provider.refreshBooking(_booking.id);
      if (!mounted || fresh == null) return;
      setState(() => _booking = fresh);
    });
  }

  /// Length of the existing consultation, preserved across a reschedule so the
  /// move does not silently shorten or lengthen the booking.
  Duration get _consultationDuration {
    final end = _booking.scheduledEndsAt;
    if (end != null) {
      final duration = end.difference(_booking.scheduledStartsAt);
      if (duration.inMinutes > 0) return duration;
    }
    // Same default the create call uses when the backend reports no end.
    return const Duration(minutes: 30);
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  void _notify(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Client-side pre-check of the rolling window. The server has the final say;
  /// this exists so a rejected slot comes back named with the earliest valid
  /// time instead of as a bare 400.
  bool _withinWindow(DateTime slot) {
    final now = DateTime.now();
    final earliest = now.add(_minimumLeadTime);
    final latest = now.add(_maximumHorizon);
    if (slot.isBefore(earliest)) {
      _notify(
        'That slot is inside the 15 minute notice period. The earliest valid '
        'slot is ${_slotFormat.format(earliest)}.',
      );
      return false;
    }
    if (slot.isAfter(latest)) {
      _notify(
        'A consultation can be at most 90 days ahead. The latest valid slot is '
        '${_slotFormat.format(latest)}.',
      );
      return false;
    }
    return true;
  }

  Future<void> _reschedule() async {
    final now = DateTime.now();
    final earliestValid = now.add(_minimumLeadTime);
    final latestValid = now.add(_maximumHorizon);

    // Next quarter hour that is at least 30 minutes out.
    final comfortable = now.add(_comfortableLeadTime);
    final suggested = DateTime(
      comfortable.year,
      comfortable.month,
      comfortable.day,
      comfortable.hour,
      comfortable.minute,
    ).add(Duration(minutes: 15 - (comfortable.minute % 15)));

    final date = await showDatePicker(
      context: context,
      initialDate: suggested,
      firstDate: earliestValid,
      lastDate: latestValid,
      helpText: 'New consultation date',
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(suggested),
      helpText: 'New consultation time',
    );
    if (time == null || !mounted) return;

    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!_withinWindow(selected)) return;

    final confirmed = await _confirmSlot(selected);
    if (confirmed != true || !mounted) return;

    // Re-validate against a fresh clock: the floor moved while the dialog was
    // open, and the server rejects anything that fell behind it.
    if (!_withinWindow(selected)) return;

    setState(() => _isBusy = true);
    final provider = context.read<BookingsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await provider.rescheduleBooking(
        bookingId: _booking.id,
        scheduledStartsAt: selected,
        scheduledEndsAt: selected.add(_consultationDuration),
      );
      if (!mounted) return;
      setState(() => _booking = updated);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Consultation moved to '
            '${_slotFormat.format(updated.scheduledStartsAt)}',
          ),
          backgroundColor: AppTheme.green,
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(_message(error))));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<bool?> _confirmSlot(DateTime slot) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Move this consultation?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('From ${_slotFormat.format(_booking.scheduledStartsAt)}'),
            const SizedBox(height: 6),
            Text(
              'To ${_slotFormat.format(slot)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              'The booking itself is kept; the new time is recorded against it.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep current time'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Move it'),
          ),
        ],
      ),
    );
  }

  Future<void> _cancel() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _CancellationReasonDialog(),
    );
    if (reason == null || !mounted) return;

    setState(() => _isBusy = true);
    final provider = context.read<BookingsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await provider.cancelBooking(
        bookingId: _booking.id,
        reason: reason,
      );
      if (!mounted) return;
      setState(() => _booking = updated);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Consultation cancelled. The record stays in your history with the '
            'reason you gave.',
          ),
          backgroundColor: AppTheme.green,
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(_message(error))));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String get _statusDescription {
    // Review items 1060 and 1064: this line is where the status is read in
    // words, so a slot that passed says so instead of repeating a stored
    // "accepted" that no longer describes anything.
    if (_booking.isMissedStatus) {
      return 'Missed - the scheduled time passed without it taking place';
    }
    switch (_booking.status) {
      case 'requested':
        return 'Waiting for the advocate to accept';
      case 'accepted':
        return 'Accepted by the advocate';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'declined':
        return 'Declined by the advocate';
      default:
        return _booking.status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Consultation ${_booking.reference}'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to my consultations',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'Home',
            onPressed: () => context.go('/home'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (_isBusy)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(),
            ),
          _buildHeader(),
          const SizedBox(height: 12),
          _buildDetails(),
          const SizedBox(height: 12),
          _buildChargesCard(),
          const SizedBox(height: 12),
          ..._buildStatusSection(),
          const SizedBox(height: 16),
          Text(
            'Charges are the rate the advocate states. No payment is collected '
            'in this app yet, and Nyaygen does not transfer any money here: '
            'the consultation payments screen keeps the record of what you paid.',
            style: TextStyle(fontSize: 11, color: Colors.grey[600], height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppTheme.saffron,
              child: Text(
                _getInitials(_booking.advocateName),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _booking.advocateName,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ref ${_booking.reference}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            BookingStatusChip(status: _booking.displayStatus),
          ],
        ),
      ),
    );
  }

  Widget _buildDetails() {
    final duration = _booking.scheduledEndsAt == null
        ? null
        : _consultationDuration;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow(
              'Mode',
              _booking.mode == 'call' ? 'Call' : 'Chat',
            ),
            _detailRow(
              'Scheduled',
              _slotFormat.format(_booking.scheduledStartsAt),
            ),
            if (duration != null)
              _detailRow('Length', '${duration.inMinutes} minutes'),
            _detailRow('Status', _statusDescription),
            _detailRow(
              'Requested on',
              _stampFormat.format(_booking.createdAt),
            ),
            _detailRow(
              'Your note',
              (_booking.clientNote ?? '').trim().isEmpty
                  ? 'No note added'
                  : _booking.clientNote!.trim(),
            ),
          ],
        ),
      ),
    );
  }

  /// Review item 1052: what this consultation costs, stated from the record the
  /// backend returned. A declined or cancelled consultation is not billable, and
  /// the free-first case is zero because the server applied the offer - neither
  /// is a missing figure passed off as a price.
  Widget _buildChargesCard() {
    final String headline;
    final String detail;
    if (!_booking.isBillable) {
      headline = 'Not billable';
      detail = _booking.isDeclined
          ? 'The advocate declined this request, so nothing is charged for it.'
          : 'This consultation was cancelled, so nothing is charged for it.';
    } else if (_booking.freeFirstApplied) {
      headline = '₹0';
      detail = 'This was your free first consultation with this advocate, so '
          'nothing is charged for it.';
    } else if (_booking.appliedRatePerMinute > 0 &&
        _booking.billableMinutes > 0) {
      headline = '₹${_booking.chargeAmount.toStringAsFixed(0)}';
      detail = '${_booking.billableMinutes} min at '
          '₹${_booking.appliedRatePerMinute.toStringAsFixed(0)}/min, the rate '
          'this advocate applied to the booking.';
    } else {
      headline = 'Not stated';
      detail = 'The backend did not report a charge for this consultation, so no '
          'total is shown here. Your consultation payments record has the '
          'authoritative figures.';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Charges',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              headline,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _booking.freeFirstApplied || !_booking.isBillable
                    ? AppTheme.green
                    : Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[700],
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openWallet,
                icon: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 18,
                ),
                label: const Text('Open consultation payments'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Pushes the client's payment record with this consultation marked. The
  /// screen is pushed rather than routed, so the shared router is untouched.
  Future<void> _openWallet() async {
    final messenger = ScaffoldMessenger.of(context);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClientWalletScreen(focusBookingId: _booking.id),
      ),
    );
    if (!mounted) return;
    // A payment recorded there does not change the booking, but the copy shown
    // here may be older than the server, so it is re-read.
    final provider = context.read<BookingsProvider>();
    final fresh = await provider.refreshBooking(_booking.id);
    if (!mounted || fresh == null) return;
    setState(() => _booking = fresh);
    messenger.hideCurrentSnackBar();
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  /// Actions per status. Nothing is hidden silently: a status with no actions
  /// says so.
  List<Widget> _buildStatusSection() {
    // Review items 1060 and 1064: a passed slot is not something to "manage" as
    // though it were still ahead. Moving it to a real slot and closing it are
    // what still apply, and cancelling is kept on purpose: closing the record
    // with a reason is how it stops sitting there open against a time that has
    // gone.
    if (_booking.isMissedStatus) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.history_toggle_off,
                      size: 18,
                      color: Colors.brown,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Missed',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.brown[800],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _detailRow(
                  'Scheduled',
                  '${_slotFormat.format(_booking.scheduledStartsAt)} - this '
                      'time has passed',
                ),
                Text(
                  'This consultation did not take place at the scheduled time '
                  'and has not been marked complete or cancelled. Move it to a '
                  'new slot, or cancel it so the record is closed with the '
                  'reason you give.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _reschedule,
                    icon: const Icon(Icons.event_repeat, size: 18),
                    label: const Text('Reschedule'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _cancel,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Cancel consultation'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Moving it puts the consultation back on the calendar with '
                  'the same record; cancelling keeps it in your history.',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    if (_booking.canBeManaged) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Manage this consultation',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Move it to another slot, or cancel it. Cancelling keeps the '
                  'consultation in your history with the reason you give — '
                  'nothing is deleted.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _reschedule,
                    icon: const Icon(Icons.event_repeat, size: 18),
                    label: const Text('Reschedule'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _cancel,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Cancel consultation'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    if (_booking.status == 'completed') {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'After this consultation',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  _booking.scheduledEndsAt == null
                      ? 'This consultation is marked complete, so it can no '
                          'longer be rescheduled or cancelled.'
                      : 'Completed on '
                          '${_stampFormat.format(_booking.scheduledEndsAt!)}. '
                          'It can no longer be rescheduled or cancelled.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    // Deliberately disabled: there is no review endpoint, and a
                    // button that collected text it could never store would be
                    // worse than an honest placeholder.
                    onPressed: null,
                    icon: const Icon(Icons.star_border, size: 18),
                    label: const Text('Leave a review'),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Reviews are coming soon. No review can be submitted yet.',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    if (_booking.isDeclined) {
      final declinedAt = _booking.declinedAt;
      final reason = _booking.cancellationReason;
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.do_not_disturb_on_outlined,
                      size: 18,
                      color: Colors.deepOrange,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Declined by the advocate',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.deepOrange[800],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _detailRow('Reason', reason ?? 'No reason was recorded'),
                _detailRow(
                  'Declined on',
                  declinedAt == null
                      ? 'Not recorded'
                      : _stampFormat.format(declinedAt),
                ),
                if ((_booking.declinedBy ?? '').isNotEmpty)
                  _detailRow('Declined by', _booking.declinedBy!),
                Text(
                  'A declined request is not billable and stays in your history '
                  'so the record is never lost. You can book another slot or '
                  'choose another advocate.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    if (_booking.isCancelled) {
      final cancelledAt = _booking.cancelledAt;
      final reason = _booking.cancellationReason;
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.cancel_outlined,
                      size: 18,
                      color: Colors.red,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Cancelled',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.red[700],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _detailRow('Reason', reason ?? 'No reason was recorded'),
                _detailRow(
                  'Cancelled on',
                  cancelledAt == null
                      ? 'Not recorded'
                      : _stampFormat.format(cancelledAt),
                ),
                Text(
                  'A cancelled consultation is read-only and stays in your '
                  'history so the record is never lost.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'No actions available',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'This consultation is ${_booking.status}, so there is nothing '
                'to reschedule or cancel.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[700],
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

/// Asks for the cancellation reason. The API requires one, so this dialog cannot
/// be confirmed empty.
class _CancellationReasonDialog extends StatefulWidget {
  const _CancellationReasonDialog();

  @override
  State<_CancellationReasonDialog> createState() =>
      _CancellationReasonDialogState();
}

class _CancellationReasonDialogState extends State<_CancellationReasonDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _controller.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'Please say why you are cancelling.');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cancel this consultation?'),
      // Review item 1068: the required-reason message was held to a single line
      // by the dialog's height and ellipsised ("Please say why you are canc...");
      // only the accessibility label carried the whole sentence. errorMaxLines
      // lets it take the lines it needs, and the content scrolls so a short
      // window can never clip it.
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'The consultation stays in your history marked as cancelled. It '
              'is not deleted, and the reason below is kept with it.',
              style: TextStyle(fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cancel_reason'),
              controller: _controller,
              maxLines: 3,
              maxLength: 300,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Reason (required)',
                hintText: 'For example: the hearing was adjourned',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep consultation'),
        ),
        ElevatedButton(
          key: const Key('cancel_reason_submit'),
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: const Text('Cancel consultation'),
        ),
      ],
    );
  }
}
