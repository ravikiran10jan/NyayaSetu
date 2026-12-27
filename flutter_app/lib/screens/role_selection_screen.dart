import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/auth_provider.dart';

/// Asked once, right after a first-time social sign-in (review item 1038).
///
/// The answer cannot grant a role: `role` is backend-owned, and only an approved
/// application turns an account into an advocate. So the choice decides where
/// the person goes next - the client home, or the enrolment form - and nothing
/// is written to their profile.
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  void _continue(BuildContext context, {required bool asAdvocate}) {
    final auth = context.read<AuthProvider>();
    // Navigate first: answering the question notifies the router, and the
    // redirect that keeps a finished user away from this screen would otherwise
    // race the navigation and flash the client home on the advocate path.
    if (asAdvocate) {
      // Review item 1053: `go`, not `push`. The enrolment form opens the status
      // screen with `go` once the application is submitted, so it no longer pops
      // itself and a pushed copy would be left underneath as dead history.
      // Review item 1046: an application already on file is a status view, not a
      // second invitation to enrol; the "Use a different account" escape below
      // still covers a wrong Google account.
      context.go(auth.isApplicant ? '/my-application' : '/lawyer-application');
    } else {
      context.go('/home');
    }
    auth.completeRoleSelection();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose your path'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        // Nothing to go back to: this is the first screen after a new sign-in.
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              const Text(
                'How will you use Nyaygen?',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'This decides which workspace opens for you. It does not '
                'change what your account is allowed to do.',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[700],
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              _buildChoice(
                context,
                icon: Icons.person_outline,
                title: 'I need legal help',
                subtitle: 'Client account',
                description:
                    'Find an advocate, book a consultation and keep your '
                    'matters, notes and documents together.',
                onTap: () => _continue(context, asAdvocate: false),
              ),
              const SizedBox(height: 16),
              _buildChoice(
                context,
                icon: Icons.gavel,
                title: 'I am an advocate',
                subtitle: 'Enrolment form',
                description:
                    'Apply to join the advocate panel with your Bar Council '
                    'enrolment. Your profile is published after verification.',
                onTap: () => _continue(context, asAdvocate: true),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.saffron.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.saffron.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 18,
                      color: AppTheme.saffron,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Choosing "I am an advocate" does not grant advocate '
                        'access. A reviewer verifies your Bar Council enrolment '
                        'and only then is advocate access activated; until the '
                        'review is complete your account keeps client access.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[800],
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // A first-time social sign-in can land on the wrong Google
              // account; without this the question has no way out because the
              // app bar has no back button.
              TextButton(
                onPressed: () async {
                  await context.read<AuthProvider>().signOut();
                  // The router returns an unauthenticated session to /login, so
                  // no navigation is needed here.
                },
                child: const Text('Use a different account'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChoice(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String description,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.black12),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppTheme.saffron.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppTheme.saffron),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.saffron,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[700],
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}
