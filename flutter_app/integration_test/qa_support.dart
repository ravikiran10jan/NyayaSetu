import 'package:firebase_auth/firebase_auth.dart' as firebase;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Accounts the gate drives.
///
/// The password is read from the environment rather than the source so it is
/// never published: run the suite with `--dart-define=DEMO_PASSWORD=...`. The
/// email is not a secret.
const String kDemoEmail = String.fromEnvironment(
  'DEMO_EMAIL',
  defaultValue: 'demo@nyayasetu.com',
);
const String kDemoPassword = String.fromEnvironment('DEMO_PASSWORD');

/// Pumps the real app until [finder] matches.
///
/// `pumpAndSettle` returns as soon as no frame is scheduled, which on a device
/// is long before a network round trip finishes. Every wait in this suite is
/// therefore a bounded poll with real time passing between frames.
Future<void> pumpUntil(
  WidgetTester tester,
  Finder finder, {
  required String what,
  Duration timeout = const Duration(seconds: 45),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
  fail('timed out after ${timeout.inSeconds}s waiting for $what');
}

/// Pumps until [finder] disappears, used to wait a spinner out.
Future<void> pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  required String what,
  Duration timeout = const Duration(seconds: 45),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isEmpty) {
      return;
    }
  }
  fail('timed out after ${timeout.inSeconds}s waiting for $what to clear');
}

/// Clears any restored session before the gate signs in.
///
/// Needed because a restored session and a fresh sign-in do not land on the same
/// screen: the splash sends an account carrying the reviewer claim to the review
/// queue, while the login form sends it to the client home. A tester opening the
/// app fresh always sees the second, so the gate reproduces that rather than
/// depending on whatever the previous run left behind.
Future<void> resetSession(WidgetTester tester) async {
  // The splash hydrates the profile before anything routes, and signing out
  // underneath that read makes Firestore answer permission-denied, so the app is
  // given time to settle on *some* screen first.
  final Finder login = find.byKey(const Key('login_email'));
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 60));
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (login.evaluate().isNotEmpty ||
        find.text('Advocates').evaluate().isNotEmpty ||
        find.text('Advocate Applications').evaluate().isNotEmpty ||
        find.text('Home').evaluate().isNotEmpty) {
      break;
    }
  }

  if (firebase.FirebaseAuth.instance.currentUser != null) {
    await firebase.FirebaseAuth.instance.signOut();
    await tester.pump(const Duration(milliseconds: 600));
  }
  await pumpUntil(tester, login, what: 'the login form after signing out');
}

/// Signs in through the real login form, which is what a tester does.
///
/// Firebase restores a session across launches, so a second run usually opens
/// straight into the client shell. Waiting blindly for the login form therefore
/// fails on every run after the first, which is a fault in this harness and not
/// in the app: either state means "ready", so both are waited for together.
Future<void> signIn(
  WidgetTester tester, {
  String email = kDemoEmail,
  String password = kDemoPassword,
}) async {
  if (password.isEmpty) {
    fail('DEMO_PASSWORD is not set. Re-run with '
        '--dart-define=DEMO_PASSWORD=<demo account password>.');
  }
  final Finder emailField = find.byKey(const Key('login_email'));
  final Finder shell = find.text('Advocates');

  final DateTime deadline = DateTime.now().add(const Duration(seconds: 60));
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (emailField.evaluate().isNotEmpty || shell.evaluate().isNotEmpty) {
      break;
    }
  }

  if (emailField.evaluate().isNotEmpty) {
    await tester.enterText(emailField, email);
    await tester.enterText(find.byKey(const Key('login_password')), password);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Login'));
  }

  // The client shell is the first thing that proves the session is real: the
  // tab labels only render once auth state is known, not while the app guesses.
  await pumpUntil(tester, shell, what: 'the client shell after sign-in');
}

/// Reads every widget's text, for asserting that an error is absent.
List<String> visibleTexts(WidgetTester tester) {
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((Text t) => t.data ?? '')
      .where((String s) => s.isNotEmpty)
      .toList();
}

/// Fails with the full visible text when [expected] is absent. A bare "finder
/// not found" hides what the screen actually said, which is the one thing worth
/// knowing when a flow dead-ends.
void expectText(WidgetTester tester, String expected, {String? because}) {
  final List<String> texts = visibleTexts(tester);
  if (texts.any((String s) => s.contains(expected))) {
    return;
  }
  fail('expected to see "$expected"${because == null ? '' : ' ($because)'}. '
      'Screen showed: ${texts.join(' | ')}');
}
