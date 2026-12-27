import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../core/constants.dart';
import '../providers/auth_provider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigateToNextScreen();
  }

  void _navigateToNextScreen() async {
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      final authProvider = context.read<AuthProvider>();
      // Wait for auth to be initialized before deciding where to navigate
      if (!authProvider.isInitialized) {
        await Future.doWhile(() async {
          await Future.delayed(const Duration(milliseconds: 100));
          return mounted && !context.read<AuthProvider>().isInitialized;
        });
        if (!mounted) return;
      }
      if (authProvider.isAuthenticated) {
        // Review item 1056: whether an advocate application is still under
        // review is not part of the profile, and the redirect cannot await a
        // network call, so it is read here once the profile has hydrated. A
        // failed lookup falls through to the role branches below rather than
        // blocking the splash.
        try {
          await authProvider.refreshApplicationStatus();
        } catch (_) {
          // Nothing to do: the role decides in that case.
        }
        if (!mounted) return;
        // Review item 1038: a first-time social sign-in has a profile but has
        // never chosen how it will use Nyaygen, so no dashboard is shown yet.
        if (authProvider.needsRoleSelection) {
          context.go('/role-selection');
        } else if (authProvider.isApplicant) {
          // Review item 1056: registering as an advocate does not change the
          // role - it stays `client` until a reviewer approves - so the pending
          // application, not the role, decides where this person lands.
          context.go('/my-application');
        } else if (authProvider.isAdvocate) {
          // Review item 1045: the role owns the landing surface, so an approved
          // advocate reaches their own dashboard even when the account also
          // carries the reviewer claim.
          context.go('/advocate/dashboard');
        } else if (authProvider.isAdmin) {
          // Review item 1026: a client account carrying the reviewer claim lands
          // on the review queue rather than the client home.
          context.go('/admin/applications');
        } else {
          context.go('/home');
        }
      } else {
        context.go('/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.saffron,
              Colors.white,
              AppTheme.green,
            ],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 20,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: const Icon(
                Icons.gavel,
                size: 60,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              AppConstants.appName,
              style: TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              AppConstants.tagline,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[800],
                fontStyle: FontStyle.italic,
              ),
            ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.only(bottom: 40),
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.navy),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
