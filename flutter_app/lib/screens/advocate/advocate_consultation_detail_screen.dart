import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/booking.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/booking_status_chip.dart';

/// One consultation on the advocate side, with the actions that are legal for
/// its status.
///
/// Review item 1049: the client could open one consultation, cancel it with a
/// reason and move it to another slot, while the advocate could only accept and
/// complete from the dashboard. This is the advocate's half of that screen, and
/// it mirrors the client-side consultation detail in structure and in what it
/// refuses to invent: the commercial line shows the rate that applies to this
/// booking and says so plainly when a figure is not there.
///
/// Both the dashboard card and the consultations tab push this screen, so the
/// two entry points offer the same actions for the same status.
class AdvocateConsultationDetailScreen extends StatefulWidget {
  final Booking booking;

  const AdvocateConsultationDetailScreen({super.key, required this.booking});

  @override
  State<AdvocateConsultationDetailScreen> createState() =>
      _AdvocateConsultationDetailScreenState();
}

class _AdvocateConsultationDetailScreenState
    extends State<AdvocateConsultationDetailScreen> {
  // Mirrors the window the backend enforces on both create and reschedule.
  static const Duration _minimumLeadTime = Duration(minutes: 15);
  static const Duration _maximumHorizon = Duration(days: 90);
  // Suggestions start comfortably past the floor: a slot that only just clears
  // 15 minutes ages out of the rolling window while the pickers are still open.
  static const Duration _comfortableLeadTime = Duration(minutes: 30);

  static final DateFormat _slotFormat =
      DateFormat("EEE, MMM d, yyyy \u2022 h:mm a");
  static final DateFormat _stampFormat = DateFormat("d MMM yyyy, h:mm a");

  final ApiService _api = ApiService(AuthService());

  late Booking _booking = widget.booking;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // The list may be older than the server (a client can cancel at any
      // time), so pull the authoritative copy. A failure is silent: the
      // snapshot we were handed is still worth showing.
      try {
        final fresh = await _api.getBooking(_booking.id);
        if (!mounted) return;
        setState(() => _booking = fresh);
      } catch (_) {
        // Keep the snapshot.
      }
    });
  }

  /// The person on the other side of this consultation. A neutral label is used
  /// when the backend supplies no alias, rather than a guessed name.
  String get _clientLabel {
    final alias = (_booking.clientAlias ?? '').trim();
    return alias.isEmpty ? 'Client' : alias;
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

  String _statusWord(String status) {
    switch (status) {
      case 'requested':
        return 'requested';
      case 'accepted':
        return 'accepted';
      case 'completed':
        return 'completed';
      case 'declined':
        return 'declined';
      case 'cancelled':
        return 'cancelled';
      default:
        return status;
    }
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

  /// One action, end to end. The record is re-read before it is acted on, the
  /// action is refused when the status moved underneath the screen, its own
  /// progress state is shown, and a failed call surfaces the server's message
  /// verbatim. A second tap is refused while [_isBusy] is set.
  Future<void> _runAction({
    required List<String> allowed,
    required String verb,
    required String success,
    required Future<Booking> Function() action,
  }) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);

    final Booking fresh;
    try {
      fresh = await _api.getBooking(_booking.id);
    } catch (error) {
      // Acting on a status we could not confirm is how an action lands on a
      // consultation the client already moved, so nothing is changed instead.
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'This consultation could not be re-checked, so nothing was '
              'changed. ${_message(error)}',
            ),
          ),
        );
        setState(() => _isBusy = false);
      }
      return;
    }

    if (!mounted) return;
    setState(() => _booking = fresh);
    if (!allowed.contains(fresh.status)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'This consultation is now ${_statusWord(fresh.status)}, so it can '
            'no longer be $verb.',
          ),
        ),
      );
      setState(() => _isBusy = false);
      return;
    }

    try {
      final updated = await action();
      if (!mounted) return;
      setState(() => _booking = updated);
      messenger.showSnackBar(
        SnackBar(content: Text(success), backgroundColor: AppTheme.green),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(_message(error))));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _accept() {
    return _runAction(
      allowed: const ['requested'],
      verb: 'accepted',
      success: 'Consultation accepted',
      action: () => _api.acceptAdvocateBooking(_booking.id),
    );
  }

  Future<void> _complete() {
    return _runAction(
      allowed: const ['accepted'],
      verb: 'completed',
      success: 'Consultation marked complete',
      action: () => _api.completeAdvocateBooking(_booking.id),
    );
  }

  Future<void> _decline() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _ReasonDialog(
        title: 'Decline this consultation?',
        intro:
            'The client sees this consultation as declined, with the reason '
            'below. It stays in both histories; nothing is deleted.',
        hint: 'For example: this matter is outside my practice area',
        keepLabel: 'Keep consultation',
        confirmLabel: 'Decline consultation',
      ),
    );
    if (reason == null || !mounted) return;

    await _runAction(
      allowed: const ['requested'],
      verb: 'declined',
      success:
          'Consultation declined. The record stays in your history with the '
          'reason you gave.',
      action: () => _api.declineAdvocateBooking(_booking.id, reason: reason),
    );
  }

  Future<void> _cancel() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _ReasonDialog(
        title: 'Cancel this consultation?',
        intro:
            'The consultation stays in your history marked as cancelled. It is '
            'not deleted, and the reason below is kept with it.',
        hint: 'For example: the hearing was adjourned',
        keepLabel: 'Keep consultation',
        confirmLabel: 'Cancel consultation',
      ),
    );
    if (reason == null || !mounted) return;

    await _runAction(
      allowed: const ['accepted'],
      verb: 'cancelled',
      success:
          'Consultation cancelled. The record stays in your history with the '
          'reason you gave.',
      action: () => _api.cancelBooking(bookingId: _booking.id, reason: reason),
    );
  }

  Future<void> _reschedule() async {
    if (_isBusy) return;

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
    final messenger = ScaffoldMessenger.of(context);
    final duration = _consultationDuration;

    try {
      final fresh = await _api.getBooking(_booking.id);
      if (!mounted) return;
      setState(() => _booking = fresh);
      if (fresh.status != 'requested' && fresh.status != 'accepted') {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'This consultation is now ${_statusWord(fresh.status)}, so it can '
              'no longer be rescheduled.',
            ),
          ),
        );
        return;
      }
      final updated = await _api.rescheduleAdvocateBooking(
        _booking.id,
        startsAt: selected,
        endsAt: selected.add(duration),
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
              'The booking itself is kept; the new time is recorded against it '
              'and the client sees the new slot.',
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

  String get _statusDescription {
    // Review items 1060 and 1064: a slot that passed says so in words instead of
    // repeating a stored "requested" or "accepted" that no longer holds.
    if (_booking.isMissedStatus) {
      return 'Missed - the scheduled time passed without it taking place';
    }
    switch (_booking.status) {
      case 'requested':
        return 'Waiting for you to accept or decline';
      case 'accepted':
        return 'Accepted by you';
      case 'completed':
        return 'Completed';
      case 'declined':
        return 'Declined by you';
      case 'cancelled':
        return 'Cancelled';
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
          tooltip: 'Back to consultations',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.dashboard_outlined),
            tooltip: 'Dashboard',
            onPressed: () => context.go('/advocate/dashboard'),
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
          _buildCommercials(),
          const SizedBox(height: 12),
          ..._buildActionSection(),
          const SizedBox(height: 16),
          Text(
            'Charges are the rate you state on your application. No payment is '
            'collected in this app yet, and Nyaygen does not transfer any '
            'money here.',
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
                _getInitials(_clientLabel),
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
                    _clientLabel,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_booking.mode == 'call' ? 'Call' : 'Chat'} · '
                    '${_slotFormat.format(_booking.scheduledStartsAt)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 2),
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
            _detailRow('Mode', _booking.mode == 'call' ? 'Call' : 'Chat'),
            _detailRow('Scheduled', _slotFormat.format(_booking.scheduledStartsAt)),
            if (duration != null)
              _detailRow('Length', '${duration.inMinutes} minutes'),
            _detailRow('Status', _statusDescription),
            _detailRow('Requested on', _stampFormat.format(_booking.createdAt)),
            _detailRow(
              'Client note',
              (_booking.clientNote ?? '').trim().isEmpty
                  ? 'No note added'
                  : _booking.clientNote!.trim(),
            ),
          ],
        ),
      ),
    );
  }

  /// The commercial line. The rate shown is the one recorded against this
  /// booking, and a total is only worked out when both the rate and the length
  /// are there — an absent field is stated, not filled with a guess.
  Widget _buildCommercials() {
    final rate = _booking.appliedRatePerMinute;
    final minutes = _booking.billableMinutes;

    final children = <Widget>[
      const Text(
        'Charges for this consultation',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
    ];

    if (_booking.freeFirstApplied) {
      children.add(
        const Text(
          'First consultation free',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.green),
        ),
      );
      children.add(const SizedBox(height: 4));
      children.add(
        Text(
          'This is the client\'s free first consultation, so no amount is '
          'charged for it. Your per-minute rate does not apply to this one.',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[700],
            height: 1.4,
          ),
        ),
      );
    } else if (rate <= 0) {
      children.add(
        Text(
          'No per-minute rate is recorded against this consultation, so no '
          'total is shown. Your advertised charges are on the application tab.',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[700],
            height: 1.4,
          ),
        ),
      );
    } else if (minutes > 0) {
      final total = rate * minutes;
      children.add(
        Text(
          '₹${rate.toStringAsFixed(0)}/min × $minutes min = '
          '₹${total.toStringAsFixed(0)}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
      );
      children.add(const SizedBox(height: 4));
      children.add(
        Text(
          'The rate applied is the one recorded when the client booked, not '
          'your current charge.',
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey[600],
            height: 1.4,
          ),
        ),
      );
    } else {
      children.add(
        Text(
          '₹${rate.toStringAsFixed(0)}/min applies to this consultation, but its '
          'length has not been recorded yet, so no total can be worked out.',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[700],
            height: 1.4,
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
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
  /// keeps the record and its reason, and says so.
  List<Widget> _buildActionSection() {
    // Review items 1060 and 1064: the slot is behind the clock, so nothing here
    // may present it as still to come. Accepting a request whose time has gone
    // is left out for that reason; moving it to a real slot and closing the
    // record are what still make sense. Completing stays available, because a
    // consultation that did take place must still be recordable.
    if (_booking.isMissedStatus) {
      final wasRequest = _booking.status == 'requested';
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
                      'Missed consultation',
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
                  wasRequest
                      ? 'The requested slot has passed, so it can no longer be '
                          'accepted. Move it to a slot the client can attend, or '
                          'decline it with a reason so the request is closed.'
                      : 'The scheduled time has passed and the consultation has '
                          'not been marked complete or cancelled. Mark it '
                          'complete if it did take place, move it to a new slot, '
                          'or cancel it with a reason.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                if (!wasRequest) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isBusy ? null : _complete,
                      icon: const Icon(Icons.done_all, size: 18),
                      label: const Text('Mark complete'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.navy,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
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
                    onPressed: _isBusy ? null : (wasRequest ? _decline : _cancel),
                    icon: Icon(
                      wasRequest
                          ? Icons.thumb_down_alt_outlined
                          : Icons.cancel_outlined,
                      size: 18,
                    ),
                    label: Text(
                      wasRequest ? 'Decline request' : 'Cancel consultation',
                    ),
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

    if (_booking.status == 'requested') {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Respond to this request',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Accept it, decline it with a reason, or move it to another '
                  'slot. Declining keeps the request in your history with the '
                  'reason you give — nothing is deleted.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isBusy ? null : _accept,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Accept'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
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
                    onPressed: _isBusy ? null : _decline,
                    icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
                    label: const Text('Decline request'),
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

    if (_booking.status == 'accepted') {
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
                  'Mark it complete once the consultation has happened, move it '
                  'to another slot, or cancel it with a reason. A cancellation '
                  'is kept in your history — nothing is deleted.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isBusy ? null : _complete,
                    icon: const Icon(Icons.done_all, size: 18),
                    label: const Text('Mark complete'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.navy,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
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
                  'Completed consultation',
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
              ],
            ),
          ),
        ),
      ];
    }

    if (_booking.isDeclined) {
      return [
        _retainedRecord(
          icon: Icons.thumb_down_alt_outlined,
          title: 'Declined',
          reason: _booking.cancellationReason,
          recordedAt: _booking.declinedAt,
          recordedLabel: 'Declined on',
          footnote:
              'A declined request is read-only and stays in your history, so '
              'the record is never lost.',
        ),
      ];
    }

    if (_booking.isCancelled) {
      return [
        _retainedRecord(
          icon: Icons.cancel_outlined,
          title: 'Cancelled',
          reason: _booking.cancellationReason,
          recordedAt: _booking.cancelledAt,
          recordedLabel: 'Cancelled on',
          footnote:
              'A cancelled consultation is read-only and stays in your history, '
              'so the record is never lost.',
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
                'This consultation is ${_statusWord(_booking.status)}, so there '
                'is nothing to accept, reschedule or cancel.',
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

  /// The read-only card for a status that is closed. The reason and the time it
  /// was recorded are shown when the backend has them, and named as missing
  /// when it does not.
  Widget _retainedRecord({
    required IconData icon,
    required String title,
    required String? reason,
    required DateTime? recordedAt,
    required String recordedLabel,
    required String footnote,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: Colors.red),
                const SizedBox(width: 6),
                Text(
                  title,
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
              recordedLabel,
              recordedAt == null ? 'Not recorded' : _stampFormat.format(recordedAt),
            ),
            Text(
              footnote,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

/// Asks for the reason behind a decline or a cancellation. Both transitions
/// require one, so this dialog cannot be confirmed empty.
class _ReasonDialog extends StatefulWidget {
  final String title;
  final String intro;
  final String hint;
  final String keepLabel;
  final String confirmLabel;

  const _ReasonDialog({
    required this.title,
    required this.intro,
    required this.hint,
    required this.keepLabel,
    required this.confirmLabel,
  });

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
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
      setState(() => _error = 'Please say why.');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.intro,
            style: const TextStyle(fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: 3,
            maxLength: 300,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Reason (required)',
              hintText: widget.hint,
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.keepLabel),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}