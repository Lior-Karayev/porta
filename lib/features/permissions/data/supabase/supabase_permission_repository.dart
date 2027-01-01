import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/domain/app_user.dart';
import '../../domain/permission.dart';
import '../../domain/permission_failure.dart';
import '../../domain/permission_repository.dart';
import '../../domain/permission_view.dart';
import '../permission_view_json.dart';

/// Creates, reads, suspends, resumes and cancels the signed-in resident's
/// one-time permissions on the server (P-F02.2 and P-F02.3, CONTRACTS.md §16.4
/// and §16.5).
///
/// The server finds the resident and the community from the session, checks
/// every rule again and computes what is shown (FD-02.01, FD-02.17). This
/// class only sends the values and translates the answer.
///
/// It never answers from the saved copy: S-05 reads a permission again before
/// it shares it, and that answer must be current.
///
/// Recurring permissions come with P-F02.4. `PermissionFeatureSet.oneTimeOnly`
/// hides them on the screens; a call here fails without a request.
class SupabasePermissionRepository implements PermissionRepository {
  /// Creates the repository over the app's one [client]. [currentUser] returns
  /// the signed-in user, or null.
  SupabasePermissionRepository(
    SupabaseClient client, {
    required AppUser? Function() currentUser,
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         (function, params) => client.rpc<dynamic>(function, params: params),
         currentUser: currentUser,
         timeout: timeout,
       );

  /// Creates the repository over [call], which performs one server function
  /// with its parameters; a test passes a fake instead of a client.
  const SupabasePermissionRepository.withCall(
    this._call, {
    required this._currentUser,
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function(String function, Map<String, dynamic>? params)
  _call;
  final AppUser? Function() _currentUser;

  /// How long a call may take before it counts as a failure.
  final Duration timeout;

  /// The SQLSTATE of a deadlock. The server stored nothing, and the same
  /// request may be sent again (CONTRACTS.md §16.4).
  static const _deadlock = '40P01';

  @override
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  }) => _ask('create_one_time_permission', _view, {
    'p_create_request_id': clientRequestId,
    'p_guest_name': input.guestName,
    'p_gate_id': input.gateId,
    'p_valid_from': input.validFrom.toUtc().toIso8601String(),
    'p_valid_until': input.validUntil.toUtc().toIso8601String(),
    'p_max_openings': input.maxOpenings,
    'p_notify_on_entry': input.notifyOnEntry,
    'p_created_via': wireName(input.createdVia),
    'p_from_draft': input.fromDraft,
  });

  @override
  Future<List<PermissionView>> listMyPermissions() =>
      _ask('list_my_permissions', (answer) {
        if (answer is! List) throw const FormatException('expected an array');
        return [for (final item in answer) _view(item)];
      });

  @override
  Future<PermissionView> getPermission(String permissionId) =>
      _ask('get_permission', _view, {'p_permission_id': permissionId});

  @override
  Future<PermissionView> createRecurringPermission({
    required NewRecurringPermission input,
    required String clientRequestId,
  }) => Future.error(
    const PermissionUnavailableFailure(detail: 'not on the server yet'),
  );

  @override
  Future<PermissionView> suspendPermission(String permissionId) =>
      _ask('suspend_permission', _view, {'p_permission_id': permissionId});

  @override
  Future<PermissionView> resumePermission(String permissionId) =>
      _ask('resume_permission', _view, {'p_permission_id': permissionId});

  @override
  Future<PermissionView> cancelPermission(String permissionId) =>
      _ask('cancel_permission', _view, {'p_permission_id': permissionId});

  @override
  Future<PermissionView> setNotifyOnEntry(String permissionId, bool notify) =>
      _ask('set_notify_on_entry', _view, {
        'p_permission_id': permissionId,
        'p_on': notify,
      });

  static PermissionView _view(dynamic answer) {
    if (answer is Map<String, dynamic>) return permissionViewFromJson(answer);
    throw const FormatException('expected an object');
  }

  /// Calls [function] and reads its answer with [read]. Every failure is a
  /// [PermissionFailure].
  Future<T> _ask<T>(
    String function,
    T Function(dynamic answer) read, [
    Map<String, dynamic>? params,
  ]) async {
    // Fast feedback, and no request for a signed-out user. The server decides.
    if (!(_currentUser()?.isApprovedResident ?? false)) {
      throw const PermissionNotAllowedFailure();
    }
    try {
      return read(await _send(function, params));
    } on PostgrestException catch (error) {
      throw _failure(error);
    } on Object catch (error) {
      // Offline, timeout or an answer the app does not understand. Only the
      // type is kept: the text could repeat a guest's name.
      throw PermissionUnavailableFailure(
        detail: '${error.runtimeType}',
        maybeStored: !_wasNotSent(error),
      );
    }
  }

  /// Whether [error] proves that no connection was made, so the request never
  /// left the phone. The HTTP client has no type for it, only these texts of
  /// the operating system. Everything else, a timeout too, may have reached the
  /// server.
  static bool _wasNotSent(Object error) {
    final text = '$error';
    return text.contains('Failed host lookup') ||
        text.contains('Network is unreachable') ||
        text.contains('Connection refused');
  }

  /// Sends the call, and sends it once more after a deadlock.
  Future<dynamic> _send(String function, Map<String, dynamic>? params) async {
    try {
      return await _call(function, params).timeout(timeout);
    } on PostgrestException catch (error) {
      if (error.code != _deadlock) rethrow;
      return _call(function, params).timeout(timeout);
    }
  }

  /// A registered refusal is SQLSTATE P0001 with the code as the message
  /// (CONTRACTS.md §7.1). Anything else is an unknown server error.
  static PermissionFailure _failure(PostgrestException error) {
    if (error.code == 'P0001') {
      switch (error.message) {
        case 'permission-not-allowed':
          return const PermissionNotAllowedFailure();
        case 'permission-not-found':
          return const PermissionNotFoundFailure();
        case 'permission-invalid-transition':
          return const PermissionInvalidTransitionFailure();
        case 'permission-request-reused':
          return const PermissionRequestReusedFailure();
        case 'permission-invalid':
          // The server does not say which field is wrong (Q-F022-1).
          return const PermissionValidationFailure([]);
      }
    }
    // It can also be the answer of a gateway that lost the server's answer.
    return PermissionUnavailableFailure(
      detail: 'PostgrestException ${error.code}',
      maybeStored: true,
    );
  }
}
