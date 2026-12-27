import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/core/l10n/l10n.dart';
import 'package:porta/features/activity/domain/notification_settings.dart';
import 'package:porta/features/activity/domain/notification_settings_failure.dart';
import 'package:porta/features/activity/presentation/entry_notifications_tile.dart';

/// Answers each call from a queue; a [Completer] keeps a call running.
class _FakeSettings implements NotificationSettings {
  final List<FutureOr<bool> Function()> reads = [];
  final List<FutureOr<void> Function()> saves = [];
  final List<bool> saved = [];

  @override
  Future<bool> allEntriesOn() async => reads.removeAt(0)();

  @override
  Future<void> setAllEntries(bool on) async {
    saved.add(on);
    await saves.removeAt(0)();
  }
}

/// P-F05.4 §10: every state of the switch on S-12.
void main() {
  const offline = NotificationSettingsUnavailableFailure();
  const refused = NotificationSettingsNotAllowedFailure();
  final switchTile = find.byKey(const Key('entry-notifications-switch'));
  final retry = find.byKey(const Key('entry-notifications-retry'));
  late _FakeSettings settings;

  setUp(() => settings = _FakeSettings());

  Future<void> open(WidgetTester tester, {String language = 'en'}) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: EntryNotificationsTile(settings: settings)),
      ),
    );
    await tester.pump();
  }

  bool position(WidgetTester tester) =>
      tester.widget<SwitchListTile>(switchTile).value;
  bool enabled(WidgetTester tester) =>
      tester.widget<SwitchListTile>(switchTile).onChanged != null;

  testWidgets('while loading there is a row without a position', (
    tester,
  ) async {
    final read = Completer<bool>();
    settings.reads.add(() => read.future);
    await open(tester);
    expect(find.text('Entry notifications'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(retry, findsNothing);

    read.complete(false);
    await tester.pumpAndSettle();
    expect(position(tester), isFalse);
  });

  for (final (language, text) in [
    ('en', 'Could not load this setting.'),
    ('he', 'לא ניתן לטעון את ההגדרה.'),
  ]) {
    testWidgets('a value that cannot be read has no position, only Retry '
        '($language, AC-06.56)', (tester) async {
      settings.reads.addAll([() => throw offline, () => false]);
      await open(tester, language: language);
      expect(find.text(text), findsOneWidget);
      expect(find.byType(Switch), findsNothing);

      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text(text), findsNothing);
      expect(position(tester), isFalse);
    });
  }

  for (final (language, text) in [
    ('en', 'Available after your membership is approved.'),
    ('he', 'ההגדרה תהיה זמינה אחרי אישור החברות שלכם בקהילה.'),
  ]) {
    testWidgets('without an approved membership: the explanation, no switch '
        'and no Retry ($language, AC-06.71)', (tester) async {
      settings.reads.add(() => throw refused);
      await open(tester, language: language);
      expect(find.text(text), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      expect(retry, findsNothing);
    });
  }

  testWidgets('a failed save returns to the confirmed value with the message '
      '(AC-06.57)', (tester) async {
    settings.reads.addAll([() => true, () => true]);
    settings.saves.add(() => throw offline);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pumpAndSettle();
    expect(position(tester), isTrue);
    expect(enabled(tester), isTrue);
    expect(find.text('The setting was not saved. Try again.'), findsOneWidget);
  });

  testWidgets('when neither the save nor the new read is answered, there is '
      'no position, only Retry (AC-06.57)', (tester) async {
    settings.reads.addAll([() => true, () => throw offline, () => false]);
    settings.saves.add(() => throw offline);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Could not load this setting.'), findsOneWidget);

    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(position(tester), isFalse);
    expect(find.text('The setting was not saved. Try again.'), findsNothing);
  });

  testWidgets('a failed save whose new read is refused takes the switch away '
      '(AC-06.71)', (tester) async {
    settings.reads.addAll([() => true, () => throw refused]);
    settings.saves.add(() => throw offline);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(retry, findsNothing);
  });

  testWidgets('a save whose answer was lost shows what the server has, '
      'without a false message', (tester) async {
    settings.reads.addAll([() => true, () => false]);
    settings.saves.add(() => throw offline);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pumpAndSettle();
    expect(position(tester), isFalse);
    expect(find.text('The setting was not saved. Try again.'), findsNothing);
  });

  testWidgets('a membership that ended while S-12 is open takes the switch '
      'away (AC-06.71)', (tester) async {
    settings.reads.add(() => true);
    settings.saves.add(() => throw refused);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(
      find.text('Available after your membership is approved.'),
      findsOneWidget,
    );
  });

  testWidgets('two quick taps send one request; the switch is disabled while '
      'it runs (AC-06.58)', (tester) async {
    final save = Completer<void>();
    settings.reads.add(() => true);
    settings.saves.add(() => save.future);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pump();
    expect(position(tester), isFalse);
    expect(enabled(tester), isFalse);
    await tester.tap(switchTile);
    await tester.pump();
    expect(settings.saved, [false]);

    save.complete();
    await tester.pumpAndSettle();
    expect(position(tester), isFalse);
    expect(enabled(tester), isTrue);
  });

  testWidgets('closing S-12 during a call is safe', (tester) async {
    final read = Completer<bool>();
    settings.reads.add(() => read.future);
    await open(tester);
    await tester.pumpWidget(const SizedBox());
    read.complete(true);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('and so is closing it during a save', (tester) async {
    final save = Completer<void>();
    settings.reads.add(() => true);
    settings.saves.add(() => save.future);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    save.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('and during the read after a failed save', (tester) async {
    final secondRead = Completer<bool>();
    settings.reads.addAll([() => true, () => secondRead.future]);
    settings.saves.add(() => throw offline);
    await open(tester);
    await tester.tap(switchTile);
    await tester.pump();
    expect(settings.reads, isEmpty);
    await tester.pumpWidget(const SizedBox());
    secondRead.complete(false);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
