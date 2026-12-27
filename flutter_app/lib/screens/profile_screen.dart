import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/lawyer_application.dart';
import '../models/user_profile.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

/// Profile, current role, account settings and sign-out for the signed-in
/// account. Shared by clients and advocates: it renders its own app bar instead
/// of the client tab scaffold, so it works the same from either surface.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ApiService _api = ApiService(AuthService());

  /// The signed-in person's own advocate application, when there is one. It
  /// decides whether the application row is a status view or is absent, so a
  /// plain client is never offered advocate onboarding from their own profile
  /// (review items 1034 and 1046).
  LawyerApplication? _application;

  @override
  void initState() {
    super.initState();
    _loadApplication();
  }

  Future<void> _loadApplication() async {
    try {
      final application = await _api.getMyApplication();
      if (!mounted) return;
      setState(() => _application = application);
    } catch (_) {
      // No verdict (offline, or no application on file): the row stays hidden
      // rather than assuming this person wants to enrol.
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;

    // Shared by both roles, so its own way back has to follow the role: an
    // advocate's home is the dashboard, never the client home (review item 1043).
    // Review item 1056: an applicant has no client experience yet either, so
    // their home is the application whose status this profile is reporting.
    final homeRoute = auth.isAdvocate
        ? '/advocate/dashboard'
        : (auth.isApplicant ? '/my-application' : '/home');

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          // Opened from an app bar button rather than a pushed route, so there
          // may be nothing to pop.
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(homeRoute),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: auth.isAdvocate ? 'Dashboard' : 'Home',
            onPressed: () => context.go(homeRoute),
          ),
        ],
      ),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : _ProfileBody(user: user, auth: auth, application: _application),
    );
  }
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({
    required this.user,
    required this.auth,
    required this.application,
  });

  final UserProfile user;
  final AuthProvider auth;
  final LawyerApplication? application;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _buildHeader(context),
        _buildSectionHeader('Account'),
        _infoTile(Icons.email_outlined, 'Email', user.email),
        _infoTile(
          Icons.phone_outlined,
          'Phone',
          user.phone?.isNotEmpty == true ? user.phone! : 'Not added',
        ),
        _infoTile(Icons.badge_outlined, 'Role', _roleLabel),
        if (_isAdvocate) ...[
          _buildSectionHeader('Advocate details'),
          if (user.barCouncilId != null)
            _infoTile(Icons.business_outlined, 'Bar Council', user.barCouncilId!),
          if (user.practiceArea != null)
            _infoTile(Icons.gavel_outlined, 'Practice Area', user.practiceArea!),
          if (user.jurisdictionState != null)
            _infoTile(Icons.location_on_outlined, 'Jurisdiction',
                user.jurisdictionState!),
          if (user.city != null)
            _infoTile(Icons.location_city_outlined, 'City', user.city!),
          if (user.languages.isNotEmpty)
            _infoTile(Icons.language_outlined, 'Languages', user.languages.join(', ')),
        ],
        _buildSectionHeader('Account settings'),
        _actionTile(
          context,
          icon: Icons.edit_outlined,
          label: 'Edit profile',
          subtitle: 'Name and phone number',
          onTap: () => _showEditProfileDialog(context),
        ),
        // Review items 1034 and 1046: this is a status view for someone who has
        // applied or is already an advocate. A plain client never sees the row,
        // and an enrolled advocate sees the outcome instead of an invitation to
        // apply again. The status stays reachable after approval, which was the
        // gap once a reviewer approved an applicant.
        // Review item 1056: the application state can be known before the
        // record itself loads, and an applicant must never be shown an
        // invitation to apply a second time (item 1046).
        if (_isAdvocate || auth.isApplicant || application != null)
          _actionTile(
            context,
            icon: Icons.assignment_outlined,
            label: 'Advocate application',
            subtitle: _applicationSubtitle,
            onTap: () => context.go('/my-application'),
          ),
        if (_isAdvocate)
          _actionTile(
            context,
            icon: Icons.dashboard_outlined,
            label: 'My dashboard',
            subtitle: 'Consultations booked with you',
            onTap: () => context.go('/advocate/dashboard'),
          ),
        _actionTile(
          context,
          icon: Icons.privacy_tip_outlined,
          label: 'Privacy & data',
          subtitle: 'How your information is handled',
          onTap: () => context.go('/privacy'),
        ),
        if (auth.isAdmin) ...[
          _buildSectionHeader('Reviewer tools'),
          _actionTile(
            context,
            icon: Icons.assignment_turned_in_outlined,
            label: 'Advocate applications',
            subtitle: 'Review, approve or reject applications',
            onTap: () => context.go('/admin/applications'),
          ),
        ],
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: OutlinedButton.icon(
            onPressed: () => _confirmSignOut(context),
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red),
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
      ],
    );
  }

  bool get _isAdvocate => user.role == 'advocate';

  /// What the application row says. The reviewer's record is authoritative; the
  /// profile flag is the fallback when the record could not be loaded.
  String get _applicationSubtitle {
    final record = application;
    if (record == null) {
      if (_isAdvocate) {
        return user.isVerified
            ? 'Approved - your profile is live'
            : 'Application under review';
      }
      // Review item 1056: the profile knows an application exists even when the
      // review record could not be loaded, so the row still reports it.
      if (auth.isApplicant) {
        return auth.applicationStatus == 'rejected'
            ? 'Not approved - open to read the reviewer note'
            : 'Application under review';
      }
      return 'Status of your application';
    }
    switch (record.status) {
      case 'active':
        return 'Approved - your profile is live';
      case 'rejected':
        return 'Not approved - open to read the reviewer note';
      case 'suspended':
        return 'Suspended - contact support';
      default:
        return 'Application under review';
    }
  }

  /// What the reviewer asked to see: the signed-in user's current role.
  /// Reviewer access is a Firebase claim layered on top of the role, so it is
  /// shown as its own badge rather than replacing the role.
  ///
  /// Review item 1056: an application under review does not change `role` - it
  /// stays `client` until a reviewer approves, which is deliberate - so the
  /// application is what stops an applicant from being labelled a plain client.
  /// The wording follows the status rather than assuming the review is pending,
  /// because a rejected application is not awaiting anything.
  String get _roleLabel {
    if (_isAdvocate) {
      return user.isVerified ? 'Advocate' : 'Advocate (pending verification)';
    }
    if (auth.isApplicant) {
      switch (auth.applicationStatus) {
        case 'rejected':
          return 'Advocate application not approved';
        case 'suspended':
          return 'Advocate access suspended';
        default:
          return 'Advocate (pending verification)';
      }
    }
    return 'Regular user';
  }

  Color get _roleColor {
    if (_isAdvocate) return user.isVerified ? AppTheme.green : Colors.orange;
    if (auth.isApplicant) {
      // Review item 1056: pending is waiting on us and reads as a live status;
      // a rejected or suspended application is not, so it is not coloured like
      // one.
      return auth.applicationStatus == 'pending' ? Colors.orange : Colors.grey;
    }
    return AppTheme.saffron;
  }

  IconData get _roleIcon {
    // A gavel states what the account is applying for without claiming the
    // verification an applicant does not have yet (review item 1056).
    if (_isAdvocate || auth.isApplicant) return Icons.gavel_outlined;
    return Icons.person_outline;
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          CircleAvatar(
            radius: 44,
            backgroundColor: AppTheme.saffron,
            child: Text(
              _initials(user.name),
              style: const TextStyle(
                fontSize: 30,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            user.name.isEmpty ? 'Nyaygen user' : user.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            user.email,
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildBadge(_roleIcon, _roleLabel, _roleColor),
              if (auth.isAdmin)
                _buildBadge(
                  Icons.shield_outlined,
                  'Reviewer access',
                  Colors.deepPurple,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.6,
          color: Colors.grey[600],
        ),
      ),
    );
  }

  Widget _infoTile(IconData icon, String label, String value) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(icon, color: AppTheme.saffron),
        title: Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        subtitle: Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Colors.black87,
          ),
        ),
      ),
    );
  }

  Widget _actionTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(icon, color: AppTheme.saffron),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Future<void> _showEditProfileDialog(BuildContext context) async {
    final nameController = TextEditingController(text: user.name);
    final phoneController = TextEditingController(text: user.phone ?? '');
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit profile'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Please enter your name'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  helperText: 'Indian mobile, e.g. +91 98765 43210',
                ),
                // Review item 1044: catch a malformed number before it reaches
                // the backend's uniqueness check. An empty field is allowed so a
                // number can still be cleared.
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return null;
                  if (!AppConstants.isValidIndianMobile(text)) {
                    return 'Enter a 10-digit mobile number starting 6-9';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved != true || !context.mounted) {
      nameController.dispose();
      phoneController.dispose();
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final ok = await auth.updateProfile(
      name: nameController.text.trim(),
      phone: phoneController.text.trim(),
    );
    nameController.dispose();
    phoneController.dispose();

    // The service already worded a refused phone number; showing that text is
    // what tells the person the number belongs to another account (1044).
    final failure = (auth.error ?? '').trim();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Profile updated'
              : (failure.isNotEmpty ? failure : 'Could not update your profile'),
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to use Nyaygen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      // The router redirect takes the user back to /login once the session
      // clears, so no navigation is needed here.
      await auth.signOut();
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}
