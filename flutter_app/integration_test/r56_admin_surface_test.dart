import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nyaygen/main.dart' as app;

import 'qa_support.dart';

/// Every moderation affordance the review credentials must not be able to reach.
///
/// These are the exact strings that caused the Guideline 5.6 rejection on builds
/// 21 and 22. The custom claim behind them is cleared and the home card is
/// deleted, so this gate asserts the surface is unreachable from the two screens
/// a reviewer walks: Home and Profile.
const List<String> kReviewerSurfaces = <String>[
  'Advocate reviews',
  'Reviewer tools',
  'Reviewer access',
  'Advocate applications',
  'Approve or reject applications awaiting Bar Council checks.',
  'Review, approve or reject applications',
];

void expectNoReviewerSurface(WidgetTester tester, String where) {
  final List<String> texts = visibleTexts(tester);
  for (final String surface in kReviewerSurfaces) {
    if (texts.any((String t) => t.contains(surface))) {
      fail('$where exposed a reviewer surface: "$surface". '
          'Screen showed: ${texts.join(' | ')}');
    }
  }
}

/// Resolves the screen's vertical scroller.
///
/// Home scrolls with a `SingleChildScrollView` and Profile with a `ListView`, so
/// the type is resolved rather than assumed. Failing loudly matters here: a gate
/// that quietly skipped the scroll would silently check only the first paint.
Finder mainScroller() {
  for (final Finder candidate in <Finder>[
    find.byType(ListView),
    find.byType(SingleChildScrollView),
    find.byType(CustomScrollView),
  ]) {
    if (candidate.evaluate().isNotEmpty) {
      return candidate.first;
    }
  }
  fail('no scrollable found, so the below-the-fold region was never checked');
}

/// Drags a list to its end, asserting the absence at every stop.
///
/// Whether a surface lands below the first screenful depends on the device and
/// the copy above it, so the check walks the whole column rather than trusting a
/// single paint.
Future<void> expectNoReviewerSurfaceWhileScrolling(
  WidgetTester tester,
  String where,
) async {
  expectNoReviewerSurface(tester, '$where (top)');
  for (int i = 0; i < 6; i++) {
    await tester.drag(mainScroller(), const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 350));
    expectNoReviewerSurface(tester, '$where (after scroll ${i + 1})');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the review credentials reach no moderation surface',
      (WidgetTester tester) async {
    app.main();
    await tester.pump();

    // A restored session and a fresh sign-in route differently, so the gate
    // starts from a clean sign-out the way a tester opening the app does.
    await resetSession(tester);
    await signIn(tester);
    expectText(tester, 'Advocates', because: 'the client shell rendered');

    // ---- 1. Home: the "Advocate reviews" card build 22 mounted is gone. ----
    await tester.tap(find.byIcon(Icons.home).last);
    await tester.pump(const Duration(milliseconds: 600));
    await pumpUntil(tester, find.text('Get Legal Help Today'),
        what: 'the home hero');

    await expectNoReviewerSurfaceWhileScrolling(tester, 'Home');

    // The consumer page still renders in full: removing the card must not have
    // left a hole in the column or knocked the sections out of the tree.
    expectText(tester, 'Practice Areas');
    expectText(tester, 'How It Works');

    // ---- 2. Profile: no reviewer section, and the four promised rows. ----
    await tester.tap(find.byTooltip('Profile'));
    await tester.pump(const Duration(milliseconds: 800));
    await pumpUntil(tester, find.text('Account settings'),
        what: 'the profile screen');

    await expectNoReviewerSurfaceWhileScrolling(tester, 'Profile');

    // These are the rows the review notes tell Apple a reviewer will see. If the
    // notes and the build disagree, the gate fails before Apple notices.
    expectText(tester, 'Edit profile');
    expectText(tester, 'Privacy & data');
    expectText(tester, 'Log out');
  });
}
