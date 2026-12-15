import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:porta/core/l10n/l10n.dart';
import 'package:porta/features/invitations/presentation/share_message.dart';
import 'package:porta/features/permissions/domain/local_time.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

const link =
    'https://porta.example/i/#AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8';

/// Noa's one-time permission at Main, 15 Dec 2026 10:00–14:00 UTC, which is
/// 12:00–16:00 in Asia/Jerusalem (UTC+2 in December).
PermissionView noaAtMain() {
  final created = DateTime.utc(2026, 12, 15, 9);
  return PermissionView.at(
    Permission(
      id: 'permission-1',
      residentId: 'user-resident',
      communityId: 'community-demo',
      gateId: 'gate-main',
      guestName: 'Noa',
      type: PermissionType.oneTime,
      validFrom: DateTime.utc(2026, 12, 15, 10),
      validUntil: DateTime.utc(2026, 12, 15, 14),
      maxOpenings: 2,
      usedOpenings: 0,
      storedStatus: PermissionStoredStatus.active,
      notifyOnEntry: true,
      createdVia: PermissionCreatedVia.form,
      createRequestId: 'request-1',
      createdAt: created,
      updatedAt: created,
    ),
    created,
  );
}

String message(String languageCode) => buildShareMessage(
  l10n: lookupAppLocalizations(Locale(languageCode)),
  view: noaAtMain(),
  gateName: 'Main',
  link: link,
  location: locationFor('Asia/Jerusalem'),
  localeName: languageCode,
  firstDayOfWeekIndex: 0,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('he');
  });

  test('FR-16 the message holds the guest, gate, validity, openings and '
      'link', () {
    final text = message('en');
    expect(text, contains('Hi Noa, you have a Porta invitation.'));
    expect(text, contains('Gate: Main'));
    // Shown on the community wall clock, dd/MM and 24-hour (NFR-17).
    expect(text, contains('15/12 12:00'));
    expect(text, contains('15/12 16:00'));
    expect(text, contains('Openings: 2'));
    expect(text, contains('Open your invitation: $link'));
  });

  test('AC-05.8 the message has no resident or community details', () {
    final text = message('en');
    expect(text, isNot(contains('Dana')));
    expect(text, isNot(contains('@')));
    expect(text, isNot(contains('community')));
    expect(text, isNot(contains('Demo community')));
  });

  test('the message is written in Hebrew for a Hebrew app', () {
    final text = message('he');
    expect(text, contains('שלום Noa'));
    expect(text, contains('שער: Main'));
    expect(text, contains(link));
  });

  test('without the community time zone the validity line is left out', () {
    final text = buildShareMessage(
      l10n: lookupAppLocalizations(const Locale('en')),
      view: noaAtMain(),
      gateName: 'Main',
      link: link,
      location: null,
      localeName: 'en',
      firstDayOfWeekIndex: 0,
    );
    expect(text, isNot(contains('Valid:')));
    expect(text, contains(link));
  });
}
