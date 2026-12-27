import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nyaygen/main.dart' as app;
import 'package:nyaygen/widgets/advocate_card.dart';

import 'qa_support.dart';

/// Proves the advocate screen survives a REAL keyboard.
///
/// The Round 8 gate types with `enterText`, which goes through the test text
/// input channel; the platform keyboard never appears and `viewInsets` stays
/// at zero, so the gate cannot reach the state that overflowed:
///
///     A RenderFlex overflowed by 33 pixels on the bottom.
///     Column .../lib/screens/client/advocates_screen.dart:74:14
///     constraints: BoxConstraints(0.0<=w<=402.0, 0.0<=h<=421.0)
///
/// The fake input handler is unregistered before the field is tapped, so the
/// system keyboard comes up for real and the body genuinely shrinks. The
/// assertion is the substantive one - an advocate card must still be visible
/// above the keyboard - because "no exception was thrown" also passes when the
/// keyboard never opened at all.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('advocate list stays visible under a real keyboard',
      (WidgetTester tester) async {
    final List<String> renderErrors = <String>[];
    final FlutterExceptionHandler? previousOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      renderErrors.add(details.exceptionAsString());
      // ignore: avoid_print
      print('PROBE RENDER ERROR: ${details.exceptionAsString()}');
      for (final String line in details.toString().split('\n')) {
        if (line.contains('RenderFlex') ||
            line.contains('advocates_screen') ||
            line.contains('constraints:')) {
          // ignore: avoid_print
          print('PROBE RENDER | ${line.trim()}');
        }
      }
      previousOnError?.call(details);
    };

    app.main();
    await tester.pump();
    await resetSession(tester);
    await signIn(tester);

    await tester.tap(find.text('Advocates').last);
    await tester.pump(const Duration(milliseconds: 600));
    final Finder field = find.byKey(const Key('advocates_search'));
    await pumpUntil(tester, field, what: 'the advocates directory');

    Future<void> pumpFor(Duration total) async {
      final DateTime deadline = DateTime.now().add(total);
      while (DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    // Two independent readings. TestFlutterView reports what the engine sent,
    // in PHYSICAL pixels; MediaQuery carries the logical value the Scaffold
    // resizes against. They disagreed here (1005/0), so both are printed and
    // the physical one is converted before it is compared with a rect.
    double engineInsetsPhysical() => tester.view.viewInsets.bottom;
    double engineInsets() =>
        engineInsetsPhysical() / tester.view.devicePixelRatio;
    double mediaInsets() =>
        MediaQuery.of(tester.element(field)).viewInsets.bottom;

    final Finder firstCard = find.byType(AdvocateCard).first;
    await pumpUntil(tester, firstCard, what: 'the first advocate card');

    final Rect cardAtRest = tester.getRect(firstCard);
    final double fieldTopAtRest = tester.getTopLeft(field).dy;
    // ignore: avoid_print
    print('PROBE at rest: viewInsets=logical ${engineInsets()} / physical '
        '${engineInsetsPhysical()} / media ${mediaInsets()} '
        'fieldTop=${fieldTopAtRest.toStringAsFixed(1)} '
        'firstCard=${cardAtRest.top.toStringAsFixed(1)}..'
        '${cardAtRest.bottom.toStringAsFixed(1)} '
        'screenHeight=${tester.view.physicalSize.height / tester.view.devicePixelRatio}');

    // Hand text input back to the platform, otherwise the tap is swallowed by
    // the fake channel and no keyboard - no viewInsets - ever appears.
    tester.binding.testTextInput.unregister();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(field);
    await pumpFor(const Duration(milliseconds: 800));

    // The keyboard has to warm up on a cold simulator, so it is given a long
    // window and the state is reported either way.
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 60));
    while (DateTime.now().isBefore(deadline) &&
        engineInsets() <= 0 &&
        mediaInsets() <= 0) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    final double keyboard = engineInsets() > 0 ? engineInsets() : mediaInsets();
    final double screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    // ignore: avoid_print
    print('PROBE keyboard up: engineInsets=logical ${engineInsets()} '
        'physical ${engineInsetsPhysical()} mediaInsets=${mediaInsets()} '
        'devicePixelRatio=${tester.view.devicePixelRatio} '
        'screenHeight=$screenHeight');

    final double fieldTop = tester.getTopLeft(field).dy;
    // ignore: avoid_print
    print('PROBE search field top went '
        '${fieldTopAtRest} -> ${fieldTop.toStringAsFixed(1)}');

    // The results area is the thing that collapsed to zero height. A card that
    // is still laid out and still on screen above the keyboard proves it did
    // not.
    final Iterable<Element> cards = find.byType(AdvocateCard).evaluate();
    final double listTop = cards.isEmpty
        ? -1
        : tester.getRect(find.byType(AdvocateCard).first).top;
    final List<Rect> cardRects = find
        .byType(AdvocateCard)
        .evaluate()
        .map((Element e) => tester.getRect(find.byWidget(e.widget)))
        .toList();
    final double visibleTop = keyboard > 0 ? screenHeight - keyboard : screenHeight;
    final List<Rect> onScreen = cardRects
        .where((Rect r) => r.top >= 0 && r.top < visibleTop && r.height > 0)
        .toList();
    // ignore: avoid_print
    print('PROBE cards built=${cards.length} '
        'firstCardTop=${listTop.toStringAsFixed(1)} '
        'fullyOrPartlyAboveKeyboard=${onScreen.length} '
        'keyboardTop=$visibleTop');
    for (final Rect r in cardRects.take(3)) {
      // ignore: avoid_print
      print('PROBE card rect: top=${r.top.toStringAsFixed(1)} '
          'bottom=${r.bottom.toStringAsFixed(1)} height=${r.height.toStringAsFixed(1)}');
    }

    final List<String> texts = visibleTexts(tester);
    // ignore: avoid_print
    print('PROBE screen shows: ${texts.take(12).join(" | ")}');
    // ignore: avoid_print
    print('PROBE render errors recorded: ${renderErrors.length}');

    expect(keyboard, greaterThan(0),
        reason: 'the system keyboard never appeared, so this probe proves '
            'nothing about the layout the defect was reported in');
    expect(renderErrors, isEmpty,
        reason: 'the screen overflowed with the keyboard up: '
            '${renderErrors.join(" / ")}');
    expect(onScreen, isNotEmpty,
        reason: 'with the keyboard up (insets=$keyboard, '
            'keyboardTop=$visibleTop) no advocate card was laid out on '
            'screen, so the directory showed nothing to search through '
            '(screen: ${texts.take(12).join(" | ")})');

    FlutterError.onError = previousOnError;
  });
}
