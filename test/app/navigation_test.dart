import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

void main() {
  testWidgets('bottom navigation opens Activity and Settings and back', (
    tester,
  ) async {
    await pumpPortaApp(tester);

    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('This screen is coming in a later task.'), findsOne);
    expect(find.text('Activity'), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('This screen is coming in a later task.'), findsOne);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('No permissions yet'), findsOneWidget);
  });

  testWidgets('the empty-state button opens the new-permission form (S-03)', (
    tester,
  ) async {
    await pumpPortaApp(tester);
    await tester.tap(find.text('Fill in the form'));
    await tester.pumpAndSettle();
    expect(find.text('New permission'), findsOneWidget);
    expect(find.text('This screen is coming in a later task.'), findsOne);
  });

  testWidgets('"Describe in words" opens S-13', (tester) async {
    await pumpPortaApp(tester);
    await tester.tap(find.text('Describe in words').first);
    await tester.pumpAndSettle();
    expect(find.text('Describe in words'), findsOneWidget);
    expect(find.text('Create draft'), findsOneWidget);
    expect(find.text('Start a blank draft'), findsOneWidget);
  });

  testWidgets('the New permission button offers both ways to create', (
    tester,
  ) async {
    await pumpPortaApp(tester);
    await tester.tap(find.text('New permission'));
    await tester.pumpAndSettle();
    // Bottom sheet shows both options (plus the same texts on the page).
    expect(find.text('Fill in the form'), findsNWidgets(2));

    await tester.tap(find.text('Describe in words').last);
    await tester.pumpAndSettle();
    expect(find.text('Describe in words'), findsOneWidget);
  });
}
