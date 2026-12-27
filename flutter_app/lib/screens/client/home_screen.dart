import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../core/constants.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_scaffold.dart';
import 'client_wallet_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    // Review item 1043: an advocate must never see the client home. The router
    // guard already refuses /home for that role; this is the safety net for any
    // other route that renders HomeScreen directly.
    if (auth.isAdvocate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/advocate/dashboard');
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return AppScaffold(
      currentIndex: 0,
      title: AppConstants.appName,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHero(context),
            const SizedBox(height: 16),
            _buildProfileCard(context),
            const SizedBox(height: 12),
            // Review item 1052: consultation charges had no way in from the
            // client home. The screen is pushed directly so the shared router
            // is left to whoever owns it.
            _buildWalletCard(context),
            const SizedBox(height: 24),
            _buildPracticeAreas(context),
            const SizedBox(height: 24),
            _buildHowItWorks(),
            // Review item 1034: the "Are you an advocate?" banner is gone from
            // the client home. Enrolment is entered from the role question after
            // sign-in or from the application row in Profile, not as a permanent
            // campaign shown to people who came for legal help.
            //
            // App Review 5.6 (build 22): a staff moderation shortcut must not
            // sit on the consumer home screen. An "Advocate reviews" card used
            // to be mounted here for any account carrying the admin claim, which
            // reads as a surface shown only outside App Review. Moderation is
            // reached from Profile > Reviewer tools, behind the router guard.
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.saffron, Color(0xFFFFB366)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Get Legal Help Today',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Book a consultation and track your legal matters in one place',
            style: TextStyle(
              fontSize: 16,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => context.go('/advocates'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppTheme.saffron,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: const Text(
              'Find an Advocate',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeAreas(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Practice Areas',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              _buildPracticeAreaCard(context, 'Family Law', Icons.family_restroom, Colors.pink),
              _buildPracticeAreaCard(context, 'Property Law', Icons.home, Colors.brown),
              _buildPracticeAreaCard(context, 'Criminal Law', Icons.gavel, Colors.red),
              _buildPracticeAreaCard(context, 'Corporate Law', Icons.business, Colors.blue),
              _buildPracticeAreaCard(context, 'Employment Law', Icons.work, Colors.purple),
              _buildPracticeAreaCard(context, 'Consumer Law', Icons.shopping_cart, Colors.green),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeAreaCard(BuildContext context, String title, IconData icon, Color color) {
    return Card(
      child: InkWell(
        onTap: () {
          // Carry the tapped area through so the list opens pre-filtered.
          context.go('/advocates?area=${Uri.encodeComponent(title)}');
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 40, color: color),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHowItWorks() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'How It Works',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          _buildStep(1, 'Choose a practice area',
              'Family, property, criminal, corporate, employment and consumer law'),
          _buildStep(2, 'Request a consultation',
              'Send a booking request once an advocate profile is live, with a note on what you need'),
          _buildStep(3, 'Track your matter',
              'Keep the case number, notes, tasks and document requests together'),
        ],
      ),
    );
  }

  /// Profile entry point, carrying the signed-in user's current role.
  Widget _buildProfileCard(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final role = auth.userRole == 'advocate'
        ? (user?.isVerified == true
            ? 'Advocate'
            : 'Advocate (pending verification)')
        : 'Regular user';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black12),
        ),
        child: ListTile(
          leading: const Icon(
            Icons.account_circle,
            size: 36,
            color: AppTheme.saffron,
          ),
          title: Text(
            user?.name.isNotEmpty == true ? user!.name : 'Your profile',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text('Profile & settings - $role'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/profile'),
        ),
      ),
    );
  }

  /// Entry point to the client's own consultation charges and recorded
  /// payments (review item 1052). It says what the screen does and, just as
  /// importantly, what it does not do.
  Widget _buildWalletCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black12),
        ),
        child: ListTile(
          leading: const Icon(
            Icons.account_balance_wallet_outlined,
            size: 32,
            color: AppTheme.navy,
          ),
          title: const Text(
            'Consultation payments',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: const Text(
            'See what each consultation costs and record a payment you already '
            'made. No payment is taken inside the app.',
            style: TextStyle(height: 1.4),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const ClientWalletScreen(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildStep(int number, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppTheme.saffron,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$number',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
