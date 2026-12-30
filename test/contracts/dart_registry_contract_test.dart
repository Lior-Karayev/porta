// Dart side of the error-code and enum registry contract (K11, K9; INF #77).
//
// `error_registry_contract_test.dart` checks the fixtures and the SQL test
// without importing app code. This test imports the app code and checks it
// against the same fixtures, `test/fixtures/error_codes.json` and
// `test/fixtures/enums.json`, so a renamed enum value or failure code in Dart
// fails here and not at run time against the server.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/errors/app_failure.dart';
import 'package:porta/features/auth/data/supabase/auth_error_mapper.dart';
import 'package:porta/features/auth/data/supabase/recovery_error_mapper.dart';
import 'package:porta/features/auth/data/supabase/session_row_mapper.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/domain/device_registry.dart';
import 'package:porta/features/activity/domain/notification_settings_failure.dart';
import 'package:porta/features/ai_draft/domain/draft_repository.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _load(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// The `dart` value names of the fixture enum called [name].
List<String> _dartNames(Map<String, dynamic> fixture, String name) {
  final entry = (fixture['enums'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((e) => e['name'] == name);
  return [
    for (final v in (entry['values'] as List).cast<Map<String, dynamic>>())
      v['dart'] as String,
  ];
}

/// The Dart name of a SQL value: `ONE_TIME` is `oneTime` (CONTRACTS.md §7.2).
String _lowerCamel(String sql) => sql.toLowerCase().replaceAllMapped(
  RegExp('_([a-z])'),
  (m) => m.group(1)!.toUpperCase(),
);

void main() {
  final enums = _load('test/fixtures/enums.json');
  final codes = (_load('test/fixtures/error_codes.json')['codes'] as List)
      .cast<Map<String, dynamic>>();

  group('enums.json against the Dart enums (C9 casing rule)', () {
    test('UserRole has exactly the membership_role values', () {
      expect(
        UserRole.values.map((v) => v.name).toList(),
        _dartNames(enums, 'membership_role'),
      );
    });

    test(
      'MembershipStatus has exactly the session_membership_status values',
      () {
        // The session value includes `none`; the stored column does not.
        expect(
          MembershipStatus.values.map((v) => v.name).toSet(),
          _dartNames(enums, 'session_membership_status').toSet(),
        );
      },
    );

    test('the stored membership_status is the session one without `none`', () {
      expect(
        _dartNames(enums, 'membership_status').toSet(),
        MembershipStatus.values.map((v) => v.name).toSet().difference({'none'}),
      );
    });

    test('AccessChannel and AccessResult have exactly the stored values', () {
      expect(
        AccessChannel.values.map((v) => v.name).toList(),
        _dartNames(enums, 'access_event_channel'),
      );
      expect(
        AccessResult.values.map((v) => v.name).toList(),
        _dartNames(enums, 'access_event_result'),
      );
    });

    test('the permission enums have exactly the server values', () {
      expect(
        PermissionType.values.map((v) => v.name).toList(),
        _dartNames(enums, 'permission_type'),
      );
      expect(
        PermissionStoredStatus.values.map((v) => v.name).toList(),
        _dartNames(enums, 'permission_stored_status'),
      );
      expect(
        PermissionCreatedVia.values.map((v) => v.name).toList(),
        _dartNames(enums, 'permission_created_via'),
      );
      expect(
        PermissionStatus.values.map((v) => v.name).toList(),
        _dartNames(enums, 'permission_status'),
      );
    });

    test('the Dart name of every value is the SQL value in lowerCamelCase', () {
      for (final e in (enums['enums'] as List).cast<Map<String, dynamic>>()) {
        for (final v in (e['values'] as List).cast<Map<String, dynamic>>()) {
          expect(v['dart'], _lowerCamel(v['sql'] as String));
        }
      }
    });
  });

  group('error_codes.json against the client failures', () {
    // Every client-status code is created with one failure class; the code the
    // failure carries must be the registered string, exactly.
    final created = <String, AppFailure>{
      'auth-invalid-credentials': const InvalidCredentialsFailure(),
      'auth-email-already-used': const EmailAlreadyUsedFailure(),
      'auth-invalid-input': const InvalidInputFailure({AuthInputField.email}),
      'auth-unavailable': const AuthUnavailableFailure(),
      'auth-signup-confirmation-pending': const SignUpPendingConfirmation(),
      'auth-recovery-link-expired': const AuthRecoveryLinkFailure(),
      'auth-rate-limited': const AuthRateLimitedFailure(),
      'draft-storage': const DraftStorageFailure(),
      // The gate adapter creates the base class with this code;
      // supabase_gate_repository_test.dart checks that it does.
      'gates-unavailable': const AppFailure('gates-unavailable'),
      'community-join-blocked': const JoinBlockedFailure(),
      'community-unavailable': const CommunityUnavailableFailure(),
      'invitation-unavailable': const InvitationUnavailableFailure(),
      'permission-unavailable': const PermissionUnavailableFailure(),
      'activity-not-allowed': const AccessEventsNotAllowedFailure(),
      'activity-unavailable': const AccessEventsUnavailableFailure(),
      'device-not-allowed': const DeviceNotAllowedFailure(),
      'device-registry-unavailable': const DeviceRegistryUnavailableFailure(),
      'notification-settings-not-allowed':
          const NotificationSettingsNotAllowedFailure(),
      'notification-settings-unavailable':
          const NotificationSettingsUnavailableFailure(),
    };

    test('every client code in the fixture has a failure class here', () {
      final clientCodes = {
        for (final c in codes.where((c) => c['status'] == 'client'))
          c['code'] as String,
      };
      expect(created.keys.toSet(), clientCodes);
    });

    test('each failure carries exactly its registered code', () {
      for (final entry in created.entries) {
        expect(entry.value.code, entry.key);
      }
    });

    test('invitation-not-owner, which link_for() raises, is the client code '
        'too', () {
      final raised = {
        for (final c in codes.where((c) => c['status'] == 'raised'))
          c['code'] as String,
      };
      expect(raised, contains(const InvitationNotOwnerFailure().code));
    });

    test('the permission codes the server raises are the client codes too', () {
      final raised = {
        for (final c in codes.where((c) => c['status'] == 'raised'))
          c['code'] as String,
      };
      const failures = <PermissionFailure>[
        PermissionValidationFailure([]),
        PermissionNotAllowedFailure(),
        PermissionNotFoundFailure(),
        PermissionRequestReusedFailure(),
        PermissionInvalidTransitionFailure(),
      ];
      for (final failure in failures) {
        expect(raised, contains(failure.code));
      }
    });

    test('a failure keeps developer detail out of its code', () {
      const failure = AuthUnavailableFailure(detail: 'AuthRetryableFetch 503');
      expect(failure.code, 'auth-unavailable');
      expect(failure.detail, 'AuthRetryableFetch 503');
    });
  });

  group('SessionWire (the C9 mapper) against enums.json', () {
    List<Map<String, dynamic>> values(String name) =>
        ((enums['enums'] as List).cast<Map<String, dynamic>>().firstWhere(
                  (e) => e['name'] == name,
                )['values']
                as List)
            .cast<Map<String, dynamic>>();

    test('every membership_role value maps to its Dart name and back', () {
      for (final v in values('membership_role')) {
        final role = SessionWire.role(v['sql'] as String);
        expect(role.name, v['dart']);
        expect(SessionWire.roleToWire(role), v['sql']);
      }
    });

    test('every session_membership_status value maps and round-trips', () {
      for (final v in values('session_membership_status')) {
        final status = SessionWire.status(v['sql'] as String);
        expect(status.name, v['dart']);
        expect(SessionWire.statusToWire(status), v['sql']);
      }
    });

    test('the stored membership_status values are all accepted too', () {
      for (final v in values('membership_status')) {
        expect(SessionWire.status(v['sql'] as String).name, v['dart']);
      }
    });

    test('NONE is a session value only: it is not a role', () {
      expect(
        () => SessionWire.role('NONE'),
        throwsA(isA<UnknownWireValueException>()),
      );
    });

    test('an unknown or wrongly cased value is an error, never a default', () {
      for (final bad in ['', 'resident', 'Admin', 'OWNER', 'APPROVED ']) {
        expect(
          () => SessionWire.role(bad),
          throwsA(isA<UnknownWireValueException>()),
          reason: 'role $bad',
        );
      }
      for (final bad in ['', 'approved', 'Pending', 'ACTIVE', 'NONE ']) {
        expect(
          () => SessionWire.status(bad),
          throwsA(isA<UnknownWireValueException>()),
          reason: 'status $bad',
        );
      }
    });
  });

  group('mapAuthError against error_codes.json', () {
    final clientCodes = {
      for (final c in codes.where((c) => c['status'] == 'client'))
        c['code'] as String,
    };

    AuthApiException api(String? code, {String status = '400'}) =>
        AuthApiException('server text', statusCode: status, code: code);

    test('every code the mapper can produce is a registered client code', () {
      final produced = <Object>[
        api('invalid_credentials'),
        api('user_already_exists', status: '422'),
        api('email_exists', status: '422'),
        api('weak_password', status: '422'),
        api('email_address_invalid', status: '422'),
        AuthWeakPasswordException(
          message: 'weak',
          statusCode: '422',
          reasons: const ['length'],
        ),
        api('over_request_rate_limit', status: '429'),
        api('unknown_new_code', status: '422'),
        api(null, status: '500'),
        AuthRetryableFetchException(),
        StateError('not an auth error'),
      ].map((e) => mapAuthError(e).code);
      for (final code in produced) {
        expect(clientCodes, contains(code), reason: code);
      }
    });

    test('each registered auth-* code is reachable through the mapper', () {
      final reached = {
        mapAuthError(api('invalid_credentials')).code,
        mapAuthError(api('email_exists', status: '422')).code,
        mapAuthError(api('weak_password', status: '422')).code,
        mapAuthError(api('anything_else')).code,
      };
      // The two recovery codes come from the recovery mapper (K11, 8.4).
      // The pending-confirmation outcome is created by the repository from a
      // sign-up answer without a session, not by an error mapping (#210).
      reached
        ..add(const SignUpPendingConfirmation().code)
        ..add(mapRecoveryError(api(null), RecoveryStep.link)!.code)
        ..add(
          mapRecoveryError(
            api('over_request_rate_limit', status: '429'),
            RecoveryStep.request,
          )!.code,
        );
      expect(reached, clientCodes.where((c) => c.startsWith('auth-')).toSet());
    });

    test('sign-in and sign-up rate limits stay auth-unavailable (8.2)', () {
      expect(
        mapAuthError(api('over_request_rate_limit', status: '429')).code,
        'auth-unavailable',
      );
    });

    test('every code the recovery mapper can produce is registered', () {
      final answers = <Object>[
        api('over_email_send_rate_limit', status: '429'),
        api('over_request_rate_limit', status: '429'),
        api('email_address_invalid'),
        api('email_address_not_authorized'),
        api('unexpected_failure', status: '500'),
        api('weak_password', status: '422'),
        api('session_not_found', status: '403'),
        api('flow_state_expired'),
        api('brand_new_code', status: '418'),
        AuthRetryableFetchException(),
        StateError('not an auth error'),
      ];
      for (final step in RecoveryStep.values) {
        for (final answer in answers) {
          final code = mapRecoveryError(answer, step)?.code;
          if (code != null) {
            expect(clientCodes, contains(code), reason: '$step $answer');
          }
        }
      }
    });

    test('an unknown answer is auth-unavailable and keeps its text out of '
        'the code, as the registry convention says', () {
      final failure = mapAuthError(api('brand_new_code', status: '418'));
      expect(failure.code, 'auth-unavailable');
      expect(failure.code, isNot(contains('brand_new_code')));
    });
  });
}
