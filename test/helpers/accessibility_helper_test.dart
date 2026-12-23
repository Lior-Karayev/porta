// The accessibility helper must fail when it should: a check that never fails
// proves nothing (N-6, #154).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'accessibility.dart';

Widget _app(Widget body) => MaterialApp(home: Scaffold(body: body));

void main() {
  group('expectMeetsAccessibilityGuidelines', () {
    testWidgets('passes for a 48 dp labelled button', (tester) async {
      await tester.pumpWidget(
        _app(
          Center(
            child: IconButton(
              onPressed: () {},
              tooltip: 'Delete',
              icon: const Icon(Icons.delete),
            ),
          ),
        ),
      );
      await expectMeetsAccessibilityGuidelines(tester);
    });

    testWidgets('fails for a tap target under 48 dp', (tester) async {
      await tester.pumpWidget(
        _app(
          Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: Semantics(
                label: 'Tiny',
                button: true,
                child: GestureDetector(
                  onTap: () {},
                  child: const ColoredBox(color: Colors.red),
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        expectMeetsAccessibilityGuidelines(tester),
        throwsA(isA<TestFailure>()),
      );
    });

    testWidgets('fails for a tappable control with no label', (tester) async {
      await tester.pumpWidget(
        _app(
          Center(
            child: SizedBox(
              width: 60,
              height: 60,
              child: Semantics(
                button: true,
                child: GestureDetector(
                  onTap: () {},
                  child: const ColoredBox(color: Colors.red),
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        expectMeetsAccessibilityGuidelines(tester),
        throwsA(isA<TestFailure>()),
      );
    });

    // One contrast check per test: Flutter's guideline can miss text when it
    // runs a second time in the same test after the view size changed (seen
    // with the faint text below, PMQ-01), so each outcome has its own test.
    testWidgets('contrast: passes for dark text on white', (tester) async {
      await tester.pumpWidget(
        _app(
          const Center(
            child: Text('Readable', style: TextStyle(color: Colors.black)),
          ),
        ),
      );
      await expectMeetsAccessibilityGuidelines(tester, contrast: true);
    });

    testWidgets('contrast: fails for light grey on white', (tester) async {
      await tester.pumpWidget(
        _app(
          Center(
            child: Text('Faint', style: TextStyle(color: Colors.grey[300])),
          ),
        ),
      );
      await expectLater(
        expectMeetsAccessibilityGuidelines(tester, contrast: true),
        throwsA(isA<TestFailure>()),
      );
    });
  });

  group('expectUsableAtLargeText', () {
    testWidgets('passes for a screen that scrolls and wraps', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = largeTextScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        _app(
          ListView(
            children: [
              const Text('A fairly long line of text that must wrap at 200%'),
              for (var i = 0; i < 30; i++) Text('Row $i'),
              FilledButton(
                key: const Key('last'),
                onPressed: () {},
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      // The button is far down a lazy list: the helper scrolls to it.
      await expectUsableAtLargeText(
        tester,
        actions: [find.byKey(const Key('last'))],
      );
    });

    testWidgets('fails when text overflows its row', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = largeTextScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        _app(
          const Row(
            children: [
              Text('A label that is much too long for one row at 200% text'),
              Text('Another label'),
            ],
          ),
        ),
      );
      await expectLater(
        expectUsableAtLargeText(tester),
        throwsA(isA<TestFailure>()),
      );
    });

    testWidgets('fails when an action does not exist on the screen', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const Text('Nothing here')));
      await expectLater(
        expectUsableAtLargeText(tester, actions: [find.byKey(const Key('x'))]),
        throwsA(isA<TestFailure>()),
      );
    });

    testWidgets('fails when an action is covered and cannot be hit', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Stack(
            children: [
              Center(
                child: FilledButton(
                  key: const Key('covered'),
                  onPressed: () {},
                  child: const Text('Covered'),
                ),
              ),
              const Positioned.fill(child: ModalBarrier(dismissible: false)),
            ],
          ),
        ),
      );
      await expectLater(
        expectUsableAtLargeText(
          tester,
          actions: [find.byKey(const Key('covered'))],
        ),
        throwsA(isA<TestFailure>()),
      );
    });
  });
}
