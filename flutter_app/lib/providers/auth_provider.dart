import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../core/constants.dart';
import '../models/user_profile.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

class AuthProvider with ChangeNotifier {
  final AuthService _authService = AuthService();
  // Built the way the screens build it, so the application lookup below goes
  // through the same base URL and bearer-token handling (review item 1056).
  final ApiService _apiService = ApiService(AuthService());
  StreamSubscription<User?>? _authSubscription;

  UserProfile? _user;
  bool _isLoading = false;
  bool _isInitialized = false;
  bool _isAdmin = false;
  bool _needsRoleSelection = false;
  String? _error;

  /// The signed-in account's advocate application status, as the backend
  /// reports it. Null means the account has no application at all.
  String? _applicationStatus;
  bool _applicationStatusKnown = false;
  /// One lookup at a time: the splash, a sign-in and a submission can each ask
  /// within the same moment.
  Future<void>? _applicationLookup;

  UserProfile? get user => _user;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  /// True when the account carries the Firebase `admin` custom claim, which is
  /// the same check the backend and the Firestore rules enforce.
  bool get isAdmin => _isAdmin;
  String get userRole => _user?.role ?? 'client';

  /// True once the Firestore profile - and therefore the role - has been read.
  /// Route guards must wait for this: during cold-start hydration the role is
  /// unknown, and treating an unknown role as `client` is what dropped an
  /// advocate into the client home.
  bool get isRoleKnown => _user != null && _user!.role.trim().isNotEmpty;

  /// The role the route guards act on. False while the role is unknown, so an
  /// unhydrated session is never redirected.
  bool get isAdvocate => isRoleKnown && _user!.role == 'advocate';

  /// The account is enrolled: this is the role the backend grants only once an
  /// application is approved, so it is the single source of advocate access.
  bool get hasAdvocateAccess => _user?.role == 'advocate';

  /// The signed-in account's advocate application status - 'pending', 'active',
  /// 'rejected' or 'suspended' - or null when no application is on file.
  ///
  /// Review item 1056: this is deliberately separate from `role`. `role` stays
  /// `client` until a reviewer approves the application, which is exactly why
  /// the app showed an applicant the client experience and called them a client.
  String? get applicationStatus => _applicationStatus;

  /// True once the application lookup has produced a verdict. False means "not
  /// checked yet", which is not the same as "no application", so a screen can
  /// wait instead of stating something it does not know.
  bool get isApplicationStatusKnown => _applicationStatusKnown;

  /// True while the account is an advocate applicant: an application exists, it
  /// is not approved, and the role has not become `advocate`. This is what keeps
  /// a pending applicant out of the client experience and off the client role
  /// label (review items 1056 and 1046).
  bool get isApplicant =>
      _applicationStatus != null &&
      _applicationStatus != 'active' &&
      !hasAdvocateAccess;

  /// True when a social sign-in just created the profile, so the person has
  /// never said how they will use Nyaygen. In memory only: the Firestore
  /// profile's existence is the durable marker, so a restart already counts as
  /// answered and a returning account is never asked again.
  bool get needsRoleSelection => _needsRoleSelection;

  /// Initialize auth state - checks if user is already logged in via Firebase
  void initAuth() {
    _authSubscription = _authService.authStateChanges.listen((user) async {
      if (user != null) {
        final profile = await _authService.getUserProfile();
        // Only update if we got a profile, or if we don't already have one.
        // This prevents overwriting a valid user set by signIn() when the
        // Firestore profile fetch temporarily fails or returns null.
        if (profile != null || _user == null) {
          _user = profile;
        }
        _isAdmin = await _authService.isAdmin();
        // Review item 1056: an advocate application is backend-owned and is not
        // part of the profile, so it is read alongside the profile. The lookup
        // never throws out; if it fails, the role branches still decide.
        await refreshApplicationStatus();
      } else {
        _user = null;
        _isAdmin = false;
        _applicationStatus = null;
        _applicationStatusKnown = false;
      }
      _isInitialized = true;
      notifyListeners();
    });
  }

  /// Reads the signed-in account's advocate application from the backend
  /// (review item 1056). Best-effort by contract: it never throws out and never
  /// blocks a sign-in, because the application is supplementary to the profile.
  Future<void> refreshApplicationStatus() {
    final inFlight = _applicationLookup;
    if (inFlight != null) return inFlight;
    final lookup = _loadApplicationStatus();
    _applicationLookup = lookup;
    return lookup.whenComplete(() {
      if (identical(_applicationLookup, lookup)) _applicationLookup = null;
    });
  }

  Future<void> _loadApplicationStatus() async {
    final signedIn = _authService.currentUser;
    if (signedIn == null) {
      // Signed out: there is no application to report, and "unknown" is true.
      _applicationStatus = null;
      _applicationStatusKnown = false;
      return;
    }
    try {
      // 404 maps to null inside the service, so "no application" and "pending"
      // stay distinguishable from one call.
      final application = await _apiService.getMyApplication();
      // The session can end while the lookup is in flight, and the answer would
      // then describe an account that is no longer signed in.
      if (_authService.currentUser?.uid != signedIn.uid) return;
      final status = application?.status;
      final changed = status != _applicationStatus || !_applicationStatusKnown;
      _applicationStatus = status;
      _applicationStatusKnown = true;
      if (changed) notifyListeners();
    } catch (_) {
      // Offline, or the endpoint is not deployed yet: keep the previous value
      // rather than claiming this account has never applied.
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final profile = await _authService.signUp(
        email: email,
        password: password,
        name: name,
      );
      if (profile != null) {
        _user = profile;
      } else {
        _user = await _authService.getUserProfile();
      }
      // Email sign-up never needs the role question: the role comes from the
      // profile, and the advocate path goes through the enrolment form.
      _needsRoleSelection = false;
      // Review item 1056: a brand-new account has no application yet, and a
      // returning one may have; either way the answer is known before the first
      // frame after sign-up.
      await refreshApplicationStatus();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final profile = await _authService.signIn(
        email: email,
        password: password,
      );
      if (profile != null) {
        _user = profile;
      } else {
        // Firebase Auth succeeded but no Firestore profile found.
        // Retry fetching the profile (auth listener may have loaded it).
        _user = await _authService.getUserProfile();
      }
      _needsRoleSelection = false;
      _isAdmin = await _authService.isAdmin();
      // Review item 1056: without this the first frame after sign-in shows the
      // client experience to an account whose application is still under review.
      await refreshApplicationStatus();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _authService.signInWithGoogle();
      if (result == null) {
        // Dismissing the Google sheet is a normal outcome, not a failure:
        // leave the session untouched and show no error.
        return;
      }
      _user = result.profile;
      // Review item 1038: an account whose profile did not exist until this
      // call has never chosen a role, so the caller shows the role question
      // before any dashboard. Nothing is written to `role`.
      _needsRoleSelection = result.isNewUser;
      _isAdmin = await _authService.isAdmin();
      // Review item 1056: a social sign-in is a sign-in like any other, so the
      // application state is loaded here too.
      await refreshApplicationStatus();
    } catch (e) {
      _error = _googleErrorMessage(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Marks the first-time social sign-in as answered, so the role question is
  /// shown exactly once.
  void completeRoleSelection() {
    if (!_needsRoleSelection) return;
    _needsRoleSelection = false;
    notifyListeners();
  }

  /// Google Sign-In and Firebase exceptions carry developer-facing text;
  /// reduce them to one sentence that is safe to show in a snackbar.
  String _googleErrorMessage(Object error) {
    if (error is GoogleSignInException) {
      final description = error.description?.trim();
      if (description != null && description.isNotEmpty) {
        return 'Google sign-in failed: $description';
      }
      return 'Google sign-in failed. Please try again.';
    }
    if (error is StateError) {
      return 'Google sign-in did not complete. Please try again.';
    }
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'account-exists-with-different-credential':
          return 'That email is already registered with a password. '
              'Sign in with email and password instead.';
        case 'network-request-failed':
          return 'Network error. Check your connection and try again.';
        case 'user-disabled':
          return 'This account has been disabled. Please contact support.';
        case 'operation-not-allowed':
          return 'Google sign-in is not enabled for this app.';
        default:
          final message = error.message?.trim();
          if (message != null && message.isNotEmpty) {
            return 'Sign-in failed: $message';
          }
      }
    }
    return 'Could not sign in with Google. Please try again.';
  }

  /// Saves the editable profile fields and refreshes the cached user, so the
  /// profile screen shows the new name without a re-login.
  ///
  /// A phone number is claimed through the backend before anything is written
  /// (review item 1044): only the server can see whether the number is already
  /// linked to another account, so its verdict decides the save.
  Future<bool> updateProfile({String? name, String? phone}) async {
    _error = null;
    try {
      final normalizedPhone =
          phone == null ? null : AppConstants.normalizePhone(phone);
      if (normalizedPhone != null && normalizedPhone.isNotEmpty) {
        final claim = await _authService.claimPhone(normalizedPhone);
        if (claim.isRejected) {
          _error = claim.message ??
              'That phone number is already linked to another account.';
          notifyListeners();
          return false;
        }
      }
      final updated = await _authService.updateProfile(
        name: name,
        phone: normalizedPhone,
      );
      if (updated == null) return false;
      _user = updated;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> signOut() async {
    try {
      await _authService.signOut();
    } catch (_) {
      // Fall through: the local session must clear even if a remote sign-out
      // failed, otherwise the user is stuck on the signed-in screens.
    }
    _user = null;
    _isAdmin = false;
    _needsRoleSelection = false;
    // Review item 1056: the application belongs to the session that just ended;
    // the next sign-in reads its own.
    _applicationStatus = null;
    _applicationStatusKnown = false;
    _applicationLookup = null;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
