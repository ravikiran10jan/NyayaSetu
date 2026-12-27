import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nyaygen/main.dart' as app;

import 'qa_support.dart';

/// Captures the App Store screenshots from the running app.
///
/// The screenshots already on the listing were taken under the old name, so the
/// home screen showed "NyayaSetu" while the listing says Nyaygen - the one thing
/// a reviewer reads next to the binary. These are shot from build 21 on a 6.9"
/// device, which is 1320x2868, the size App Store Connect wants for
/// APP_IPHONE_69.
void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> shot(String name) async {
    await binding.takeScreenshot(name);
    // ignore: avoid_print
    print('SHOT taken $name');
  }

  testWidgets('capture store screenshots', (WidgetTester tester) async {
    app.main();
    await tester.pump();
    await resetSession(tester);
    await signIn(tester);

    // The keyboard must not be up for any of these.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 600));

    // 1. Home.
    await pumpUntil(tester, find.text('Get Legal Help Today'),
        what: 'the home hero');
    await tester.pump(const Duration(milliseconds: 900));
    await shot('01_home');

    // 2. Advocates - the directory's honest empty state, with the onboarding
    // entry point the review notes point at.
    await tester.tap(find.text('Advocates').last);
    await tester.pump(const Duration(milliseconds: 900));
    await pumpUntil(tester, find.text('Advocates are being onboarded'),
        what: 'the advocate directory empty state');
    await tester.pump(const Duration(milliseconds: 500));
    await shot('02_advocates');

    // 3. The advocate application form.
    await tester.tap(find.text('Apply to join as an advocate'));
    await tester.pump(const Duration(milliseconds: 900));
    await pumpUntil(tester, find.text('Lawyer Application'),
        what: 'the advocate application form');
    await tester.pump(const Duration(milliseconds: 700));
    await shot('03_advocate_application');

    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 700));

    // 4. Workspace, where a matter is recorded.
    await tester.tap(find.text('Workspace').last);
    await tester.pump(const Duration(milliseconds: 900));
    await pumpUntil(tester, find.text('My Matters'), what: 'the workspace');
    await tester.pump(const Duration(milliseconds: 500));
    await shot('04_workspace');

    // 5. Profile, which is where reviewer tools and the application row sit.
    final Finder profileIcon = find.byIcon(Icons.account_circle_outlined);
    if (profileIcon.evaluate().isNotEmpty) {
      await tester.tap(profileIcon.last);
    } else {
      await tester.tap(find.byIcon(Icons.account_circle).last);
    }
    await tester.pump(const Duration(milliseconds: 900));
    await pumpUntil(tester, find.text('My Profile'), what: 'the profile screen');
    await tester.pump(const Duration(milliseconds: 500));
    await shot('05_profile');
  });
}
