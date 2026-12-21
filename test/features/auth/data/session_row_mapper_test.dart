import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/supabase/auth_port.dart';
import 'package:porta/features/auth/data/supabase/session_row_mapper.dart';
import 'package:porta/features/auth/domain/app_user.dart';

const _authUser = AuthPortUser(id: 'u-1', email: 'noa@example.com');

MySessionRow _row({
  String userId = 'u-1',
  String? community = 'c-1',
  String? role = 'RESIDENT',
  String? status = 'APPROVED',
}) => MySessionRow(
  userId: userId,
  fullName: 'Noa Levi',
  communityId: community,
  role: role,
  membershipStatus: status,
);

void main() {
  group('SessionWire (CONTRACTS.md C9: SQL UPPER_CASE, Dart lower case)', () {
    test('every role maps both ways', () {
      for (final role in UserRole.values) {
        expect(SessionWire.roleToWire(role), role.name.toUpperCase());
        expect(SessionWire.role(SessionWire.roleToWire(role)), role);
      }
      expect(SessionWire.role('RESIDENT'), UserRole.resident);
      expect(SessionWire.role('ADMIN'), UserRole.admin);
    });

    test('every membership status maps both ways', () {
      for (final status in MembershipStatus.values) {
        expect(SessionWire.statusToWire(status), status.name.toUpperCase());
        expect(SessionWire.status(SessionWire.statusToWire(status)), status);
      }
      expect(SessionWire.status('NONE'), MembershipStatus.none);
      expect(SessionWire.status('REMOVED'), MembershipStatus.removed);
    });

    test('an unknown or wrongly cased value is an error, not a default', () {
      for (final value in ['', 'resident', 'Admin', 'OWNER', 'GUEST']) {
        expect(
          () => SessionWire.role(value),
          throwsA(isA<UnknownWireValueException>()),
          reason: value,
        );
      }
      for (final value in ['', 'approved', 'MAYBE', 'null']) {
        expect(
          () => SessionWire.status(value),
          throwsA(isA<UnknownWireValueException>()),
          reason: value,
        );
      }
    });
  });

  group('userFromSessionRow', () {
    test('builds the AppUser from the row and the Auth email', () {
      expect(
        userFromSessionRow(_row(), _authUser),
        const AppUser(
          id: 'u-1',
          fullName: 'Noa Levi',
          email: 'noa@example.com',
          role: UserRole.resident,
          membershipStatus: MembershipStatus.approved,
          communityId: 'c-1',
        ),
      );
    });

    test('no active membership: null role is resident, null community is '
        'none, status NONE', () {
      final user = userFromSessionRow(
        _row(community: null, role: null, status: 'NONE'),
        _authUser,
      );
      expect(user.role, UserRole.resident);
      expect(user.communityId, isNull);
      expect(user.membershipStatus, MembershipStatus.none);
    });

    test('a null status, an unknown value or another user is refused', () {
      expect(
        () => userFromSessionRow(_row(status: null), _authUser),
        throwsA(isA<UnknownWireValueException>()),
      );
      expect(
        () => userFromSessionRow(_row(role: 'KING'), _authUser),
        throwsA(isA<UnknownWireValueException>()),
      );
      expect(
        () => userFromSessionRow(_row(userId: 'u-2'), _authUser),
        throwsA(
          anyOf(isA<FormatException>(), isA<SessionUserMismatchException>()),
        ),
      );
    });
  });

  group('MySessionRow.fromJson', () {
    test('reads the five columns of get_my_session()', () {
      final row = MySessionRow.fromJson({
        'user_id': 'u-1',
        'full_name': 'Noa Levi',
        'community_id': null,
        'role': null,
        'membership_status': 'NONE',
      });
      expect(row.userId, 'u-1');
      expect(row.communityId, isNull);
      expect(row.role, isNull);
      expect(row.membershipStatus, 'NONE');
    });

    test('a missing id or a field of the wrong type is a FormatException', () {
      expect(
        () => MySessionRow.fromJson({'full_name': 'x'}),
        throwsFormatException,
      );
      expect(
        () => MySessionRow.fromJson({'user_id': 'u-1', 'role': 3}),
        throwsFormatException,
      );
    });
  });
}
