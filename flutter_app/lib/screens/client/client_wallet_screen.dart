import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/client_wallet.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';

/// The client's own consultation charges and recorded payments (review item
/// 1052).
///
/// Pushed directly from the client home and from a consultation, so no route is
/// added to the shared router: those screens own this entry point, exactly as
/// My Consultations owns the consultation detail screen.
///
/// What this screen cannot do is take money. `inAppPaymentsEnabled` is false
/// today, so "Record payment" only notes a payment the client already made to
/// the advocate and never pretends a checkout happened.
class ClientWalletScreen extends StatefulWidget {
  /// The consultation the client came here from, if any. Its row is marked so
  /// the link from that consultation lands on something identifiable.
  final String? focusBookingId;

  const ClientWalletScreen({super.key, this.focusBookingId});

  @override
  State<ClientWalletScreen> createState() => _ClientWalletScreenState();
}

class _ClientWalletScreenState extends State<ClientWalletScreen> {
  static final DateFormat _slotFormat =
      DateFormat("EEE, d MMM yyyy \u2022 h:mm a");

  final ApiService _apiService = ApiService(AuthService());

  ClientWallet? _wallet;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(notify: false);
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '').trim();

  Future<void> _load({bool notify = true}) async {
    if (notify) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final wallet = await _apiService.getClientWallet();
      if (!mounted) return;
      setState(() {
        _wallet = wallet;
        _error = null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _message(error);
        _isLoading = false;
      });
    }
  }

  Future<void> _openRecordPayment(ClientChargeView charge) async {
    final record = await showDialog<ClientPaymentRecord>(
      context: context,
      builder: (_) => _RecordPaymentDialog(charge: charge),
    );
    if (record == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    // The wallet is re-read rather than patched locally: the totals and the
    // row's status are the server's, so the screen shows what it was told.
    await _load();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Payment recorded: ${record.method.toUpperCase()} '
          '${formatClientRupees(record.amount)}.',
        ),
        backgroundColor: AppTheme.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Consultation payments'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final wallet = _wallet;

    if (_isLoading && wallet == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (wallet == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Your consultation charges could not be loaded.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (_error != null) ...[
            _buildStaleBanner(),
            const SizedBox(height: 12),
          ],
          _buildPaymentsNotice(wallet),
          const SizedBox(height: 12),
          _buildTotals(wallet),
          const SizedBox(height: 20),
          const Text(
            'Consultations',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (wallet.consultations.isEmpty)
            _buildEmptyState()
          else
            ...wallet.consultations.map(_buildChargeRow),
          const SizedBox(height: 16),
          Text(
            'Amounts are the charges the advocate set and the time booked. '
            'Nyaygen does not collect, hold or transfer any money here; it '
            'keeps the record so both sides can check it.',
            style: TextStyle(fontSize: 11, color: Colors.grey[600], height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildStaleBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.sync_problem, size: 18, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'These figures may be out of date',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  _error!,
                  style: const TextStyle(fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _load,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  /// The server's own notice, verbatim, plus the plain statement the flag
  /// `inAppPaymentsEnabled` requires: nothing is taken inside the app.
  Widget _buildPaymentsNotice(ClientWallet wallet) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: AppTheme.navy),
                SizedBox(width: 8),
                Text(
                  'How payments work here',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            if (wallet.paymentNotice.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                // Rendered exactly as the server words it.
                wallet.paymentNotice,
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              wallet.inAppPaymentsEnabled
                  ? 'Recording a payment notes what you already paid the '
                      'advocate, so your record of what you owe stays accurate.'
                  : 'No card, UPI, netbanking or wallet payment is taken inside '
                      'this app, and Nyaygen does not move any money for you. '
                      'Recording a payment is a record-keeping step: it notes a '
                      'payment you already made directly to the advocate.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[800],
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotals(ClientWallet wallet) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Totals',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildTotal(
                  label: 'Charged',
                  amount: wallet.totalCharges,
                  color: Colors.black87,
                ),
                _buildTotal(
                  label: 'Recorded as paid',
                  amount: wallet.totalPaid,
                  color: AppTheme.green,
                ),
                _buildTotal(
                  label: 'Outstanding',
                  amount: wallet.outstanding,
                  color: wallet.outstanding > 0 ? Colors.red : Colors.black87,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              // Says exactly what the figure is, so "outstanding" is not read as
              // a bill this app will collect.
              'Outstanding is the total of consultations with no payment '
              'recorded against them yet. It is not a demand from Nyaygen.',
              style: TextStyle(fontSize: 11, color: Colors.grey[600], height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotal({
    required String label,
    required double amount,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: Colors.grey[600]),
          ),
          const SizedBox(height: 2),
          Text(
            formatClientRupees(amount),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'No consultation charges yet',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'A charge appears here once a consultation with an advocate has '
              'happened. Cancelled and declined requests are not billable and '
              'are not charged.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[700],
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChargeRow(ClientChargeView charge) {
    final isFocused = widget.focusBookingId != null &&
        widget.focusBookingId == charge.bookingId;

    return Card(
      key: Key('charge_row_${charge.bookingId}'),
      margin: const EdgeInsets.only(bottom: 12),
      shape: isFocused
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppTheme.saffron, width: 2),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isFocused) ...[
              const Text(
                'THIS CONSULTATION',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.saffron,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    charge.advocateName.isEmpty
                        ? 'Advocate'
                        : charge.advocateName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _buildStatusChip(charge),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  charge.mode == 'call' ? Icons.call : Icons.chat,
                  size: 14,
                  color: AppTheme.saffron,
                ),
                const SizedBox(width: 4),
                Text(
                  charge.mode == 'call' ? 'Call' : 'Chat',
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                ),
                if (charge.scheduledStartsAt != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _slotFormat.format(charge.scheduledStartsAt!),
                      style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _chargeBasis(charge),
              style: TextStyle(fontSize: 13, color: Colors.grey[800], height: 1.4),
            ),
            const SizedBox(height: 2),
            // Review item 1069: a cancelled or declined consultation went on
            // showing the figure it had been quoted at next to "not billable", so
            // the row read like money owed. Nothing is charged for it, so the
            // headline is zero and the quote is named as a quote below.
            Text(
              charge.isBillable && charge.expectedAmount > 0
                  ? formatClientRupees(charge.expectedAmount)
                  : '₹0',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: charge.isBillable && charge.expectedAmount > 0
                    ? Colors.black87
                    : AppTheme.green,
              ),
            ),
            if (!charge.isBillable && charge.expectedAmount > 0) ...[
              const SizedBox(height: 2),
              Text(
                'It was quoted at ${formatClientRupees(charge.expectedAmount)}, '
                'but nothing is charged for it.',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
            if (charge.isRecorded) ...[
              const SizedBox(height: 6),
              Text(
                _recordedLine(charge),
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
            if (charge.canRecordPayment) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  key: Key('charge_record_${charge.bookingId}'),
                  onPressed: () => _openRecordPayment(charge),
                  icon: const Icon(Icons.price_check, size: 18),
                  label: const Text('Record payment'),
                ),
              ),
            ],
            // Billable and unpaid, but not confirmed yet, so the action is
            // withheld here instead of offered and then refused (409).
            if (charge.isBillable &&
                charge.paymentStatus == 'unpaid' &&
                !charge.canRecordPayment) ...[
              const SizedBox(height: 6),
              Text(
                'Payment can be recorded once the advocate confirms this '
                'consultation.',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Minutes x rate when both are known; the free-first case and the cases the
  /// server left unpriced are worded rather than computed.
  String _chargeBasis(ClientChargeView charge) {
    // Review item 1067: the free-first wording was tested before the billable
    // check, so a cancelled consultation that had also carried the offer
    // explained itself as "free" and never mentioned the cancellation - while the
    // consultation detail screen did explain it. The reason a charge is absent
    // wins, and the offer is added to it rather than replacing it.
    if (!charge.isBillable) {
      final why = charge.status == 'declined'
          ? 'The advocate declined this request'
          : 'This consultation was cancelled';
      return charge.freeFirstApplied
          ? '$why, so it is not billable. It was also your free first '
              'consultation with this advocate.'
          : '$why, so it is not billable.';
    }
    if (charge.freeFirstApplied) {
      return 'First consultation free, so nothing is charged for it.';
    }
    if (charge.minutes > 0 && charge.ratePerMinute > 0) {
      return '${charge.minutes} min × ${formatClientRupees(charge.ratePerMinute)}'
          '/min';
    }
    if (charge.amount > 0) {
      return 'The charge recorded for this consultation. Its minutes and rate '
          'were not reported.';
    }
    return 'No charge is recorded for this consultation.';
  }

  String _recordedLine(ClientChargeView charge) {
    final parts = <String>[
      '${formatClientRupees(charge.paidAmount)} recorded',
    ];
    if ((charge.paymentMethod ?? '').isNotEmpty) {
      parts.add('via ${charge.paymentMethod}');
    }
    if ((charge.paymentReference ?? '').isNotEmpty) {
      parts.add('reference ${charge.paymentReference}');
    }
    return parts.join(' · ');
  }

  Widget _buildStatusChip(ClientChargeView charge) {
    final color = charge.isRecorded
        ? AppTheme.green
        : charge.isBillable
            ? Colors.orange
            : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        charge.paymentStatusLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// Collects a payment reference for a consultation and posts it.
///
/// The amount is pre-filled with the computed charge and checked against it
/// before the request, because the server refuses a different figure (400). A
/// refusal from the server is shown in its own words rather than replaced.
///
/// The amount and reference are checked locally and reported on their own
/// fields (review items 1057 and 1058): the button is always "Record payment",
/// and editing a field clears the message that field caused.
class _RecordPaymentDialog extends StatefulWidget {
  final ClientChargeView charge;

  const _RecordPaymentDialog({required this.charge});

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  static const List<String> _methods = [
    'upi',
    'card',
    'netbanking',
    'cash',
    'other',
  ];

  final ApiService _apiService = ApiService(AuthService());
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _referenceController = TextEditingController();

  String _method = 'upi';
  // One error per field, so the message sits on the field that caused it and
  // can be cleared by fixing that field (review item 1058).
  String? _amountError;
  String? _referenceError;
  // Only a refusal from the server or the transport is summarised here; a local
  // validation message is never repeated in a block at the bottom.
  String? _serverError;
  bool _isSubmitting = false;

  double get _expected => widget.charge.expectedAmount;

  @override
  void initState() {
    super.initState();
    _amountController.text = _formatInput(_expected);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  static String _formatInput(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  /// Says where the reference comes from for the method chosen, so the
  /// requirement is readable before the button is tapped rather than learned
  /// from a failed submit (review item 1057).
  String get _referenceHelper {
    switch (_method) {
      case 'upi':
        return 'The UPI reference of the payment you already made.';
      case 'card':
        return 'The card transaction reference from your receipt or statement.';
      case 'netbanking':
        return 'The netbanking reference from your bank receipt.';
      case 'cash':
        return 'Optional: a receipt note, if you have one.';
      default:
        return 'The reference of the payment you already made.';
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    // Both local refusals are attached to the field that caused them, so the
    // button stays "Record payment" and fixing the field is the way forward
    // (review item 1057).
    final rawAmount = _amountController.text.trim();
    final amount = double.tryParse(rawAmount);
    if (rawAmount.isEmpty) {
      setState(() => _amountError = 'Enter the amount you paid, in rupees.');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() {
        _amountError = 'Enter the amount as a number, for example '
            '${formatClientRupees(_expected)}.';
      });
      return;
    }
    // The charge for this consultation is the only amount the server accepts,
    // so it is checked here first and named in the refusal.
    if ((amount - _expected).abs() > 0.005) {
      setState(() {
        _amountError = 'This consultation costs ${formatClientRupees(_expected)}. '
            'Enter exactly that figure: a different amount is not accepted.';
      });
      return;
    }

    final reference = _referenceController.text.trim();
    if (_method != 'cash' && reference.isEmpty) {
      setState(() {
        _referenceError = 'Add the $_method reference of the payment you made. '
            'Only a cash payment can be recorded without one.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _amountError = null;
      _referenceError = null;
      _serverError = null;
    });

    try {
      final record = await _apiService.recordPayment(
        bookingId: widget.charge.bookingId,
        amount: amount,
        method: _method,
        reference: reference,
      );
      if (!mounted) return;
      Navigator.of(context).pop(record);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        // The server's own sentence: it names the reason for a 400, 403 or 409.
        // It is the only message worth a summary block, because it is not about
        // either field.
        _serverError = error.toString().replaceFirst('Exception: ', '').trim();
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record a payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              // This screen was read as a wallet top-up, so the absence of a
              // charge and of any balance is stated before anything is typed.
              'This records a payment you already made to '
              '${widget.charge.advocateName.isEmpty ? 'this advocate' : widget.charge.advocateName}. '
              'Nothing is charged here and no balance is topped up.',
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 6),
            Text(
              'No money moves through Nyaygen and nothing is sent to a bank.',
              style: TextStyle(fontSize: 11, color: Colors.grey[600], height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('wallet_amount'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              enabled: !_isSubmitting,
              // Clearing on edit is the fix for a message that used to outlive
              // the value that caused it (review item 1058).
              onChanged: (_) {
                if (_amountError != null || _serverError != null) {
                  setState(() {
                    _amountError = null;
                    _serverError = null;
                  });
                }
              },
              decoration: InputDecoration(
                labelText: 'Amount paid (₹)',
                errorText: _amountError,
                helperText:
                    'This consultation costs ${formatClientRupees(_expected)}.',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'PAID BY',
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w700,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _methods.map((method) {
                final label = method == 'upi'
                    ? 'UPI'
                    : method == 'netbanking'
                        ? 'Netbanking'
                        : method == 'card'
                            ? 'Card'
                            : method == 'cash'
                                ? 'Cash'
                                : 'Other';
                return ChoiceChip(
                  key: Key('wallet_method_$method'),
                  label: Text(label),
                  selected: _method == method,
                  onSelected: _isSubmitting
                      ? null
                      : (selected) => setState(() {
                            _method = method;
                            // The reference rule depends on the method, so an
                            // error about the old method is cleared with it.
                            _referenceError = null;
                            _serverError = null;
                          }),
                  selectedColor: AppTheme.saffron.withOpacity(0.2),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('wallet_reference'),
              controller: _referenceController,
              enabled: !_isSubmitting,
              maxLength: 80,
              onChanged: (_) {
                if (_referenceError != null || _serverError != null) {
                  setState(() {
                    _referenceError = null;
                    _serverError = null;
                  });
                }
              },
              decoration: InputDecoration(
                labelText: _method == 'cash'
                    ? 'Reference (optional for cash)'
                    : 'Reference (required)',
                hintText: _method == 'cash'
                    ? 'Receipt note, if any'
                    : 'UPI/card/netbanking reference',
                // Focus is a nicety, not a substitute for saying up front what
                // is required (review item 1057).
                helperText: _referenceHelper,
                errorText: _referenceError,
              ),
            ),
            // Only a refusal from the server reaches this block: the two field
            // errors live on their fields.
            if (_serverError != null) ...[
              const SizedBox(height: 4),
              Container(
                key: const Key('wallet_server_error'),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 18,
                      color: Colors.red,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _serverError!,
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const Key('wallet_record_submit'),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppTheme.saffron),
                  ),
                )
              : const Text('Record payment'),
        ),
      ],
    );
  }
}
