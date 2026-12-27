import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../screens/splash_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/client/home_screen.dart';
import '../screens/client/advocates_screen.dart';
import '../screens/client/booking_screen.dart';
import '../screens/client/my_consultations_screen.dart';
import '../screens/client/workspace_screen.dart';
import '../screens/client/matter_detail_screen.dart';
import '../screens/anonymous/anonymous_chat_screen.dart';
import '../screens/advocate/advocate_dashboard_screen.dart';
import '../screens/advocate/advocate_profile_screen.dart';
import '../screens/advocate/wallet_screen.dart';
import '../screens/admin/access_denied_screen.dart';
import '../screens/admin/admin_applications_screen.dart';
import '../screens/lawyer_application_screen.dart';
import '../screens/privacy_center_screen.dart';

/// Reviewer routes require the Firebase `admin` custom claim. The global
/// redirect below covers every `/admin*` path; this route-level check keeps a
/// future route in this file from shipping without the same guard.
String? _adminGuard(BuildContext context, GoRouterState state) {
  return context.read<AuthProvider>().isAdmin ? null : '/access-denied';
}

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/home',
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: '/advocates',
      builder: (context, state) => const AdvocatesScreen(),
    ),
    GoRoute(
      path: '/booking/:advocateId',
      builder: (context, state) {
        final advocateId = state.pathParameters['advocateId']!;
        final mode = state.uri.queryParameters['mode'] ?? 'chat';
        return BookingScreen(
          advocateId: advocateId,
          advocateName: 'Advocate',
          initialMode: mode,
        );
      },
    ),
    GoRoute(
      path: '/consultations',
      builder: (context, state) => const MyConsultationsScreen(),
    ),
    GoRoute(
      path: '/workspace',
      builder: (context, state) => const WorkspaceScreen(),
    ),
    GoRoute(
      path: '/matter/:matterId',
      builder: (context, state) {
        final matterId = state.pathParameters['matterId']!;
        return MatterDetailScreen(matterId: matterId);
      },
    ),
    GoRoute(
      path: '/anonymous',
      builder: (context, state) => const AnonymousChatScreen(),
    ),
    GoRoute(
      path: '/advocate/dashboard',
      builder: (context, state) => const AdvocateDashboardScreen(),
    ),
    GoRoute(
      path: '/advocate/profile',
      builder: (context, state) => const AdvocateProfileScreen(),
    ),
    GoRoute(
      path: '/advocate/wallet',
      builder: (context, state) => const AdvocateWalletScreen(),
    ),
    GoRoute(
      path: '/lawyer-application',
      builder: (context, state) => const LawyerApplicationScreen(),
    ),
    GoRoute(
      path: '/privacy',
      builder: (context, state) => const PrivacyCenterScreen(),
    ),
    GoRoute(
      path: '/admin/applications',
      redirect: _adminGuard,
      builder: (context, state) => const AdminApplicationsScreen(),
    ),
    GoRoute(
      path: '/access-denied',
      builder: (context, state) => const AccessDeniedScreen(),
    ),
  ],
  redirect: (context, state) {
    final authProvider = context.read<AuthProvider>();
    final isAuthenticated = authProvider.isAuthenticated;
    final currentPath = state.uri.path;

    // Post-login destination is role-specific. The admin claim is layered on
    // top of the role, so a reviewer account still lands on its own role home
    // and reaches the queue through the gated "Reviewer tools" entry.
    if (isAuthenticated &&
        (currentPath == '/login' ||
            currentPath == '/register' ||
            currentPath == '/')) {
      if (authProvider.userRole == 'advocate') {
        return '/advocate/dashboard';
      }
      return '/home';
    }

    // Public routes that don't require authentication
    final publicRoutes = ['/login', '/register', '/anonymous', '/lawyer-application'];

    if (publicRoutes.contains(currentPath)) {
      return null;
    }

    // If not authenticated and trying to access protected route, redirect to login
    if (!isAuthenticated && currentPath != '/') {
      return '/login';
    }

    // Every /admin* path needs the Firebase `admin` claim - the same condition
    // the backend and the Firestore rules enforce. A non-admin gets an explicit
    // refusal screen rather than landing in the review queue.
    if (currentPath.startsWith('/admin') && !authProvider.isAdmin) {
      return '/access-denied';
    }

    return null;
  },
);
