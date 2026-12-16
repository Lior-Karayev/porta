import 'package:flutter/foundation.dart';

import '../../permissions/domain/permission_failure.dart';
import '../../permissions/domain/permission_repository.dart';
import '../../permissions/domain/permission_status.dart';
import '../../permissions/domain/permission_view.dart';
import '../domain/invitation_failure.dart';
import '../domain/invitation_repository.dart';
import '../domain/share_rules.dart';
import '../domain/share_service.dart';

/// Where S-05 is: preparing the link, ready, or unable to share.
enum ShareInvitationState {
  /// Reading the permission and its link.
  loading,

  /// The link is ready: Share, Copy link and Show QR are enabled.
  ready,

  /// The link could not be prepared (offline or a server error). Retry is
  /// offered and the actions stay disabled (AC-05.9).
  failed,

  /// The permission is not the caller's, or does not exist (FR-15).
  notAvailable,

  /// The permission was cancelled, so nothing may be shared (AC-05.13).
  cancelled,

  /// The permission is suspended, expired or exhausted, so sharing it would
  /// only lead the guest to a refusal.
  notShareable,
}

/// A one-line result of the last action, shown as text (NFR-15).
enum ShareNotice {
  /// The link is on the clipboard (AC-05.1).
  copied,

  /// The clipboard write failed; "Copied" is not shown (AC-05.12).
  copyFailed,

  /// The share sheet is not available; Copy link still works (AC-05.10).
  shareUnavailable,

  /// The permission's current status could not be checked, so nothing was
  /// shared.
  checkFailed,
}

/// The state and actions of S-05 Share invitation (P-F03 §10).
///
/// It reads the permission and the owner's link, then lets the resident
/// share the message, copy the link or show a QR code. Before every action
/// it reads the permission again: if it was cancelled meanwhile (for example
/// on another device), nothing is shared (AC-05.13).
class ShareInvitationController extends ChangeNotifier {
  /// Creates the controller for [permissionId]. Call [load] to start.
  ShareInvitationController({
    required this._invitations,
    required this._permissions,
    required this._shareService,
    required this.permissionId,
  });

  final InvitationRepository _invitations;
  final PermissionRepository _permissions;
  final ShareService _shareService;

  /// The permission whose invitation is shared.
  final String permissionId;

  ShareInvitationState _state = ShareInvitationState.loading;
  PermissionView? _view;
  String? _link;
  ShareNotice? _notice;
  bool _busy = false;
  bool _disposed = false;

  /// Where the screen is.
  ShareInvitationState get state => _state;

  /// The permission, once read.
  PermissionView? get view => _view;

  /// The invitation link, once read. Shown only to its owner.
  String? get link => _link;

  /// The result of the last action, or null.
  ShareNotice? get notice => _notice;

  /// Whether Share, Copy link and Show QR may be used now.
  bool get canAct => _state == ShareInvitationState.ready && !_busy;

  /// Reads the permission and its link. Also used by Retry.
  Future<void> load() async {
    _state = ShareInvitationState.loading;
    _notice = null;
    _notify();
    try {
      final view = await _permissions.getPermission(permissionId);
      _view = view;
      if (!canShareInvitation(view.status)) {
        _state = _blockedState(view.status);
        return;
      }
      _link = await _invitations.linkFor(permissionId);
      _state = ShareInvitationState.ready;
    } on PermissionNotFoundFailure {
      _state = ShareInvitationState.notAvailable;
    } on PermissionNotAllowedFailure {
      _state = ShareInvitationState.notAvailable;
    } on InvitationNotOwnerFailure {
      _state = ShareInvitationState.notAvailable;
    } on Object {
      // Offline or a server error: Retry is offered (AC-05.9).
      _state = ShareInvitationState.failed;
    } finally {
      _notify();
    }
  }

  /// Opens the native share sheet with [message] (AC-05.1). Closing the
  /// sheet without sending shows nothing (AC-05.11).
  Future<void> share(String message) => _run(() async {
    final outcome = await _shareService.share(message);
    if (outcome == ShareOutcome.unavailable) {
      _notice = ShareNotice.shareUnavailable;
    }
  });

  /// Puts the exact link on the clipboard and reports "Copied" only when
  /// the write succeeded (AC-05.1, AC-05.12).
  Future<void> copyLink() => _run(() async {
    final copied = await _shareService.copy(_link!);
    _notice = copied ? ShareNotice.copied : ShareNotice.copyFailed;
  });

  /// Checks that the permission can still be shared before the QR code is
  /// shown. Returns false when it may not be shown (AC-05.13).
  Future<bool> prepareQr() async {
    var allowed = false;
    await _run(() async => allowed = true);
    return allowed;
  }

  /// Runs [action] only if the permission can still be shared.
  Future<void> _run(Future<void> Function() action) async {
    if (!canAct) return;
    _busy = true;
    _notice = null;
    _notify();
    try {
      if (await _stillShareable()) await action();
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Reads the permission again. When its status no longer allows sharing,
  /// the screen moves to that state and nothing is shared.
  Future<bool> _stillShareable() async {
    try {
      final view = await _permissions.getPermission(permissionId);
      _view = view;
      if (canShareInvitation(view.status)) return true;
      _state = _blockedState(view.status);
      return false;
    } on Object {
      _notice = ShareNotice.checkFailed;
      return false;
    }
  }

  static ShareInvitationState _blockedState(PermissionStatus status) =>
      status == PermissionStatus.cancelled
      ? ShareInvitationState.cancelled
      : ShareInvitationState.notShareable;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
