import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../models/lawyer_application.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/advocate_scaffold.dart';

/// The applicant's own advocate application: review status, the reviewer's
/// note, and the per-minute charges they advertise.
///
/// Review item 1008: once an application was approved there was no visible way
/// back to its status, so this screen is reachable from Profile at any time and
/// reads the same record the admin review writes.
class MyApplicationScreen extends StatefulWidget {
  const MyApplicationScreen({super.key});

  @override
  State<MyApplicationScreen> createState() => _MyApplicationScreenState();
}

class _MyApplicationScreenState extends State<MyApplicationScreen> {
  final ApiService _api = ApiService(AuthService());

  LawyerApplication? _application;
  bool _isLoading = true;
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
      final application = await _api.getMyApplication();
      if (!mounted) return;
      setState(() {
        _application = application;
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

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // Review item 1047: under the advocate shell this screen is a tab, not a
    // pushed page, so the app bar carries no back arrow that would imply a pop.
    // Its way out is the shell's Dashboard tab; the app-bar shortcut repeats it
    // for the case where the screen was reached from Profile instead.
    if (auth.isAdvocate || auth.isApplicant) {
      return AdvocateScaffold(
        currentIndex: 2,
        title: 'Advocate application',
        actions: _appBarActions(),
        child: _buildBody(),
      );
    }
    // Review item 1056: an ordinary client can still reach this screen, and an
    // advocate tab bar would be a lie there, so this branch keeps a plain app
    // bar with its own way back to the surface the client belongs on.
    return Scaffold(
      appBar: AppBar(
        title: const Text('Advocate application'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        actions: _appBarActions(),
      ),
      body: _buildBody(),
    );
  }

  List<Widget> _appBarActions() {
    return [
      IconButton(
        icon: const Icon(Icons.dashboard_outlined),
        tooltip: 'Dashboard',
        onPressed: () => context.go('/advocate/dashboard'),
      ),
      IconButton(
        icon: const Icon(Icons.refresh),
        tooltip: 'Refresh',
        onPressed: _isLoading ? null : _load,
      ),
    ];
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final application = _application;
    if (application == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.assignment_outlined, size: 56, color: AppTheme.saffron),
              const SizedBox(height: 16),
              const Text(
                'No application yet',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Apply with your Bar Council enrolment to be listed in the '
                'advocate directory. Applications are reviewed before a '
                'profile is published.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, height: 1.4),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => context.push('/lawyer-application'),
                icon: const Icon(Icons.assignment_ind_outlined),
                label: const Text('Apply to join as an advocate'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildStatusCard(application),
          const SizedBox(height: 16),
          _buildSectionHeader('Application details'),
          _infoTile(Icons.badge_outlined, 'Enrolment number',
              application.enrolmentNumber.isEmpty ? 'Not provided' : application.enrolmentNumber),
          _infoTile(Icons.business_outlined, 'Bar Council',
              application.barCouncil.isEmpty ? 'Not provided' : application.barCouncil),
          _infoTile(Icons.location_on_outlined, 'Jurisdiction',
              application.jurisdictionState.isEmpty ? 'Not provided' : application.jurisdictionState),
          _infoTile(Icons.location_city_outlined, 'City',
              application.city.isEmpty ? 'Not provided' : application.city),
          _infoTile(
            Icons.gavel_outlined,
            'Practice areas',
            application.practiceAreas.isEmpty
                ? 'Not provided'
                : application.practiceAreas.join(', '),
          ),
          _infoTile(
            Icons.language_outlined,
            'Languages',
            application.languages.isEmpty ? 'Not provided' : application.languages.join(', '),
          ),
          if (application.createdAt != null)
            _infoTile(Icons.event_outlined, 'Submitted',
                DateFormat('d MMM yyyy').format(application.createdAt!)),
          const SizedBox(height: 8),
          _buildSectionHeader('Consultation charges'),
          _infoTile(
            Icons.chat_outlined,
            'Chat',
            application.chatRatePerMinute > 0
                ? '₹${application.chatRatePerMinute.toStringAsFixed(0)}/min'
                : 'Not set',
          ),
          _infoTile(
            Icons.call_outlined,
            'Call',
            application.callRatePerMinute > 0
                ? '₹${application.callRatePerMinute.toStringAsFixed(0)}/min'
                : 'Not set',
          ),
          _infoTile(
            Icons.card_giftcard_outlined,
            'First consultation',
            application.freeFirstConsultation ? 'Free' : 'Charged at your rate',
          ),
          if (application.chatRatePerMinute <= 0 &&
              application.callRatePerMinute <= 0) ...[
            const SizedBox(height: 8),
            _buildRatesRequiredCallout(),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: OutlinedButton.icon(
              onPressed: _showRatesDialog,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit charges'),
            ),
          ),
          if (application.status == 'active') ...[
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.go('/advocate/dashboard'),
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('Open my dashboard'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.saffron,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildStatusCard(LawyerApplication application) {
    final color = _statusColor(application.status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_statusIcon(application.status), color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _statusLabel(application.status),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _statusExplanation(application.status),
              style: TextStyle(color: Colors.grey[800], height: 1.4),
            ),
            if (application.verificationNote != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reviewer note',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(application.verificationNote!),
                  ],
                ),
              ),
            ],
            if (application.reviewedBy != null) ...[
              const SizedBox(height: 8),
              Text(
                'Reviewed by ${application.reviewedBy}'
                '${application.reviewedAt != null ? ' on ${DateFormat('d MMM yyyy').format(application.reviewedAt!)}' : ''}',
                style: TextStyle(color: Colors.grey[600], fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Review item 1054: charges are required rather than optional. An
  /// application with both rates at zero is rejected by the backend, and a
  /// consultation with no price cannot be booked, so the gap is called out here
  /// where it can be closed.
  Widget _buildRatesRequiredCallout() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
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
              const Expanded(
                child: Text(
                  'Consultation charges are required',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Both your chat and call rates are at zero. An application with no '
            'charge is rejected, and a client cannot book a consultation that '
            'has no price, so set at least one rate.',
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey[800],
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _showRatesDialog,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Set consultation charges'),
          ),
        ],
      ),
    );
  }

  Future<void> _showRatesDialog() async {
    final application = _application;
    if (application == null) return;

    final chatController = TextEditingController(
      text: application.chatRatePerMinute > 0
          ? application.chatRatePerMinute.toStringAsFixed(0)
          : '',
    );
    final callController = TextEditingController(
      text: application.callRatePerMinute > 0
          ? application.callRatePerMinute.toStringAsFixed(0)
          : '',
    );
    var freeFirst = application.freeFirstConsultation;
    var isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Consultation charges'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your own per-minute rates. Clients see these on your '
                      'card; ₹10-₹25 per minute is the range most advocates '
                      'quote.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: chatController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Chat ₹/min',
                        prefixIcon: Icon(Icons.chat_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: callController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Call ₹/min',
                        prefixIcon: Icon(Icons.call_outlined),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Free first consultation'),
                      value: freeFirst,
                      activeColor: AppTheme.saffron,
                      onChanged: (value) => setDialogState(() => freeFirst = value),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          setDialogState(() => isSaving = true);
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await _api.updateAdvocateRates(
                              advocateId: application.id,
                              chatRatePerMinute:
                                  double.tryParse(chatController.text.trim()) ?? 0,
                              callRatePerMinute:
                                  double.tryParse(callController.text.trim()) ?? 0,
                              freeFirstConsultation: freeFirst,
                            );
                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Consultation charges updated'),
                                backgroundColor: AppTheme.green,
                              ),
                            );
                            _load();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  e.toString().replaceFirst('Exception: ', ''),
                                ),
                              ),
                            );
                          }
                        },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    chatController.dispose();
    callController.dispose();
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey),
      ),
    );
  }

  Widget _infoTile(IconData icon, String label, String value) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: AppTheme.saffron),
        title: Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
        subtitle: Text(value, style: const TextStyle(fontSize: 15, color: Colors.black87)),
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'active':
        return 'Approved - profile published';
      case 'rejected':
        return 'Application rejected';
      case 'suspended':
        return 'Profile suspended';
      default:
        return 'Under review';
    }
  }

  String _statusExplanation(String status) {
    switch (status) {
      case 'active':
        return 'Your profile is listed in the advocate directory and you can '
            'accept consultations from your dashboard.';
      case 'rejected':
        return 'This application was not approved. You can re-apply with '
            'corrected details.';
      case 'suspended':
        return 'Your profile is hidden from clients. Contact support to '
            'resolve the suspension.';
      default:
        return 'Your application is awaiting review. Every application is '
            'checked against the Bar Council enrolment before a profile is '
            'published.';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'active':
        return AppTheme.green;
      case 'rejected':
      case 'suspended':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'active':
        return Icons.verified_user_outlined;
      case 'rejected':
        return Icons.cancel_outlined;
      case 'suspended':
        return Icons.pause_circle_outline;
      default:
        return Icons.hourglass_empty;
    }
  }
}
