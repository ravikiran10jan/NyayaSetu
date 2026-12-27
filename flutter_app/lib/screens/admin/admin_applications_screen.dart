import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../models/lawyer_application.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import 'admin_console_screen.dart';

/// Review queue for advocate applications.
///
/// Only reachable by accounts carrying the Firebase `admin` custom claim; the
/// router guard and the backend `/api/admin/**` rule both enforce that. Deciding
/// here is what publishes a profile, so the copy avoids implying anything is
/// verified automatically.
class AdminApplicationsScreen extends StatefulWidget {
  /// Whether to offer the console in the app bar. The console pushes this
  /// queue with the link turned off, so the two cannot stack each other.
  final bool showConsoleLink;

  const AdminApplicationsScreen({super.key, this.showConsoleLink = true});

  @override
  State<AdminApplicationsScreen> createState() =>
      _AdminApplicationsScreenState();
}

class _AdminApplicationsScreenState extends State<AdminApplicationsScreen> {
  late final ApiService _apiService;
  List<LawyerApplication> _applications = const [];
  bool _isLoading = true;
  bool _pendingOnly = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _apiService = ApiService(AuthService());
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final applications = await _apiService.getLawyerApplications();
      if (!mounted) return;
      setState(() {
        _applications = applications;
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

  int get _pendingCount => _applications.where((a) => a.isPending).length;

  List<LawyerApplication> get _visible => _pendingOnly
      ? _applications.where((a) => a.isPending).toList()
      : _applications;

  Future<void> _decide(LawyerApplication application, String status) async {
    final isApprove = status == 'active';
    final note = await _askForNote(application, isApprove);
    if (note == null) return;

    setState(() => _busyId = application.id);
    try {
      final outcome = await _apiService.reviewLawyerApplication(
        applicationId: application.id,
        status: status,
        verificationNote: note,
      );
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(outcome.message),
          duration: const Duration(seconds: 5),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  /// Two entry points share this screen: a `Navigator.push` from the console
  /// and a GoRouter location from the profile/home tiles. Pop the navigator
  /// when it holds something, otherwise fall back to the router, and leave
  /// the reviewer on their profile rather than stranded.
  void _handleBack(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/profile');
  }

  /// Collects the reviewer's note. Returns null when cancelled, so an empty
  /// note on approve is distinguishable from backing out.
  Future<String?> _askForNote(LawyerApplication application, bool isApprove) {
    return showDialog<String>(
      context: context,
      builder: (_) => _ReviewNoteDialog(
        application: application,
        isApprove: isApprove,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Advocate Applications'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => _handleBack(context),
        ),
        actions: [
          if (widget.showConsoleLink)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings_outlined),
              tooltip: 'Admin console',
              // Pushed with Navigator, not routed: the running router is
              // inline in main.dart, which this change set does not own.
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AdminConsoleScreen()),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'Home',
            onPressed: () => context.go('/home'),
          ),
          IconButton(
            onPressed: _isLoading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    final pending = _pendingCount;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pending == 1
                      ? '1 application awaiting review'
                      : '$pending applications awaiting review',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Approving publishes the profile and verifies the account.',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Pending')),
              ButtonSegment(value: false, label: Text('All')),
            ],
            selected: {_pendingOnly},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _pendingOnly = selection.first),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildMessage(
        icon: Icons.lock_outline,
        title: 'Could not load applications',
        body: _error!,
        onRetry: _load,
      );
    }

    final items = _visible;
    if (items.isEmpty) {
      return _buildMessage(
        icon: Icons.inbox_outlined,
        title: _pendingOnly ? 'Nothing to review' : 'No applications yet',
        body: _pendingOnly
            ? 'No applications are waiting for a decision. Switch to "All" to '
                'see previously reviewed ones.'
            : 'Advocate applications submitted from the app will appear here.',
        onRetry: _load,
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _buildCard(items[index]),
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
      child: Padding(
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
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(LawyerApplication application) {
    final isBusy = _busyId == application.id;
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AppTheme.navy,
                  child: Text(
                    application.initials,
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
                        application.name.isEmpty ? 'Unnamed applicant' : application.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        application.email,
                        style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
                _buildStatusChip(application.status),
              ],
            ),
            const SizedBox(height: 14),
            _buildDetailRow('Bar Council', application.barCouncil),
            _buildDetailRow('Enrolment no.', application.enrolmentNumber),
            _buildDetailRow(
              'Jurisdiction',
              [
                application.jurisdictionState,
                application.city,
              ].where((v) => v.isNotEmpty).join(' · '),
            ),
            _buildDetailRow('Experience', application.experienceLabel),
            if (application.practiceAreas.isNotEmpty) ...[
              const SizedBox(height: 10),
              _buildTagWrap(application.practiceAreas, AppTheme.saffron),
            ],
            if (application.languages.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildTagWrap(application.languages, AppTheme.navy),
            ],
            const SizedBox(height: 12),
            Text(
              _reviewTrail(application),
              style: TextStyle(fontSize: 12, color: Colors.grey[600], height: 1.4),
            ),
            if (application.verificationNote != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Note: ${application.verificationNote}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[800], height: 1.4),
                ),
              ),
            ],
            const SizedBox(height: 14),
            _buildActions(application, isBusy),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    late final Color color;
    late final String label;
    switch (status) {
      case 'active':
        color = AppTheme.green;
        label = 'Approved';
        break;
      case 'rejected':
        color = Colors.red[700]!;
        label = 'Rejected';
        break;
      case 'suspended':
        color = Colors.orange[800]!;
        label = 'Suspended';
        break;
      default:
        color = Colors.blueGrey;
        label = 'Pending';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagWrap(List<String> values, Color color) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: values
          .map(
            (value) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                value,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ),
          )
          .toList(),
    );
  }

  String _reviewTrail(LawyerApplication application) {
    final submitted = application.createdAt;
    final buffer = StringBuffer();
    if (submitted != null) {
      buffer.write('Submitted ${_formatDate(submitted)}');
    } else {
      buffer.write('Submitted date not recorded');
    }
    if (application.reviewedAt != null) {
      buffer.write(' · Reviewed ${_formatDate(application.reviewedAt!)}');
      if (application.reviewedBy != null) {
        buffer.write(' by ${application.reviewedBy}');
      }
    }
    return buffer.toString();
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final local = date.toLocal();
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  Widget _buildActions(LawyerApplication application, bool isBusy) {
    if (isBusy) {
      return const Padding(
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
      );
    }

    final children = <Widget>[];

    if (application.isPending) {
      children.add(
        Expanded(
          child: OutlinedButton(
            onPressed: () => _decide(application, 'rejected'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red[700],
              side: BorderSide(color: Colors.red.shade300),
            ),
            child: const Text('Reject'),
          ),
        ),
      );
      children.add(const SizedBox(width: 12));
      children.add(
        Expanded(
          child: FilledButton(
            onPressed: () => _decide(application, 'active'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Approve'),
          ),
        ),
      );
    } else if (application.status == 'active') {
      children.add(
        Expanded(
          child: OutlinedButton(
            onPressed: () => _decide(application, 'suspended'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.orange[800],
              side: BorderSide(color: Colors.orange.shade300),
            ),
            child: const Text('Suspend'),
          ),
        ),
      );
    } else {
      children.add(
        Expanded(
          child: FilledButton(
            onPressed: () => _decide(application, 'active'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Approve'),
          ),
        ),
      );
    }

    return Row(children: children);
  }
}

/// Owns the note field's controller so it outlives the dialog's exit animation.
/// [scrollable] keeps the dialog within the space left by a raised keyboard.
class _ReviewNoteDialog extends StatefulWidget {
  const _ReviewNoteDialog({
    required this.application,
    required this.isApprove,
  });

  final LawyerApplication application;
  final bool isApprove;

  @override
  State<_ReviewNoteDialog> createState() => _ReviewNoteDialogState();
}

class _ReviewNoteDialogState extends State<_ReviewNoteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isApprove = widget.isApprove;
    return AlertDialog(
      backgroundColor: Colors.white,
      scrollable: true,
      title: Text(isApprove ? 'Approve application?' : 'Reject application?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isApprove
                ? '${widget.application.name} will be published in the '
                    'advocate directory and their account marked verified.'
                : '${widget.application.name} will not be published, and any '
                    'verified access is withdrawn.',
            style:
                TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: isApprove
                  ? 'Note (optional)'
                  : 'Reason (stored on the application)',
              hintText: isApprove
                  ? 'Enrolment number confirmed against the Bar Council roll'
                  : 'Why the application cannot be accepted',
              border: const OutlineInputBorder(),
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
            backgroundColor: isApprove ? AppTheme.green : Colors.red[700],
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(isApprove ? 'Approve' : 'Reject'),
        ),
      ],
    );
  }
}
