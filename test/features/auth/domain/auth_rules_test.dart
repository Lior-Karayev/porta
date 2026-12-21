import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/auth_rules.dart';

void main() {
  group('AuthRules.isPlausibleEmail', () {
    test('accepts ordinary addresses, also with spaces around', () {
      for (final email in [
        'a@b.co',
        'noa.levi@example.com',
        'resident@porta.local',
        '  noa@example.com  ',
        'a+tag@sub.example.org',
      ]) {
        expect(AuthRules.isPlausibleEmail(email), isTrue, reason: email);
      }
    });

    test('rejects text that is not shaped like an address', () {
      for (final email in [
        '',
        '   ',
        'noa',
        'noa@',
        '@example.com',
        'noa@example',
        'no a@example.com',
        'noa@exa mple.com',
        'noa@@example.com',
      ]) {
        expect(AuthRules.isPlausibleEmail(email), isFalse, reason: email);
      }
    });
  });

  group('AuthRules.isSessionExpired (AC-14.16)', () {
    final start = DateTime.utc(2026, 12, 1);

    test('29 days and exactly 30 days are not expired', () {
      for (final days in [0, 1, 29, 30]) {
        expect(
          AuthRules.isSessionExpired(
            lastAuthenticatedAt: start,
            now: start.add(Duration(days: days)),
          ),
          isFalse,
          reason: '$days days',
        );
      }
    });

    test('30 days and one second is expired', () {
      expect(
        AuthRules.isSessionExpired(
          lastAuthenticatedAt: start,
          now: start.add(const Duration(days: 30, seconds: 1)),
        ),
        isTrue,
      );
    });
  });

  test('the limits are the FR-01 / NFR-08 values', () {
    expect(AuthRules.minPasswordLength, 8);
    expect(AuthRules.fullNameMaxLength, 80);
    // Length is counted in code points, like `char_length` in the database
    // (QA136-09): an emoji is one character, although Dart's `length` says 2.
    expect(AuthRules.fullNameLength('Noa'), 3);
    expect(AuthRules.fullNameLength('\u{1F600}' * 40), 40);
    expect('\u{1F600}' * 40, hasLength(80));
    expect(AuthRules.fullNameLength('\u05E0\u05D5\u05E2\u05D4'), 4);
    expect(AuthRules.sessionMaxIdle, const Duration(days: 30));
  });

  group('AppUser', () {
    const resident = AppUser(
      id: 'u1',
      fullName: 'Noa',
      email: 'noa@example.com',
      role: UserRole.resident,
      membershipStatus: MembershipStatus.approved,
      communityId: 'c1',
    );

    test('only an approved resident is an approved resident', () {
      expect(resident.isApprovedResident, isTrue);
      const admin = AppUser(
        id: 'u2',
        fullName: 'A',
        email: 'a@b.co',
        role: UserRole.admin,
        membershipStatus: MembershipStatus.approved,
      );
      expect(admin.isApprovedResident, isFalse);
      for (final status in MembershipStatus.values.where(
        (s) => s != MembershipStatus.approved,
      )) {
        final other = AppUser(
          id: 'u3',
          fullName: 'B',
          email: 'b@b.co',
          role: UserRole.resident,
          membershipStatus: status,
        );
        expect(other.isApprovedResident, isFalse, reason: status.name);
      }
    });

    test('has value equality and the session shortcuts work', () {
      const same = AppUser(
        id: 'u1',
        fullName: 'Noa',
        email: 'noa@example.com',
        role: UserRole.resident,
        membershipStatus: MembershipStatus.approved,
        communityId: 'c1',
      );
      expect(resident, same);
      expect(resident.hashCode, same.hashCode);
      final session = AuthSession(
        user: resident,
        lastAuthenticatedAt: DateTime.utc(2026),
      );
      expect(session.userId, 'u1');
      expect(session.role, UserRole.resident);
      expect(session.membershipStatus, MembershipStatus.approved);
      expect(session.communityId, 'c1');
    });
  });

  test('every auth failure has a stable code', () {
    expect(const InvalidCredentialsFailure().code, 'auth-invalid-credentials');
    expect(const EmailAlreadyUsedFailure().code, 'auth-email-already-used');
    expect(
      const InvalidInputFailure({AuthInputField.email}).code,
      'auth-invalid-input',
    );
    expect(const AuthUnavailableFailure().code, 'auth-unavailable');
  });
}
