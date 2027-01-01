import 'dart:async';

import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_repository.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

/// A one-time permission of the demo resident, valid on 15 Dec 2026 from 08:00
/// to 14:00 UTC, seen at 09:00.
PermissionView sampleView({
  String id = 'perm-1',
  String guestName = 'Noa',
  String residentId = 'user-resident',
  String communityId = 'community-demo',
}) {
  final now = DateTime.utc(2026, 12, 15, 9);
  return PermissionView.at(
    Permission(
      id: id,
      residentId: residentId,
      communityId: communityId,
      gateId: 'gate-main',
      guestName: guestName,
      type: PermissionType.oneTime,
      validFrom: DateTime.utc(2026, 12, 15, 8),
      validUntil: DateTime.utc(2026, 12, 15, 14),
      maxOpenings: 2,
      usedOpenings: 1,
      storedStatus: PermissionStoredStatus.active,
      notifyOnEntry: true,
      createdVia: PermissionCreatedVia.aiDraft,
      createRequestId: 'request-$id',
      createdAt: now,
      updatedAt: now,
    ),
    now,
  );
}

/// Stands in for the server functions of P-F02.2 and P-F02.3: it returns
/// [views], or fails every call with [failWith]. Any other method is an error in
/// the test.
class FakeServerPermissions implements PermissionRepository {
  /// Creates the fake with its [views].
  FakeServerPermissions(this.views);

  /// The permissions the server has.
  List<PermissionView> views;

  /// What every call fails with, or null.
  PermissionFailure? failWith;

  @override
  Future<List<PermissionView>> listMyPermissions() async {
    if (failWith case final failure?) throw failure;
    return views;
  }

  @override
  Future<PermissionView> getPermission(String permissionId) async {
    if (failWith case final failure?) throw failure;
    return views.singleWhere((view) => view.id == permissionId);
  }

  /// What a change of the entry notification fails with, or null. With
  /// [notifyIsStored] the change is stored first, as when only the answer is
  /// lost.
  PermissionFailure? notifyFailWith;

  /// Whether a change that fails with [notifyFailWith] was stored.
  bool notifyIsStored = false;

  /// The values that changes of the entry notification asked for, in order.
  final notifyCalls = <bool>[];

  @override
  Future<PermissionView> setNotifyOnEntry(
    String permissionId,
    bool notify,
  ) async {
    notifyCalls.add(notify);
    if (failWith case final failure?) throw failure;
    final failure = notifyFailWith;
    if (failure == null || notifyIsStored) {
      views = [
        for (final view in views)
          view.id == permissionId
              ? PermissionView.at(
                  view.permission.withNotifyOnEntry(
                    notify,
                    updatedAt: view.serverTime,
                  ),
                  view.serverTime,
                )
              : view,
      ];
    }
    if (failure != null) throw failure;
    return getPermission(permissionId);
  }

  /// What a lifecycle action fails with, or null. With [actionIsStored] the
  /// change is stored first, as when only the answer is lost.
  PermissionFailure? actionFailWith;

  /// Whether an action that fails with [actionFailWith] was stored.
  bool actionIsStored = false;

  /// Whether the connection is gone after the next action: [failWith] is then
  /// set, so the read after it fails too.
  bool offlineAfterAction = false;

  /// How often suspend, resume or cancel was called.
  int lifecycleCalls = 0;

  @override
  Future<PermissionView> suspendPermission(String permissionId) =>
      _change(permissionId, PermissionStoredStatus.suspended);

  @override
  Future<PermissionView> resumePermission(String permissionId) =>
      _change(permissionId, PermissionStoredStatus.active);

  @override
  Future<PermissionView> cancelPermission(String permissionId) =>
      _change(permissionId, PermissionStoredStatus.cancelled);

  Future<PermissionView> _change(
    String permissionId,
    PermissionStoredStatus status,
  ) async {
    lifecycleCalls++;
    if (failWith case final failure?) throw failure;
    final failure = actionFailWith;
    if (failure == null || actionIsStored) store(permissionId, status);
    if (offlineAfterAction) failWith = const PermissionUnavailableFailure();
    if (failure != null) throw failure;
    return views.singleWhere((view) => view.id == permissionId);
  }

  /// Gives the permission the stored [status], as another device would.
  void store(String permissionId, PermissionStoredStatus status) {
    views = [
      for (final view in views)
        view.id == permissionId ? _withStatus(view, status) : view,
    ];
  }

  static PermissionView _withStatus(
    PermissionView view,
    PermissionStoredStatus status,
  ) => PermissionView.at(
    view.permission.withStoredStatus(status, updatedAt: view.serverTime),
    view.serverTime,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records every one-time create and fails it: by default the way the server
/// refuses, with the code only.
class RefusingServer extends FakeServerPermissions {
  /// Creates the fake that fails every create with [failure].
  RefusingServer([this.failure = const PermissionValidationFailure([])])
    : super([]);

  /// What a create fails with.
  final PermissionFailure failure;

  /// The request IDs, in order.
  final requestIds = <String>[];

  /// The inputs, in order.
  final inputs = <NewOneTimePermission>[];

  @override
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  }) async {
    requestIds.add(clientRequestId);
    inputs.add(input);
    throw failure;
  }
}

/// Answers each list call when the test says so.
class SlowServer extends FakeServerPermissions {
  /// Creates the fake.
  SlowServer() : super([]);

  /// The calls, in order; complete one to answer it.
  final answers = <Completer<List<PermissionView>>>[];

  @override
  Future<List<PermissionView>> listMyPermissions() {
    final answer = Completer<List<PermissionView>>();
    answers.add(answer);
    return answer.future;
  }
}
