import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/wallet.dart';
import '../../services/auth_service.dart';
import '../../services/wallet_service.dart';

/// Advocate wallet: derived balances, consultation-wise revenue and withdrawal
/// requests.
///
/// Review item 1030: completed consultations previously produced no visible
/// earnings. Every figure here is computed by the backend from completed
/// bookings and the advocate's own rates; withdrawals are requests for manual
/// review, not automatic payouts.
/// Review item 1037: the screen renders on every path. A failed load, including
/// the 403 an advocate whose application is still pending receives, now shows
/// above explicit zero states with a Retry instead of replacing the wallet.
class AdvocateWalletScreen extends StatefulWidget {
  const AdvocateWalletScreen({super.key});

  @override
  State<AdvocateWalletScreen> createState() => _AdvocateWalletScreenState();
}

class _AdvocateWalletScreenState extends State<AdvocateWalletScreen> {
  final WalletService _service = WalletService(AuthService());

  AdvocateWallet? _wallet;
  List<WithdrawalRecord> _withdrawals = const [];
  bool _isLoading = true;
  bool _isRequesting = false;
  String? _error;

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
      final results = await Future.wait<dynamic>([
        _service.getWallet(),
        _service.getWithdrawals(),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as AdvocateWallet;
        _withdrawals = results[1] as List<WithdrawalRecord>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      if (_wallet != null) {
        // Keep the figures already on screen when a refresh fails; a pull to
        // refresh should not blank a wallet the advocate was just reading.
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      } else {
        setState(() {
          _error = message;
          _isLoading = false;
        });
      }
    }
  }

  /// A wallet that could not be loaded is treated as an empty one: there is
  /// nothing to request in either case, and the banner explains why.
  AdvocateWallet get _walletOrZero => _wallet ?? AdvocateWallet();

  Future<void> _openWithdrawalSheet() async {
    final wallet = _walletOrZero;
    if (wallet.availableBalance <= 0) return;

    final draft = await showModalBottomSheet<_WithdrawalDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _WithdrawalSheet(availableBalance: wallet.availableBalance),
    );
    if (draft == null || !mounted) return;
    await _submitWithdrawal(draft.amount, draft.note);
  }

  Future<void> _submitWithdrawal(double amount, String? note) async {
    setState(() => _isRequesting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _service.requestWithdrawal(amount: amount, note: note);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Withdrawal request submitted for review'),
          backgroundColor: AppTheme.green,
        ),
      );
      await _load();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wallet & earnings'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload wallet',
            onPressed: _isLoading ? null : _load,
          ),
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'Home',
            onPressed: () => context.go('/home'),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _wallet == null) {
      return const Center(child: CircularProgressIndicator());
    }
    // A wallet with no figures is still a wallet. The screen renders on every
    // path so an advocate always sees the earnings section, at zero, plus what
    // went wrong.
    final wallet = _walletOrZero;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (_isLoading || _isRequesting) const LinearProgressIndicator(),
          if (_error != null) _buildErrorBanner(),
          _buildBalance(wallet),
          _buildActions(wallet),
          _buildTransactions(wallet),
          _buildWithdrawals(),
        ],
      ),
    );
  }

  /// One banner instead of a full-screen error, so the zero states underneath
  /// stay visible and the failure is attributable.
  Widget _buildErrorBanner() {
    final message = _error ?? 'Your wallet could not be loaded.';
    final inactive = _looksInactive(message);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                inactive ? Icons.hourglass_empty : Icons.error_outline,
                size: 18,
                color: Colors.orange,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  inactive
                      ? 'Your wallet opens once your advocate account is active'
                      : 'Wallet figures could not be refreshed',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            inactive
                ? 'The server answered: $message. Nothing is lost: earnings '
                    'appear here once your application is approved.'
                : message,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[800],
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _load,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
              if (inactive)
                TextButton(
                  onPressed: () => context.go('/my-application'),
                  child: const Text('Application status'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// The backend answers 403 (and "Not an active lawyer") while an application
  /// is still pending. That deserves its own wording, not "something failed".
  bool _looksInactive(String message) {
    final lower = message.toLowerCase();
    return lower.contains('not an active lawyer') ||
        lower.contains('not active') ||
        lower.contains('403') ||
        lower.contains('forbidden');
  }

  Widget _buildBalance(AdvocateWallet wallet) {
    final consultations = wallet.completedConsultations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.navy,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 18,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Available balance',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                formatRupees(wallet.availableBalance),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                consultations == 0
                    ? 'No earnings yet. Your first completed consultation '
                        'appears here.'
                    : '$consultations completed consultation'
                        '${consultations == 1 ? '' : 's'} · '
                        '${wallet.totalBillableMinutes} billable minutes',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: _statCard(
                  'Total earned',
                  formatRupees(wallet.totalEarned),
                  Icons.trending_up,
                  AppTheme.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _statCard(
                  'Pending review',
                  formatRupees(wallet.pendingAmount),
                  Icons.hourglass_bottom,
                  Colors.orange,
                ),
              ),
            ],
          ),
        ),
        if (wallet.totalEarned <= 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Total earned stays at ₹0 until a consultation is marked '
              'complete; it is derived from completed bookings, never entered '
              'by hand.',
              style: TextStyle(fontSize: 12, color: Colors.grey[700], height: 1.4),
            ),
          ),
        if (wallet.paidOutTotal > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Already paid out: ${formatRupees(wallet.paidOutTotal)}',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
          ),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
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
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(AdvocateWallet wallet) {
    final canRequest = wallet.availableBalance > 0 && !_isRequesting;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.saffron.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, size: 18, color: AppTheme.saffron),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Requests are reviewed manually',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Withdrawals are requests only. Each one is recorded here and '
            'reviewed by the Nyaygen team by hand; until then the amount '
            'counts as pending review, not as money already sent. There is no '
            'automatic payout, and this app transfers no money.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[700],
              height: 1.4,
            ),
          ),
          if (wallet.availableBalance <= 0) ...[
            const SizedBox(height: 8),
            Text(
              'Nothing is available to request yet: the balance grows as '
              'consultations are completed.',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: canRequest ? _openWithdrawalSheet : null,
              icon: const Icon(Icons.request_quote_outlined, size: 18),
              label: Text(
                wallet.availableBalance > 0
                    ? 'Request withdrawal'
                    : 'Nothing available to withdraw yet',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactions(AdvocateWallet wallet) {
    final transactions = wallet.transactions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Consultation-wise revenue',
          '${transactions.length} completed',
        ),
        if (transactions.isEmpty)
          _emptyState(
            Icons.receipt_long_outlined,
            'No completed consultations yet',
            'Each consultation you mark complete appears here with its '
                'duration, rate and amount.',
          )
        else
          ...transactions.map(_transactionCard),
      ],
    );
  }

  Widget _transactionCard(WalletTransaction transaction) {
    final date = transaction.date;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    date == null
                        ? 'Completed consultation'
                        : DateFormat('d MMM yyyy, h:mm a').format(date),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(
                  formatRupees(transaction.amount),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppTheme.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  transaction.mode == 'call' ? Icons.call : Icons.chat,
                  size: 14,
                  color: AppTheme.saffron,
                ),
                const SizedBox(width: 5),
                Text(
                  transaction.mode.toUpperCase(),
                  style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    transaction.displayClient,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey[800]),
                  ),
                ),
                Text(
                  'Completed',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${transaction.durationMinutes} min × '
              '${formatRupees(transaction.ratePerMinute)}/min · '
              'Ref ${transaction.reference}',
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            ),
            if (transaction.practiceArea.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                transaction.practiceArea,
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWithdrawals() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Withdrawal requests', '${_withdrawals.length} total'),
        if (_withdrawals.isEmpty)
          _emptyState(
            Icons.request_quote_outlined,
            'No withdrawal requests yet',
            'Requests you submit appear here with their review status and any '
                'reviewer note.',
          )
        else
          ..._withdrawals.map(_withdrawalCard),
      ],
    );
  }

  Widget _withdrawalCard(WithdrawalRecord record) {
    final statusColor = _statusColor(record.status);
    final requestedAt = record.requestedAt;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatRupees(record.amount),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: statusColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    record.statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (requestedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Requested ${DateFormat('d MMM yyyy').format(requestedAt)}',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
            if (record.note != null && record.note!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Your note: ${record.note}',
                style: TextStyle(fontSize: 12, color: Colors.grey[800]),
              ),
            ],
            if (record.reviewNote != null && record.reviewNote!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Reviewer: ${record.reviewNote}',
                style: TextStyle(fontSize: 12, color: Colors.grey[800]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'REQUESTED':
        return Colors.orange;
      case 'APPROVED':
        return Colors.blue;
      case 'PAID':
        return AppTheme.green;
      case 'REJECTED':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Widget _sectionHeader(String title, String trailing) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          Text(trailing, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String message) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: Colors.grey),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey[600], height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _WithdrawalDraft {
  final double amount;
  final String? note;

  const _WithdrawalDraft(this.amount, this.note);
}

class _WithdrawalSheet extends StatefulWidget {
  final double availableBalance;

  const _WithdrawalSheet({required this.availableBalance});

  @override
  State<_WithdrawalSheet> createState() => _WithdrawalSheetState();
}

class _WithdrawalSheetState extends State<_WithdrawalSheet> {
  late final TextEditingController _amountController;
  final TextEditingController _noteController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final balance = widget.availableBalance;
    _amountController = TextEditingController(
      text: balance == balance.roundToDouble()
          ? balance.round().toString()
          : balance.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = double.tryParse(_amountController.text.trim());
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (parsed > widget.availableBalance + 0.004) {
      setState(() {
        _error = 'You can request up to ${formatRupees(widget.availableBalance)}.';
      });
      return;
    }
    final note = _noteController.text.trim();
    Navigator.of(context).pop(
      _WithdrawalDraft(parsed, note.isEmpty ? null : note),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Request a withdrawal',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Available to request: ${formatRupees(widget.availableBalance)}',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (₹)',
                prefixIcon: Icon(Icons.currency_rupee, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 2,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'Anything the reviewer should know',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Submitting records a request only. Requests are reviewed '
              'manually; no automatic payout is made and no money is '
              'transferred by this app.',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submit,
                child: const Text('Submit request'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
