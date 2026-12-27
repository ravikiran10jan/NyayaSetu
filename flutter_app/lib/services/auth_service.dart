import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../models/user_profile.dart';

/// What a social sign-in produced. [isNewUser] is true only when this call had
/// to create the Firestore profile, which is the app's marker for "this account
/// has never said how it will use Nyaygen" (review item 1038).
class SocialSignInResult {
  const SocialSignInResult({required this.profile, required this.isNewUser});

  final UserProfile profile;
  final bool isNewUser;
}

/// What happened when the app asked the backend to link a phone number.
enum ClaimPhoneOutcome {
  /// The number is now linked to this account.
  claimed,

  /// The backend refused: the number belongs to another account, or it
  /// rejected the value outright. [ClaimPhoneResult.message] carries its text.
  rejected,

  /// No verdict - the endpoint is not deployed yet, the device is offline, or
  /// the call failed. The caller keeps the legacy Firestore-only save.
  unavailable,
}

class ClaimPhoneResult {
  const ClaimPhoneResult({required this.outcome, this.message});

  final ClaimPhoneOutcome outcome;
  final String? message;

  bool get isRejected => outcome == ClaimPhoneOutcome.rejected;
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // google_sign_in 7 exposes a singleton: initialize() must be awaited once
  // before authenticate() or signOut(), and an uninitialized instance throws
  // on iOS instead of reporting a Dart error.
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  bool _googleInitialized = false;
  Future<void>? _googleInitFuture;

  // iOS OAuth client ID (CLIENT_ID in ios/Runner/GoogleService-Info.plist).
  // That plist sits in ios/Runner but is not a member of the Xcode Runner
  // target, so it is not copied into the app bundle, and Info.plist has no
  // GIDClientID key; google_sign_in_ios would therefore have no client ID at
  // runtime. The plugin documents passing it to initialize() as the supported
  // alternative to Info.plist configuration. Its reversed form is already the
  // registered CFBundleURLScheme for this app.
  static const String _googleIosClientId =
      '547102415125-aiid806enm94r5dcmuf96rc8g6c5hk2l.apps.googleusercontent.com';

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  /// Creates the account and its profile. The role is always 'client'; advocate
  /// access is granted by the backend only once an application is approved, so
  /// it cannot be self-selected at sign-up.
  Future<UserProfile?> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user != null) {
        UserProfile profile = UserProfile(
          uid: credential.user!.uid,
          name: name,
          email: email,
        );

        await _firestore.collection('users').doc(credential.user!.uid).set(profile.toJson());

        return profile;
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  Future<UserProfile?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user != null) {
        DocumentSnapshot doc = await _firestore.collection('users').doc(credential.user!.uid).get();

        if (doc.exists) {
          return UserProfile.fromJson(doc.data() as Map<String, dynamic>);
        }
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  /// google_sign_in 7 requires exactly one awaited initialize() before any
  /// other call. Caching the in-flight future keeps a double tap from
  /// starting a second initialization.
  Future<void> _ensureGoogleInitialized() async {
    if (_googleInitialized) return;
    final Future<void> initialization = _googleInitFuture ??=
        _googleSignIn.initialize(clientId: _googleIosClientId);
    try {
      await initialization;
      _googleInitialized = true;
    } catch (_) {
      // Let a later attempt retry if initialization itself failed.
      _googleInitFuture = null;
      rethrow;
    }
  }

  /// Signs in with Google and reports whether the profile had to be created.
  /// A new profile is always created with the client role: `role` is
  /// backend-owned and is granted only after an application is approved, so the
  /// caller asks the person how they will use Nyaygen without writing a role.
  /// Returns null when the user dismisses the Google sheet, which is a normal
  /// outcome rather than an error.
  Future<SocialSignInResult?> signInWithGoogle() async {
    await _ensureGoogleInitialized();

    final GoogleSignInAccount googleUser;
    try {
      googleUser = await _googleSignIn.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null; // User cancelled the sign-in
      }
      rethrow;
    }

    final String? idToken = googleUser.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Google sign-in did not return an ID token.');
    }

    final OAuthCredential credential =
        GoogleAuthProvider.credential(idToken: idToken);

    UserCredential userCredential = await _auth.signInWithCredential(credential);

    if (userCredential.user != null) {
      // Whether the profile document already existed is the only "first time"
      // signal available to the client: the Firestore rules freeze `role` and
      // `isVerified`, so no extra flag has to be written to tell a returning
      // account from a new one.
      DocumentSnapshot doc = await _firestore.collection('users').doc(userCredential.user!.uid).get();

      if (doc.exists) {
        return SocialSignInResult(
          profile: UserProfile.fromJson(doc.data() as Map<String, dynamic>),
          isNewUser: false,
        );
      } else {
        // Create a new user profile for Google Sign-In users (default role: client)
        UserProfile profile = UserProfile(
          uid: userCredential.user!.uid,
          name: userCredential.user!.displayName ?? googleUser.displayName ?? 'User',
          email: userCredential.user!.email ?? googleUser.email,
          role: 'client',
        );
        await _firestore.collection('users').doc(userCredential.user!.uid).set(profile.toJson());
        return SocialSignInResult(profile: profile, isNewUser: true);
      }
    }
    return null;
  }

  Future<void> signOut() async {
    // Only touch the Google SDK when initialize() actually ran; v7 must not
    // be used before initialize(). The instance stays initialized after a
    // logout (that is a once-per-process requirement), so the next Google
    // sign-in starts a fresh authenticate() rather than tripping over stale
    // state.
    if (_googleInitialized) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {
        // Never let a Google-side failure keep the Firebase session alive.
      }
    }
    await _auth.signOut();
  }

  /// Whether the signed-in account carries the Firebase `admin` custom claim.
  /// Forces a token refresh so a freshly granted claim is picked up immediately.
  Future<bool> isAdmin() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      final result = await user.getIdTokenResult(true);
      return result.claims?['admin'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> getIdToken() async {
    User? user = _auth.currentUser;
    if (user != null) {
      return await user.getIdToken();
    }
    return null;
  }

  /// Updates the parts of the profile the owner is allowed to change. `role`
  /// and `isVerified` are backend-owned: the Firestore rules reject any update
  /// that touches them, so they are deliberately left out here.
  Future<UserProfile?> updateProfile({String? name, String? phone}) async {
    final user = _auth.currentUser;
    if (user == null) return null;

    final updates = <String, dynamic>{};
    if (name != null && name.isNotEmpty) updates['name'] = name;
    if (phone != null) updates['phone'] = phone;
    if (updates.isEmpty) return getUserProfile();

    await _firestore.collection('users').doc(user.uid).update(updates);
    if (updates.containsKey('name')) {
      await user.updateDisplayName(updates['name'] as String);
    }
    return getUserProfile();
  }

  /// Registers [phone] against the signed-in account through the backend, which
  /// is the only party that can see every account and therefore the only one
  /// that can tell whether the number is already linked elsewhere.
  ///
  /// A verdict of [ClaimPhoneOutcome.rejected] carries the server's own message
  /// so the caller can show it verbatim; [ClaimPhoneOutcome.unavailable] means
  /// the check could not run at all.
  Future<ClaimPhoneResult> claimPhone(String phone) async {
    final User? user = _auth.currentUser;
    if (user == null) {
      return const ClaimPhoneResult(
        outcome: ClaimPhoneOutcome.unavailable,
        message: 'Sign in again to save your phone number.',
      );
    }

    final Uri url = Uri.parse('${AppConstants.apiBaseUrl}/users/claim-phone');
    final http.Response response;
    try {
      response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${await user.getIdToken()}',
        },
        body: json.encode({'phone': phone}),
      ).timeout(const Duration(seconds: 15));
    } catch (_) {
      // Offline or timed out: the uniqueness check never ran.
      return const ClaimPhoneResult(
        outcome: ClaimPhoneOutcome.unavailable,
        message: 'Could not check your phone number. Check your connection.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return const ClaimPhoneResult(outcome: ClaimPhoneOutcome.claimed);
    }

    // 409 is the documented "already linked to a different account" answer;
    // 400 and 422 mean the server rejected the number itself.
    if (response.statusCode == 409 ||
        response.statusCode == 400 ||
        response.statusCode == 422) {
      return ClaimPhoneResult(
        outcome: ClaimPhoneOutcome.rejected,
        message: _serverMessage(response) ??
            'That phone number is already linked to another account.',
      );
    }

    // 404 while the endpoint is still being rolled out, or a 5xx: no verdict.
    return const ClaimPhoneResult(
      outcome: ClaimPhoneOutcome.unavailable,
      message: 'The phone number could not be verified with our server.',
    );
  }

  /// Backend errors carry a {success, message} envelope; that text is the useful
  /// part for a person who has to fix something.
  String? _serverMessage(http.Response response) {
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message'];
        if (message is String && message.trim().isNotEmpty) return message;
      }
    } catch (_) {
      // Non-JSON body (an HTML error page): nothing to surface.
    }
    return null;
  }

  Future<UserProfile?> getUserProfile() async {
    User? user = _auth.currentUser;
    if (user != null) {
      DocumentSnapshot doc = await _firestore.collection('users').doc(user.uid).get();
      if (doc.exists) {
        return UserProfile.fromJson(doc.data() as Map<String, dynamic>);
      }
    }
    return null;
  }
}
