/// The shared accessibility test helper (NFR-15, NFR-17, task N-6, #154).
///
/// One place for the three automated checks of the NFR verification plan
/// (section 4.6), so every screen owner adds a screen with a few lines and
/// gets the same rules:
///
/// 1. **Touch targets** of at least 48 x 48 dp (`androidTapTargetGuideline`);
/// 2. **Labels**: every tappable control has a label a screen reader can
///    announce (`labeledTapTargetGuideline`);
/// 3. **200 % system font**: the screen builds with text scale 2.0 without a
///    layout overflow, and the actions that matter can still be reached
///    (scrolled into view and hit-testable).
///
/// `registerScreenAccessibilityTests` registers all of them, in English and
/// Hebrew (Hebrew is right to left, NFR-17), for one screen. The checks that
/// only a person can do stay manual: the TalkBack pass, the focus order and
/// "status is never colour alone" (plan section 4.6).
///
/// How an owner adds a screen:
///
/// ```dart
/// registerScreenAccessibilityTests(
///   'S-07 My screen',
///   pump: (tester, locale) => pumpPortaApp(
///     tester,
///     locale: locale,
///     initialLocation: '/my-screen',
///   ),
///   actions: [find.byKey(const Key('my-primary-action'))],
/// );
/// ```
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Builds the screen for [locale] and settles it. The helper owns the text
/// scale; do not set it here.
typedef PumpScreen = Future<void> Function(WidgetTester tester, Locale locale);

/// The two languages every screen is checked in (NFR-17).
const List<Locale> accessibilityLocales = [Locale('en'), Locale('he')];

/// The system font scale of the large-text check (NFR-15).
const double largeTextScale = 2.0;

/// Checks the open screen against the tap-target and label guidelines.
///
/// Turns semantics on for the check and off again. [contrast] adds
/// `textContrastGuideline` (WCAG 2.1 AA, 4.5:1) and is **on** by default; pass
/// `contrast: false` only for a screen with a known failure, and name its
/// issue next to the call.
///
/// The contrast check runs at a device pixel ratio of **1.0** and on the
/// **same logical layout** as the other checks. Flutter's guideline matches
/// each semantics rectangle to pixels of a screenshot, and at the test default
/// of 3.0 that match was wrong for some layouts (#172). Changing the ratio
/// alone would also change the logical size (800 x 600 becomes 2400 x 1800),
/// so the helper sets the physical size to the logical size as well: the
/// contrast of the layout that the other guidelines and the 200 % check use is
/// what is measured (PMQ-01). The two tap-target guidelines do not use pixels
/// and run at the normal ratio.
///
/// Call it **once per test**: a second contrast check in the same test, after
/// the view size was changed and restored, can miss text that the first
/// check would have reported (a faint grey on white passed on the second
/// call in a probe), so a second call proves nothing.
Future<void> expectMeetsAccessibilityGuidelines(
  WidgetTester tester, {
  bool contrast = true,
}) async {
  final handle = tester.ensureSemantics();
  try {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    if (contrast) {
      final view = tester.view;
      final ratio = view.devicePixelRatio;
      final size = view.physicalSize;
      // Same logical size at ratio 1.0: physical size = logical size.
      view.devicePixelRatio = 1.0;
      view.physicalSize = size / ratio;
      try {
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        view.devicePixelRatio = ratio;
        view.physicalSize = size;
        await tester.pumpAndSettle();
      }
    }
  } finally {
    handle.dispose();
  }
}

/// Checks that the open screen did not overflow and that every finder in
/// [actions] can be reached: scrolled into view and hit-testable.
///
/// Call it after the screen was built with the large text scale
/// (`registerScreenAccessibilityTests` does). A layout overflow is reported
/// by Flutter as an exception, which `tester.takeException()` returns.
Future<void> expectUsableAtLargeText(
  WidgetTester tester, {
  List<Finder> actions = const [],
}) async {
  expect(
    tester.takeException(),
    isNull,
    reason: 'a layout overflow or another error at the large text scale',
  );
  for (final action in actions) {
    // A lazy list builds only what is near the screen, so scroll first.
    if (action.evaluate().isEmpty) {
      if (find.byType(Scrollable).evaluate().isEmpty) {
        fail(
          'the action is not on the screen and there is nothing to scroll: '
          '$action',
        );
      }
      await tester.scrollUntilVisible(
        action,
        300,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 60,
      );
    }
    expect(action, findsOneWidget, reason: 'the action exists: $action');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    expect(
      action.hitTestable(),
      findsOneWidget,
      reason: 'the action is reachable at text scale $largeTextScale: $action',
    );
  }
  expect(tester.takeException(), isNull, reason: 'after scrolling');
}

/// Registers the accessibility tests of one screen, [name], in English and
/// Hebrew: the guidelines at the normal text size, and the large-text check.
///
/// [pump] opens the screen; [actions] are the controls that must stay
/// reachable at 200 % (the primary buttons). [contrast] (on by default) goes to
/// [expectMeetsAccessibilityGuidelines].
void registerScreenAccessibilityTests(
  String name, {
  required PumpScreen pump,
  List<Finder> actions = const [],
  bool contrast = true,
}) {
  group('$name accessibility', () {
    for (final locale in accessibilityLocales) {
      final language = locale.languageCode;

      testWidgets('[$language] touch targets are at least 48 dp and every '
          'control has a label', (tester) async {
        await pump(tester, locale);
        await expectMeetsAccessibilityGuidelines(tester, contrast: contrast);
      });

      testWidgets('[$language] at 200% font there is no overflow and the '
          'actions stay reachable', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = largeTextScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, locale);
        await expectUsableAtLargeText(tester, actions: actions);
      });
    }
  });
}
