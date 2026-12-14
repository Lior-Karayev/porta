import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pump_app.dart';

void main() {
  testWidgets('the debug bypass button signs the user in', (tester) async {
    final deps = await pumpPortaApp(tester, signedIn: false);
    expect(deps.session.isSignedIn, isFalse);

    await tester.tap(find.text('Continue without signing in (debug only)'));
    await tester.pumpAndSettle();

    expect(deps.session.isSignedIn, isTrue);
    expect(find.text('No permissions yet'), findsOneWidget);
  });
}
