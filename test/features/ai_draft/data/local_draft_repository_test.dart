import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/time/clock.dart';
import 'package:porta/features/ai_draft/data/local/local_draft_repository.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A clock the test moves by hand.
class FakeClock implements Clock {
  FakeClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;
}

PermissionDraft sample({
  String id = 'draft-1',
  String owner = 'user-a',
  String? guest = 'Dana',
}) {
  final start = DateTime(2026, 12, 13, 9);
  return PermissionDraft(
    id: id,
    ownerUserId: owner,
    source: DraftSource.localEngine,
    createdAt: start,
    updatedAt: start,
    draft: Draft(
      type: DraftPermissionType.oneTime,
      guestName: guest,
      validFrom: DateTime(2026, 12, 14, 16),
      validUntil: DateTime(2026, 12, 14, 18),
      maxOpenings: 2,
      flags: const [DraftFlag(DraftField.gate, DraftFlagReason.undetermined)],
    ),
  );
}

void main() {
  late SharedPreferences prefs;
  late FakeClock clock;
  late LocalDraftRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 13, 10));
    repo = LocalDraftRepository(storage: prefs, clock: clock);
  });

  test('AC-13.17 save stores id, owner, source, times and the draft', () async {
    final saved = await repo.save(sample());
    expect(saved.updatedAt, DateTime(2026, 12, 13, 10));

    final list = await repo.list(ownerUserId: 'user-a');
    expect(list.someUnreadable, isFalse);
    expect(list.drafts, hasLength(1));
    final d = list.drafts.single;
    expect(d.id, 'draft-1');
    expect(d.ownerUserId, 'user-a');
    expect(d.source, DraftSource.localEngine);
    expect(d.draft.guestName, 'Dana');
    expect(d.draft.validFrom, DateTime(2026, 12, 14, 16));
    expect(d.draft.maxOpenings, 2);
    expect(d.draft.flags, const [
      DraftFlag(DraftField.gate, DraftFlagReason.undetermined),
    ]);
    expect(d.schemaVersion, PermissionDraft.currentSchemaVersion);
  });

  test('AC-13.18 saving the same id updates, with no duplicate', () async {
    await repo.save(sample());
    clock.current = DateTime(2026, 12, 13, 11);
    await repo.save(sample(guest: 'Dana Cohen'));

    final list = await repo.list(ownerUserId: 'user-a');
    expect(list.drafts, hasLength(1));
    expect(list.drafts.single.draft.guestName, 'Dana Cohen');
    expect(list.drafts.single.createdAt, DateTime(2026, 12, 13, 9));
    expect(list.drafts.single.updatedAt, DateTime(2026, 12, 13, 11));
  });

  test('list is newest-updated first', () async {
    await repo.save(sample(id: 'old'));
    clock.current = DateTime(2026, 12, 13, 12);
    await repo.save(sample(id: 'new'));
    final ids = (await repo.list(ownerUserId: 'user-a')).drafts
        .map((d) => d.id);
    expect(ids, ['new', 'old']);
  });

  test(
    'get returns the draft, or null for a missing id or other owner',
    () async {
      await repo.save(sample());
      expect(
        (await repo.get(id: 'draft-1', ownerUserId: 'user-a'))?.id,
        'draft-1',
      );
      expect(await repo.get(id: 'nope', ownerUserId: 'user-a'), isNull);
      expect(await repo.get(id: 'draft-1', ownerUserId: 'user-b'), isNull);
    },
  );

  test(
    'AC-13.19 delete removes the draft; a missing id is not an error',
    () async {
      await repo.save(sample());
      await repo.delete(id: 'draft-1', ownerUserId: 'user-a');
      expect((await repo.list(ownerUserId: 'user-a')).drafts, isEmpty);
      await repo.delete(id: 'draft-1', ownerUserId: 'user-a');
    },
  );

  test(
    'AC-13.20 a new repository over the same storage lists the same drafts',
    () async {
      await repo.save(sample());
      final reopened = LocalDraftRepository(storage: prefs, clock: clock);
      final list = await reopened.list(ownerUserId: 'user-a');
      expect(list.drafts.single.draft.guestName, 'Dana');
    },
  );

  test('AC-13.21 drafts are per user and survive the other user', () async {
    await repo.save(sample());
    await repo.save(sample(id: 'draft-b', owner: 'user-b', guest: 'Bob'));

    final a = await repo.list(ownerUserId: 'user-a');
    final b = await repo.list(ownerUserId: 'user-b');
    expect(a.drafts.map((d) => d.id), ['draft-1']);
    expect(b.drafts.map((d) => d.id), ['draft-b']);
    await repo.delete(id: 'draft-1', ownerUserId: 'user-b'); // wrong owner
    expect((await repo.list(ownerUserId: 'user-a')).drafts, hasLength(1));
  });

  group('AC-13.24 unreadable data fails closed', () {
    test(
      'garbage in storage gives an empty list and a flag, no crash',
      () async {
        SharedPreferences.setMockInitialValues({
          'porta.drafts.user-a': 'not json{',
        });
        final broken = LocalDraftRepository(
          storage: await SharedPreferences.getInstance(),
          clock: clock,
        );
        final list = await broken.list(ownerUserId: 'user-a');
        expect(list.drafts, isEmpty);
        expect(list.someUnreadable, isTrue);
        expect(await broken.get(id: 'x', ownerUserId: 'user-a'), isNull);
      },
    );

    test('an unknown version is skipped, readable drafts are kept', () async {
      await repo.save(sample());
      final records =
          jsonDecode(prefs.getString('porta.drafts.user-a')!) as List;
      records.add({
        ...(records.first as Map),
        'id': 'future',
        'schemaVersion': 99,
      });
      records.add('junk');
      await prefs.setString('porta.drafts.user-a', jsonEncode(records));

      final list = await repo.list(ownerUserId: 'user-a');
      expect(list.drafts.map((d) => d.id), ['draft-1']);
      expect(list.someUnreadable, isTrue);

      // Saving does not destroy the records it could not read.
      await repo.save(sample(id: 'draft-2'));
      final raw = jsonDecode(prefs.getString('porta.drafts.user-a')!) as List;
      expect(raw, hasLength(4));
    });
  });

  test('a value of the wrong type in storage does not crash', () async {
    SharedPreferences.setMockInitialValues({'porta.drafts.user-a': 42});
    final odd = LocalDraftRepository(
      storage: await SharedPreferences.getInstance(),
      clock: clock,
    );
    final list = await odd.list(ownerUserId: 'user-a');
    expect(list.drafts, isEmpty);
    expect(list.someUnreadable, isTrue);
  });

  test('the stored JSON holds no original text field', () async {
    await repo.save(sample());
    final text = prefs.getString('porta.drafts.user-a')!;
    expect(text, isNot(contains('originalText')));
    expect(text, isNot(contains('"text"')));
  });
}
