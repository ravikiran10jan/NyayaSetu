import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nyaygen/main.dart' as app;

import 'qa_support.dart';

/// Proves the gate can drive the real app against the live backend.
///
/// Everything this suite claims in future depends on these five steps working,
/// so they are asserted first and on their own.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the gate can sign in, reach the shell and load the wallet',
      (WidgetTester tester) async {
    app.main();
    await tester.pump();

    await signIn(tester);
    expectText(tester, 'Advocates', because: 'the client shell rendered');

    // Home is a scroll view; the payments card is far enough down that a drag is
    // needed on a small device.
    final Finder card = find.text('Consultation payments');
    if (card.evaluate().isEmpty) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 400));
    }
    await pumpUntil(tester, card, what: 'the consultation payments card');

    await tester.tap(card.first);
    await tester.pump(const Duration(milliseconds: 400));

    // 'How payments work here' only renders from a loaded wallet, so this is a
    // live round trip to the deployed backend, not a cached paint.
    await pumpUntil(tester, find.text('How payments work here'),
        what: 'the wallet to load from the backend');
  });
}
