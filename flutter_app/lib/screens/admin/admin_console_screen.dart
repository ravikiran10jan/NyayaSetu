import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/wallet.dart' show formatRupees;
import '../../providers/auth_provider.dart';
import '../../services/admin_api_service.dart';
import '../../services/auth_service.dart';
import 'admin_applications_screen.dart';
import 'admin_consultations_screen.dart';
import 'admin_users_screen.dart';
import 'admin_withdrawals_screen.dart';

/// Landing page of the internal Super Admin console (defect 1036).
///
/// Opened imperatively with `Navigator.push` from the applications queue's app
/// bar instead of through a router entry: the running router is inline in
/// `main.dart`, which this change set does not own, and `Navigator.push` keeps
/// the console reachable without touching it.
///
/// Access is the Firebase `admin` custom claim. [AuthProvider] already reflects
/// that claim, so a non-admin is refused here and no request is sent — the
/// backend would answer 403 anyway, and a doomed call looks like a broken app.
class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  late final AdminApiService _service;
  AdminSummary? _summary;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = AdminApiService(AuthService());
    if (context.read<AuthProvider>().isAdmin) {
      // After the first frame: _load() calls setState, which is illegal while
      // this element is still being mounted.
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    } else {
      _isLoading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final summary = await _service.getSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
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

  void _open(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthProvider>().isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin console'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          // Always reached with Navigator.push, so a pop is the whole story.
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            onPressed: isAdmin && !_isLoading ? _load : null,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: !isAdmin ? _buildDenied() : _buildBody(),
    );
  }

  /// Explicit refusal rather than an empty console: an unauthorised account
  /// needs to know the tools exist and are not theirs, and that support grants
  /// the claim rather than the app.
  Widget _buildDenied() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppTheme.navy.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_outline, size: 44, color: AppTheme.navy),
          ),
          const SizedBox(height: 24),
          const Text(
            'Admin access required',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'This account does not carry the admin permission, so user '
            'management, monitoring and settlement tools are unavailable.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.45),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.saffron.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.saffron.withOpacity(0.3)),
            ),
            child: Text(
              'Access cannot be granted from inside the app. Ask the Nyaygen '
              'operations team to add the admin permission to your staff account.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[800], height: 1.4),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Go back'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _summary == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildMessage(
        icon: Icons.cloud_off,
        title: 'Could not load the summary',
        body: _error!,
        onRetry: _load,
      );
    }

    final summary = _summary;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          _buildSectionTitle('Operational summary'),
          const SizedBox(height: 8),
          if (_isLoading) ...[
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 12),
          ],
          if (summary == null)
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade300),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'No figures were returned. Pull down to refresh.',
                  style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                ),
              ),
            )
          else ...[
            _buildMetrics(_metricsFor(summary)),
            if (summary.advocatesByStatus.isNotEmpty ||
                summary.bookingsByStatus.isNotEmpty)
              _buildBreakdown(summary),
          ],
          const SizedBox(height: 20),
          _buildSectionTitle('Operations'),
          const SizedBox(height: 8),
          _buildTile(
            icon: Icons.fact_check_outlined,
            title: 'Advocate applications',
            subtitle: 'Review the application queue (same flow as before)',
            onTap: () => _open(const AdminApplicationsScreen(showConsoleLink: false)),
          ),
          _buildTile(
            icon: Icons.people_alt_outlined,
            title: 'Users',
            subtitle: 'Search accounts, roles and verification',
            onTap: () => _open(const AdminUsersScreen()),
          ),
          _buildTile(
            icon: Icons.event_note_outlined,
            title: 'Consultations',
            subtitle: 'Platform-wide bookings by status and mode',
            onTap: () => _open(const AdminConsultationsScreen()),
          ),
          _buildTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Settlements',
            subtitle: 'Withdrawal requests; payouts stay manual',
            onTap: () => _open(const AdminWithdrawalsScreen()),
          ),
          const SizedBox(height: 20),
          _buildFootnote(),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 22,
              backgroundColor: AppTheme.navy,
              child: Icon(Icons.admin_panel_settings,
                  color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Super Admin',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Platform-wide figures. Actions taken here are visible to '
                    'clients and advocates immediately.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600], height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppTheme.navy,
      ),
    );
  }

  List<_Metric> _metricsFor(AdminSummary summary) {
    return [
      _Metric('Users', '${summary.users}', Icons.people_alt_outlined),
      _Metric('Advocates', '${summary.totalAdvocates}', Icons.gavel),
      _Metric('Consultations', '${summary.totalBookings}', Icons.event_note_outlined),
      _Metric(
        'Completed consultations',
        '${summary.completedConsultations}',
        Icons.task_alt,
      ),
      _Metric(
        'Earnings accrued',
        formatRupees(summary.earningsAccrued),
        Icons.currency_rupee,
      ),
      _Metric(
        // The count alone could not be checked against Settlements, which lists
        // the requests and their total. Both are shown so the two agree on sight
        // (review item 1071).
        'Withdrawals pending',
        summary.withdrawalsPending == 0
            ? '0'
            : '${summary.withdrawalsPending} · '
                '${formatRupees(summary.withdrawalsPendingAmount)}',
        Icons.pending_actions_outlined,
      ),
    ];
  }

  /// Two cards per row; [IntrinsicHeight] keeps a wrapped label from leaving its
  /// neighbour short.
  Widget _buildMetrics(List<_Metric> metrics) {
    final rows = <Widget>[];
    for (var index = 0; index < metrics.length; index += 2) {
      final pair = metrics.skip(index).take(2).toList();
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _MetricCard(metric: pair.first)),
                const SizedBox(width: 12),
                Expanded(
                  child: pair.length > 1
                      ? _MetricCard(metric: pair[1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildBreakdown(AdminSummary summary) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (summary.advocatesByStatus.isNotEmpty) ...[
              _buildBreakdownRow('Advocates by status', summary.advocatesByStatus),
              if (summary.bookingsByStatus.isNotEmpty) const SizedBox(height: 10),
            ],
            if (summary.bookingsByStatus.isNotEmpty)
              _buildBreakdownRow('Consultations by status', summary.bookingsByStatus),
          ],
        ),
      ),
    );
  }

  Widget _buildBreakdownRow(String label, Map<String, int> counts) {
    final keys = counts.keys.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: keys
              .map(
                (key) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.navy.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$key ${counts[key]}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.navy),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _buildTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: AppTheme.saffron.withOpacity(0.12),
          child: Icon(icon, color: AppTheme.saffron, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      ),
    );
  }

  Widget _buildFootnote() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: Colors.orange[800]),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Approving an application publishes the advocate profile. '
              'Settlement decisions are paperwork only — money is never moved '
              'from inside the app.',
              style: TextStyle(fontSize: 12, color: Colors.grey[800], height: 1.4),
            ),
          ),
        ],
      ),
    );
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

class _Metric {
  final String label;
  final String value;
  final IconData icon;

  const _Metric(this.label, this.value, this.icon);
}

class _MetricCard extends StatelessWidget {
  final _Metric metric;

  const _MetricCard({required this.metric});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(metric.icon, size: 18, color: AppTheme.saffron),
          const SizedBox(height: 8),
          Text(
            metric.value,
            // Addressed by label so the gate can read this one figure and
            // compare it with the Settlements list (review item 1071).
            key: Key(
              'admin_metric_${metric.label.toLowerCase().replaceAll(' ', '_')}',
            ),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            metric.label,
            style: TextStyle(fontSize: 12, color: Colors.grey[600], height: 1.3),
          ),
        ],
      ),
    );
  }
}
