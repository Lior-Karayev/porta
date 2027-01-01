import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/permissions/data/permission_view_json.dart';
import 'package:porta/features/permissions/data/supabase/supabase_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A view as `create_one_time_permission()` returns it (CONTRACTS.md §16.4).
Map<String, dynamic> _row([Map<String, dynamic> changes = const {}]) => {
  'id': 'perm-1',
  'resident_id': 'user-1',
  'community_id': 'community-1',
  'gate_id': 'gate-1',
  'guest_name': 'Noa',
  'type': 'ONE_TIME',
  'valid_from': '2027-01-17T08:00:00+00:00',
  'valid_until': '2027-01-17T12:00:00+00:00',
  'max_openings': 5,
  'used_openings': 2,
  'stored_status': 'ACTIVE',
  'notify_on_entry': false,
  'created_via': 'AI_DRAFT',
  'create_request_id': 'request-1',
  'created_at': '2027-01-16T08:00:00.123456+00:00',
  'updated_at': '2027-01-16T09:00:00+00:00',
  'status': 'SCHEDULED',
  'next_window_start': '2027-01-17T08:00:00+00:00',
  'next_window_end': '2027-01-17T12:00:00+00:00',
  'remaining_openings': 3,
  'server_time': '2027-01-16T10:00:00+00:00',
  ...changes,
};

const _resident = AppUser(
  id: 'user-1',
  fullName: 'User One',
  email: 'one@example.com',
  role: UserRole.resident,
  membershipStatus: MembershipStatus.approved,
  communityId: 'community-1',
);

NewOneTimePermission _input({bool fromDraft = false}) => NewOneTimePermission(
  guestName: ' Noa ',
  gateId: 'gate-1',
  validFrom: DateTime.utc(2027, 1, 17, 8),
  validUntil: DateTime.utc(2027, 1, 17, 12),
  maxOpenings: 5,
  notifyOnEntry: false,
  createdVia: PermissionCreatedVia.aiDraft,
  fromDraft: fromDraft,
);

PostgrestException _refusal(String message, {String code = 'P0001'}) =>
    PostgrestException(message: message, code: code);

void main() {
  late List<(String, Map<String, dynamic>?)> calls;

  /// A repository whose server gives [answers] one after another; an exception
  /// is thrown.
  SupabasePermissionRepository repository(
    List<Object?> answers, {
    AppUser? user = _resident,
  }) {
    Future<dynamic> call(String function, Map<String, dynamic>? params) async {
      calls.add((function, params));
      final answer = answers[calls.length - 1];
      if (answer is Exception) throw answer;
      return answer;
    }

    return SupabasePermissionRepository.withCall(call, currentUser: () => user);
  }

  setUp(() => calls = []);

  test('create sends the values and reads the view (AC-01.1)', () async {
    final server = repository([_row()]);
    final view = await server.createOneTimePermission(
      input: _input(fromDraft: true),
      clientRequestId: 'request-1',
    );
    final (function, params) = calls.single;
    expect(function, 'create_one_time_permission');
    expect(params, {
      'p_create_request_id': 'request-1',
      'p_guest_name': ' Noa ',
      'p_gate_id': 'gate-1',
      'p_valid_from': '2027-01-17T08:00:00.000Z',
      'p_valid_until': '2027-01-17T12:00:00.000Z',
      'p_max_openings': 5,
      'p_notify_on_entry': false,
      'p_created_via': 'AI_DRAFT',
      'p_from_draft': true,
    });
    final permission = view.permission;
    expect(permission.type, PermissionType.oneTime);
    expect(permission.createdVia, PermissionCreatedVia.aiDraft);
    expect(permission.storedStatus, PermissionStoredStatus.active);
    expect(permission.notifyOnEntry, isFalse);
    expect(permission.usedOpenings, 2);
    expect(permission.validFrom, DateTime.utc(2027, 1, 17, 8));
    expect(view.status, PermissionStatus.scheduled);
    expect(view.remainingOpenings, 3);
    expect(view.nextWindowEnd, DateTime.utc(2027, 1, 17, 12));
    expect(view.serverTime, DateTime.utc(2027, 1, 16, 10));
  });

  test('a view survives being written and read again', () {
    final row = _row({'next_window_start': null, 'next_window_end': null});
    final json = permissionViewToJson(permissionViewFromJson(row));
    expect(json.keys, row.keys);
    expect(permissionViewToJson(permissionViewFromJson(json)), json);
    expect(json['created_at'], '2027-01-16T08:00:00.123456Z');
  });

  test('list and details ask with no more than the permission ID', () async {
    final second = _row({'id': 'perm-2'});
    final both = [_row(), second];
    final server = repository([both, _row()]);
    final list = await server.listMyPermissions();
    expect([for (final view in list) view.id], ['perm-1', 'perm-2']);
    expect((await server.getPermission('perm-1')).id, 'perm-1');
    expect(calls[0].$1, 'list_my_permissions');
    expect(calls[0].$2, isNull);
    expect(calls[1].$1, 'get_permission');
    expect(calls[1].$2, {'p_permission_id': 'perm-1'});
  });

  final refusals = <String, Matcher>{
    'permission-not-allowed': isA<PermissionNotAllowedFailure>(),
    'permission-not-found': isA<PermissionNotFoundFailure>(),
    'permission-request-reused': isA<PermissionRequestReusedFailure>(),
    'permission-invalid': isA<PermissionValidationFailure>(),
    'something-new': isA<PermissionUnavailableFailure>(),
  };
  for (final MapEntry(key: code, value: matcher) in refusals.entries) {
    test('the refusal $code', () async {
      await expectLater(
        repository([_refusal(code)]).getPermission('perm-1'),
        throwsA(matcher),
      );
    });
  }

  test('offline, another SQLSTATE and an answer that is not understood are '
      'unavailable, without a guest name in the detail', () async {
    final answers = <Object?>[
      Exception('no network for Noa'),
      _refusal('permission-invalid', code: '22008'),
      null,
      'text',
      _row({'type': 'RECURRING'}),
      _row({'status': 'active'}),
      _row({'guest_name': null}),
      _row({'valid_from': '2027-01-17T08:00:00'}),
    ];
    for (final answer in answers) {
      calls = [];
      await expectLater(
        repository([answer]).getPermission('perm-1'),
        throwsA(
          isA<PermissionUnavailableFailure>().having(
            (f) => f.detail,
            'detail',
            isNot(contains('Noa')),
          ),
        ),
        reason: '$answer',
      );
    }
  });

  test('a call that takes too long is unavailable', () async {
    final server = SupabasePermissionRepository.withCall(
      (_, _) => Completer<dynamic>().future,
      currentUser: () => _resident,
      timeout: const Duration(milliseconds: 1),
    );
    await expectLater(
      server.listMyPermissions(),
      throwsA(isA<PermissionUnavailableFailure>()),
    );
  });

  test('after a deadlock the same request is sent once more', () async {
    final deadlock = _refusal('deadlock detected', code: '40P01');
    final server = repository([deadlock, _row()]);
    await server.createOneTimePermission(
      input: _input(),
      clientRequestId: 'request-1',
    );
    expect(calls, hasLength(2));
    expect(calls[1].$2, calls[0].$2);

    calls = [];
    await expectLater(
      repository([deadlock, deadlock]).listMyPermissions(),
      throwsA(isA<PermissionUnavailableFailure>()),
    );
    expect(calls, hasLength(2));
  });

  test('a signed-out user, a pending one and an administrator are refused '
      'without a request', () async {
    final users = [
      null,
      const AppUser(
        id: 'user-1',
        fullName: 'User One',
        email: 'one@example.com',
        role: UserRole.resident,
        membershipStatus: MembershipStatus.pending,
        communityId: 'community-1',
      ),
      const AppUser(
        id: 'user-1',
        fullName: 'User One',
        email: 'one@example.com',
        role: UserRole.admin,
        membershipStatus: MembershipStatus.approved,
        communityId: 'community-1',
      ),
    ];
    for (final user in users) {
      await expectLater(
        repository(const [], user: user).listMyPermissions(),
        throwsA(isA<PermissionNotAllowedFailure>()),
      );
    }
    expect(calls, isEmpty);
  });

  test('the entry notification sends the permission and the value, and reads '
      'the view (AC-06.72)', () async {
    final server = repository([
      _row({'notify_on_entry': true}),
    ]);
    final view = await server.setNotifyOnEntry('perm-1', true);
    expect(calls.single.$1, 'set_notify_on_entry');
    expect(calls.single.$2, {'p_permission_id': 'perm-1', 'p_on': true});
    expect(view.permission.notifyOnEntry, isTrue);
  });

  test('a refused change of the entry notification is the failure of its code '
      '(AC-06.72)', () async {
    final refusals = {
      'permission-invalid-transition':
          isA<PermissionInvalidTransitionFailure>(),
      'permission-not-found': isA<PermissionNotFoundFailure>(),
      'permission-not-allowed': isA<PermissionNotAllowedFailure>(),
    };
    for (final MapEntry(key: code, value: failure) in refusals.entries) {
      calls = [];
      await expectLater(
        repository([_refusal(code)]).setNotifyOnEntry('perm-1', false),
        throwsA(failure),
      );
      expect(calls, hasLength(1));
    }
  });

  group('suspend, resume and cancel (P-F02.3)', () {
    Future<PermissionView> run(
      SupabasePermissionRepository server,
      String function,
    ) => switch (function) {
      'suspend_permission' => server.suspendPermission('perm-1'),
      'resume_permission' => server.resumePermission('perm-1'),
      _ => server.cancelPermission('perm-1'),
    };

    for (final function in [
      'suspend_permission',
      'resume_permission',
      'cancel_permission',
    ]) {
      test('$function sends the permission ID and reads the view', () async {
        final server = repository([
          _row({'stored_status': 'SUSPENDED', 'status': 'SUSPENDED'}),
        ]);
        final view = await run(server, function);
        expect(calls.single.$1, function);
        expect(calls.single.$2, {'p_permission_id': 'perm-1'});
        expect(view.status, PermissionStatus.suspended);
      });

      test('a refused $function is the failure of its code', () async {
        final refusals = {
          'permission-invalid-transition':
              isA<PermissionInvalidTransitionFailure>(),
          'permission-not-found': isA<PermissionNotFoundFailure>(),
          'permission-not-allowed': isA<PermissionNotAllowedFailure>(),
        };
        for (final MapEntry(key: code, value: failure) in refusals.entries) {
          calls = [];
          await expectLater(
            run(repository([_refusal(code)]), function),
            throwsA(failure),
          );
          expect(calls, hasLength(1));
        }
      });
    }

    test('only a request that certainly did not leave the phone is "not '
        'stored" (Q-F023-2)', () async {
      final answers = <Object?, bool>{
        Exception('Failed host lookup: x.supabase.co'): false,
        Exception('Network is unreachable'): false,
        Exception('Connection reset by peer'): true,
        TimeoutException('no answer'): true,
        _refusal('bad gateway', code: '502'): true,
        'text': true,
      };
      for (final MapEntry(key: answer, value: maybeStored) in answers.entries) {
        calls = [];
        await expectLater(
          repository([answer]).cancelPermission('perm-1'),
          throwsA(
            isA<PermissionUnavailableFailure>().having(
              (f) => f.maybeStored,
              'maybeStored',
              maybeStored,
            ),
          ),
          reason: '$answer',
        );
      }
    });
  });
}
