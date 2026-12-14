import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/time/clock.dart';
import 'package:porta/features/ai_draft/data/local/local_draft_repository.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_context.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/ai_draft/presentation/draft_editor_args.dart';
import 'package:porta/features/ai_draft/presentation/draft_editor_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Clock implements Clock {
  DateTime current = DateTime(2026, 12, 13, 9);

  @override
  DateTime now() => current;
}

void main() {
  late LocalDraftRepository repo;
  late _Clock clock;

  DraftContext context() => const DraftContext(
    ownerUserId: 'user-a',
    timeZone: 'Asia/Jerusalem',
    activeGateNames: ['Main'],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    clock = _Clock();
    repo = LocalDraftRepository(
      storage: await SharedPreferences.getInstance(),
      clock: clock,
    );
  });

  DraftEditorController blank() => DraftEditorController.fromArgs(
    args: const DraftEditorArgs.blank(),
    repository: repo,
    context: context,
    clock: clock,
  );

  test(
    'a blank draft has nothing filled, 4 fields to choose, and can be saved',
    () {
      final c = blank();
      expect(c.isDirty, isFalse);
      expect(c.incompleteCount, 4); // type, guest, gate, openings
      expect(c.errors, isEmpty);
      expect(c.canSave, isTrue);
    },
  );

  test('choosing a type shows its fields and counts them', () {
    final c = blank()..setType(DraftPermissionType.oneTime);
    expect(c.incompleteCount, 5);
    c.setType(DraftPermissionType.recurring);
    expect(c.incompleteCount, 8);
    expect(c.isDirty, isTrue);
  });

  test(
    'AC-13.22 an out-of-range value is an error and blocks saving',
    () async {
      final c = blank()..setType(DraftPermissionType.oneTime);
      c.setOpenings('1000');
      expect(
        c.errors[DraftField.maxOpenings],
        DraftError.openingsOutOfRangeOneTime,
      );
      expect(c.canSave, isFalse);
      expect(await c.save(), isFalse);
      c.setOpenings('20');
      expect(c.errors, isEmpty);
      c.setOpenings('abc');
      expect(c.errors[DraftField.maxOpenings], DraftError.openingsNotANumber);
      c.setOpenings('0');
      expect(c.errors[DraftField.maxOpenings], isNotNull);
    },
  );

  test('one-time errors: end before start, over 7 days, in the past', () {
    final c = blank()..setType(DraftPermissionType.oneTime);
    c.setValidFrom(DateTime(2026, 12, 14, 16));
    c.setValidUntil(DateTime(2026, 12, 14, 15));
    expect(c.errors[DraftField.validUntil], DraftError.endNotAfterStart);
    c.setValidUntil(DateTime(2026, 12, 25, 16));
    expect(c.errors[DraftField.validUntil], DraftError.windowTooLong);
    c.setValidFrom(DateTime(2026, 12, 10, 10));
    c.setValidUntil(DateTime(2026, 12, 10, 12));
    expect(c.errors[DraftField.validUntil], DraftError.endNotInFuture);
    c.setValidFrom(DateTime(2026, 12, 14, 16));
    c.setValidUntil(DateTime(2026, 12, 14, 18));
    expect(c.errors, isEmpty);
  });

  test('recurring errors: range, daily window', () {
    final c = blank()..setType(DraftPermissionType.recurring);
    c.setStartDate(DateTime(2026, 12, 20));
    c.setEndDate(DateTime(2026, 12, 14));
    expect(c.errors[DraftField.endDate], DraftError.rangeEndBeforeStart);
    c.setEndDate(DateTime(2028, 1, 1));
    expect(c.errors[DraftField.endDate], DraftError.rangeTooLong);
    c.setEndDate(DateTime(2027, 3, 31));
    c.setStartTime(const Duration(hours: 10));
    c.setEndTime(const Duration(hours: 7));
    expect(c.errors[DraftField.endTime], DraftError.dailyEndNotAfterStart);
    c.setEndTime(const Duration(hours: 12));
    expect(c.errors, isEmpty);
  });

  test(
    'saving an incomplete draft works and stores the flags (AC-13.22)',
    () async {
      final c = blank()
        ..setGuestName('  Dana ')
        ..setType(DraftPermissionType.oneTime);
      expect(await c.save(), isTrue);
      expect(c.isSaved, isTrue);
      expect(c.isDirty, isFalse);

      final stored = (await repo.list(ownerUserId: 'user-a')).drafts.single;
      expect(stored.draft.guestName, 'Dana');
      expect(stored.source, DraftSource.manual);
      expect(stored.draft.flags.map((f) => f.field), contains(DraftField.gate));
      expect(
        stored.draft.flags.map((f) => f.field),
        contains(DraftField.validFrom),
      );
    },
  );

  test('AC-13.18 saving twice updates the same draft', () async {
    final c = blank()..setGuestName('Dana');
    await c.save();
    clock.current = DateTime(2026, 12, 13, 10);
    c.setGuestName('Dana Cohen');
    await c.save();
    final list = (await repo.list(ownerUserId: 'user-a')).drafts;
    expect(list, hasLength(1));
    expect(list.single.draft.guestName, 'Dana Cohen');
  });

  test('fields of the other type are not stored', () async {
    final c = blank()
      ..setType(DraftPermissionType.recurring)
      ..setStartTime(const Duration(hours: 7))
      ..setType(DraftPermissionType.oneTime)
      ..setValidFrom(DateTime(2026, 12, 14, 16));
    final draft = c.toDraft();
    expect(draft.startTime, isNull);
    expect(draft.validFrom, DateTime(2026, 12, 14, 16));
  });

  test('a ✦ field stays marked until the resident changes it', () {
    final c = DraftEditorController.fromArgs(
      args: DraftEditorArgs(
        draft: const Draft(
          type: DraftPermissionType.oneTime,
          guestName: 'Dana',
        ),
        source: DraftSource.localEngine,
        banner: DraftBanner.parser,
      ),
      repository: repo,
      context: context,
      clock: clock,
    );
    expect(c.isDirty, isTrue); // not stored yet: leaving asks first
    expect(c.isFilledByEngine(DraftField.guestName), isTrue);
    expect(c.isFilledByEngine(DraftField.gate), isFalse);
    c.setGuestName('Dan');
    expect(c.isFilledByEngine(DraftField.guestName), isFalse);
  });
}
