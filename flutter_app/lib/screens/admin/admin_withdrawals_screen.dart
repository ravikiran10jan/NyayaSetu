import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../models/wallet.dart' show formatRupees;
import '../../services/admin_api_service.dart';
import '../../services/auth_service.dart';

/// Withdrawal requests across all advocates (defect 1036).
///
/// These actions only record a decision. Approving does not pay anybody: the
/// transfer is made by operations through the bank, and "Mark paid" is the
/// staff member confirming that transfer already happened. The banner says so
/// because a reviewer clicking "Approve" could reasonably expect money to move.
class AdminWithdrawalsScreen extends StatefulWidget {
  const AdminWithdrawalsScreen({super.key});

  @override
  State<AdminWithdrawalsScreen> createState() => _AdminWithdrawalsScreenState();
}

class _AdminWithdrawalsScreenState extends State<AdminWithdrawalsScreen> {
  late final AdminApiService _service;
  static final DateFormat _dateFormat = DateFormat('d MMM yyyy');

  List<AdminWithdrawal> _withdrawals = const [];
  bool _isLoading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _service = AdminApiService(AuthService());
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final withdrawals = await _service.getWithdrawals();
      if (!mounted) return;
      setState(() {
        _withdrawals = withdrawals;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<AdminWithdrawal> get _awaitingReview =>
      _withdrawals.where((w) => w.canApprove).toList();

  double get _pendingAmount => _awaitingReview.fold<double>(
        0,
        (running, withdrawal) => running + withdrawal.amount,
      );

  Future<void> _submit(AdminWithdrawal withdrawal, String status,
      {String? reviewNote}) async {
    setState(() => _busyId = withdrawal.id);
    try {
      await _service.updateWithdrawalStatus(
        id: withdrawal.id,
        status: status,
        reviewNote: reviewNote,
      );
      if (!mounted) return;
      setState(() => _busyId = null);
      _showSnack(_successMessage(status));
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  String _successMessage(String status) {
    switch (status) {
      case 'APPROVED':
        return 'Approved. Send the transfer outside the app, then mark it paid.';
      case 'REJECTED':
        return 'Rejected. The advocate can see the reason.';
      case 'PAID':
        return 'Marked paid. The advocate sees this as settled.';
      default:
        return 'Request updated.';
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  /// A rejection has to explain itself: the advocate sees this text and has no
  /// other channel to find out what was wrong.
  Future<void> _reject(AdminWithdrawal withdrawal) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(withdrawal: withdrawal),
    );
    if (note == null) return;
    await _submit(withdrawal, 'REJECTED', reviewNote: note);
  }

  Future<void> _markPaid(AdminWithdrawal withdrawal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Mark as paid?'),
        content: Text(
          'Confirm that ${formatRupees(withdrawal.amount)} has already been '
          'transferred to ${withdrawal.advocateName} outside the app. This only '
          'records the payout; it does not move money.',
          style: TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.green,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Mark paid'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _submit(withdrawal, 'PAID');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settlements'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildHeaderBar(),
          if (_isLoading && _withdrawals.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildHeaderBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _awaitingReview.isEmpty
                ? 'No requests awaiting review'
                : '${_awaitingReview.length} request'
                    '${_awaitingReview.length == 1 ? '' : 's'} awaiting review · '
                    '${formatRupees(_pendingAmount)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.orange[800]),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Payouts are manual. Approving a request only records the '
                  'decision; transfer the money outside the app and then mark '
                  'it paid.',
                  style: TextStyle(fontSize: 12, color: Colors.grey[700], height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _withdrawals.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildMessage(
        icon: Icons.cloud_off,
        title: 'Could not load withdrawal requests',
        body: _error!,
        onRetry: _load,
      );
    }

    if (_withdrawals.isEmpty) {
      return _buildMessage(
        icon: Icons.account_balance_wallet_outlined,
        title: 'No withdrawal requests',
        body: 'Requests raised from an advocate wallet appear here for review.',
        onRetry: _load,
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _withdrawals.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _buildWithdrawalCard(_withdrawals[index]),
      ),
    );
  }

  Widget _buildWithdrawalCard(AdminWithdrawal withdrawal) {
    final isBusy = _busyId == withdrawal.id;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatRupees(withdrawal.amount),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                ),
                _buildStatusBadge(withdrawal),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              withdrawal.advocateName,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            if (withdrawal.advocateEmail.isNotEmpty)
              Text(
                withdrawal.advocateEmail,
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            if (withdrawal.lawyerId.isNotEmpty)
              Text(
                'Advocate ID ${withdrawal.lawyerId}',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            const SizedBox(height: 6),
            Text(
              'Requested ${_formatDate(withdrawal.requestedAt)}',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
            if (withdrawal.advocateNote != null) ...[
              const SizedBox(height: 8),
              _buildNote('Advocate note', withdrawal.advocateNote!),
            ],
            if (withdrawal.reviewNote != null) ...[
              const SizedBox(height: 8),
              _buildNote('Reviewer note', withdrawal.reviewNote!),
            ],
            const SizedBox(height: 12),
            isBusy
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Text('Saving decision…', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  )
                : _buildActions(withdrawal),
          ],
        ),
      ),
    );
  }

  /// Only the transitions the backend accepts are offered, so a reviewer cannot
  /// try to settle a request nobody approved.
  Widget _buildActions(AdminWithdrawal withdrawal) {
    final children = <Widget>[];

    if (withdrawal.canReject) {
      children.add(
        Expanded(
          child: OutlinedButton(
            onPressed: () => _reject(withdrawal),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red[700],
              side: BorderSide(color: Colors.red.shade300),
            ),
            child: const Text('Reject'),
          ),
        ),
      );
    }

    if (withdrawal.canApprove) {
      children.add(const SizedBox(width: 10));
      children.add(
        Expanded(
          child: FilledButton(
            onPressed: () => _submit(withdrawal, 'APPROVED'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Approve'),
          ),
        ),
      );
    }

    if (withdrawal.canMarkPaid) {
      children.add(const SizedBox(width: 10));
      children.add(
        Expanded(
          child: FilledButton.icon(
            onPressed: () => _markPaid(withdrawal),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.navy,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.price_check, size: 18),
            label: const Text('Mark paid'),
          ),
        ),
      );
    }

    if (children.isEmpty) {
      return Text(
        withdrawal.reviewedAt == null
            ? 'No action left for this request.'
            : 'Settled on ${_formatDate(withdrawal.reviewedAt)}.',
        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
      );
    }

    return Row(children: children);
  }

  Widget _buildStatusBadge(AdminWithdrawal withdrawal) {
    late final Color color;
    switch (withdrawal.status) {
      case 'APPROVED':
        color = Colors.blue[700]!;
        break;
      case 'PAID':
        color = AppTheme.green;
        break;
      case 'REJECTED':
        color = Colors.red[700]!;
        break;
      default:
        color = Colors.orange[800]!;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        withdrawal.statusLabel,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildNote(String label, String note) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $note',
        style: TextStyle(fontSize: 12, color: Colors.grey[800], height: 1.4),
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'date not recorded';
    return _dateFormat.format(date.toLocal());
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String body,
    required VoidCallback onRetry,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey[600], height: 1.4),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collects the rejection reason. Owns its controller so the text survives the
/// dialog's exit animation, and the confirm button stays disabled until
/// something is typed: the backend requires a note to reject.
class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.withdrawal});

  final AdminWithdrawal withdrawal;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasNote = _controller.text.trim().isNotEmpty;
    return AlertDialog(
      backgroundColor: Colors.white,
      scrollable: true,
      title: const Text('Reject withdrawal request?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.withdrawal.advocateName} will see this reason, and '
            '${formatRupees(widget.withdrawal.amount)} stays in their wallet.',
            style: TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            maxLines: 3,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Reason (required)',
              hintText: 'Why this request cannot be paid now',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red[700],
            foregroundColor: Colors.white,
          ),
          onPressed: hasNote
              ? () => Navigator.of(context).pop(_controller.text.trim())
              : null,
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
