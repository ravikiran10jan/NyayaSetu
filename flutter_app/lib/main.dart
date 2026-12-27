import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/advocates_provider.dart';
import 'providers/bookings_provider.dart';
import 'providers/matters_provider.dart';
import 'core/theme.dart';
import 'screens/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/client/home_screen.dart';
import 'screens/client/advocates_screen.dart';
import 'screens/client/booking_screen.dart';
import 'screens/client/my_consultations_screen.dart';
import 'screens/client/workspace_screen.dart';
import 'screens/client/matter_detail_screen.dart';
import 'screens/anonymous/anonymous_chat_screen.dart';
import 'screens/advocate/advocate_dashboard_screen.dart';
import 'screens/advocate/advocate_consultations_screen.dart';
import 'screens/advocate/wallet_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/advocate/my_application_screen.dart';
import 'screens/lawyer_application_screen.dart';
import 'screens/privacy_center_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/admin/admin_applications_screen.dart';
import 'screens/admin/access_denied_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..initAuth()),
        ChangeNotifierProvider(create: (_) => AdvocatesProvider()),
        ChangeNotifierProvider(create: (_) => BookingsProvider()),
        ChangeNotifierProvider(create: (_) => MattersProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

/// Paths that only make sense in the client experience. An advocate has no
/// directory, booking flow or client bottom bar, so these are refused for that
/// role (review item 1045).
const List<String> _clientOnlyPaths = [
  '/home',
  '/advocates',
  '/booking/',
  '/consultations',
  '/workspace',
  '/matter/',
  '/anonymous',
];

/// Everything under /advocate/ is advocate-only; a client who follows such a
/// link belongs on the client home.
const String _advocateOnlyPrefix = '/advocate/';

bool _isClientOnlyPath(String path) {
  for (final entry in _clientOnlyPaths) {
    // Entries ending in a slash are prefixes (/booking/<id>); the rest are exact
    // paths, so /home does not also swallow a future /homework.
    if (entry.endsWith('/') ? path.startsWith(entry) : path == entry) {
      return true;
    }
  }
  return false;
}

bool _isAdvocateOnlyPath(String path) => path.startsWith(_advocateOnlyPrefix);

GoRouter _createRouter(AuthProvider authProvider) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: authProvider,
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
      // Shown once, after a first-time social sign-in (review item 1038).
      GoRoute(
        path: '/role-selection',
        builder: (context, state) => const RoleSelectionScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/advocates',
        builder: (context, state) => AdvocatesScreen(
          // A Home practice-area card carries the chosen area into the list.
          initialPracticeArea: state.uri.queryParameters['area'],
        ),
      ),
      GoRoute(
        path: '/booking/:advocateId',
        builder: (context, state) {
          final advocateId = state.pathParameters['advocateId']!;
          final mode = state.uri.queryParameters['mode'] ?? 'chat';
          final advocateName = state.uri.queryParameters['name'] ?? 'Advocate';
          return BookingScreen(
            advocateId: advocateId,
            advocateName: advocateName,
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
      // Review item 1049: the Consultations tab of the advocate shell. The
      // screen pushes each consultation itself, so one booking does not need
      // its own route.
      GoRoute(
        path: '/advocate/consultations',
        builder: (context, state) => const AdvocateConsultationsScreen(),
      ),
      GoRoute(
        path: '/advocate/wallet',
        builder: (context, state) => const AdvocateWalletScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      // Kept so the advocate dashboard's existing link keeps working.
      GoRoute(
        path: '/advocate/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/my-application',
        builder: (context, state) => const MyApplicationScreen(),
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
        redirect: (context, state) =>
            context.read<AuthProvider>().isAdmin ? null : '/access-denied',
        builder: (context, state) => const AdminApplicationsScreen(),
      ),
      GoRoute(
        path: '/access-denied',
        builder: (context, state) => const AccessDeniedScreen(),
      ),
    ],
    redirect: (context, state) {
      final authProvider = context.read<AuthProvider>();
      final currentPath = state.uri.path;

      // Splash is the one place that decides where a session belongs, and it
      // waits for the profile before choosing. Redirecting / from here fired
      // before the role was known and is what dropped an advocate into the
      // client home on a cold start.
      if (currentPath == '/') {
        return null;
      }

      final isAuthenticated = authProvider.isAuthenticated;
      // The role arrives with the Firestore profile. Until it does, every role
      // rule below stays hands-off: during hydration an unknown role must not
      // be read as "client".
      final isRoleKnown = authProvider.isRoleKnown;
      final isAdvocate = authProvider.isAdvocate;
      // An application that is not approved yet leaves `role` at `client`. That
      // is deliberate - the role is backend-owned - so the application, not the
      // role, decides which surface this person may open (review item 1056).
      final isApplicant = authProvider.isApplicant;

      if (isAuthenticated && isRoleKnown) {
        // Review item 1056: the person who just registered as an advocate was
        // handed the client experience, because their role is still `client`
        // until a reviewer approves the application. They go to the pending
        // application instead, and no client-only screen is opened meanwhile.
        if (isApplicant && _isClientOnlyPath(currentPath)) {
          return '/my-application';
        }
        // Review item 1045: features and navigation are segregated by role, not
        // by which link was followed. Each branch lands on a surface the same
        // role is allowed to open, so neither can loop.
        if (isAdvocate && _isClientOnlyPath(currentPath)) {
          return '/advocate/dashboard';
        }
        if (!isAdvocate && !isApplicant && _isAdvocateOnlyPath(currentPath)) {
          return '/home';
        }
        // /lawyer-application deliberately stays open to both roles (review
        // item 1045). Review item 1046 is enforced where the call to action
        // lives instead: no screen offers an enrolled advocate an invitation to
        // apply, and the backend refuses a duplicate application.
      }

      if (currentPath == '/role-selection') {
        if (!isAuthenticated) return '/login';
        // Asked exactly once: once answered, or on any later sign-in, the
        // person goes straight to the workspace their role owns.
        if (authProvider.needsRoleSelection || !isRoleKnown) return null;
        // Review item 1056: applying for advocate enrolment is itself an
        // answer, so the pending application owns the landing surface.
        if (isApplicant) return '/my-application';
        return isAdvocate ? '/advocate/dashboard' : '/home';
      }

      // Public routes that don't require authentication
      final publicRoutes = ['/login', '/register', '/anonymous', '/lawyer-application'];

      if (publicRoutes.contains(currentPath)) {
        return null;
      }

      // If not authenticated and trying to access protected route, redirect to login
      if (!isAuthenticated) {
        return '/login';
      }

      // Review surfaces are gated on the Firebase `admin` custom claim, which is
      // the same condition the backend and the Firestore rules enforce. The claim
      // is not a role: an admin who is a client keeps the client home and opens
      // the queue explicitly.
      if (currentPath.startsWith('/admin') && !authProvider.isAdmin) {
        return '/access-denied';
      }

      return null;
    },
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    // Built once. Rebuilding the router on every auth notification reset the
    // navigator mid-hydration, which is how a session could land on the wrong
    // surface; refreshListenable already re-runs the redirect on auth changes.
    _router = _createRouter(context.read<AuthProvider>());
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Nyaygen',
      theme: AppTheme.lightTheme,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
