import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/time/clock.dart';
import '../../../auth/domain/app_user.dart';
import '../../../permissions/domain/permission_failure.dart';
import '../../../permissions/domain/permission_repository.dart';
import '../../domain/invitation.dart';
import '../../domain/invitation_failure.dart';
import '../../domain/invitation_repository.dart';
import '../../domain/invitation_token.dart';

/// **Demo-only** [InvitationRepository] that keeps invitations in the app's
/// private storage (`shared_preferences`), with no network (P-F03 §11,
/// PD-F03-4, D-53).
///
/// On the server, `create_invitation` makes the invitation inside P-F02's
/// create transaction. This stand-in imitates it so S-05 can be shown before
/// the backend exists:
///
/// - **One invitation per permission.** The first [linkFor] call for a
///   permission creates its invitation; every later call returns the same
///   link (unique on `permissionId`, AC-05.5). Calls run one after another
///   ([_serialized]), so two taps at once cannot create two invitations.
/// - **Owner only (FR-15, AC-05.7).** The permission is read through
///   [PermissionRepository], which only returns the signed-in resident's own
///   permissions. Anyone else gets [InvitationNotOwnerFailure].
/// - **Token handling (NFR-05).** The token comes from `Random.secure()`
///   (32 bytes). Only its SHA-256 digest and the owner's link are stored,
///   and the token is never logged or printed.
///
/// **Not security.** A user who controls the device can read this storage.
/// It only runs in development and demo builds (the composition root
/// refuses a production build, AC-14.17).
class LocalInvitationRepository implements InvitationRepository {
  /// Creates the repository.
  ///
  /// [currentUser] returns the signed-in user, or null. [permissions] checks
  /// that the permission exists and belongs to that user. [inviteBaseUrl] is
  /// the guest page address the token is appended to. Tests pass [random]
  /// and [newId] to get predictable tokens and IDs.
  LocalInvitationRepository({
    required this._storage,
    required this._clock,
    required this._currentUser,
    required this._permissions,
    this._inviteBaseUrl = demoInviteBaseUrl,
    Random? random,
    this._newId = newClientRequestId,
  }) : _random = random ?? Random.secure();

  /// The guest page address used by the demo. `.example` is a reserved
  /// domain that never belongs to anyone, so a demo link cannot reach a real
  /// site. The real host is chosen with the guest page (Q-15, D-35).
  static const String demoInviteBaseUrl = 'https://porta.example/i/';

  /// The version of the stored record format. Records with another version
  /// are skipped.
  static const int schemaVersion = 1;

  final SharedPreferences _storage;
  final Clock _clock;
  final AppUser? Function() _currentUser;
  final PermissionRepository _permissions;
  final String _inviteBaseUrl;
  final Random _random;
  final String Function() _newId;

  // The end of the queue of running calls; see [_serialized].
  Future<void> _queue = Future<void>.value();

  static String _key(String ownerUserId) => 'porta.invitations.$ownerUserId';

  @override
  Future<String> linkFor(String permissionId) => _serialized(() async {
    final user = _currentUser();
    if (user == null) throw const InvitationNotOwnerFailure();
    await _requireOwnPermission(user, permissionId);
    final invitations = _read(user.id);
    final existing = invitations[permissionId];
    if (existing != null) return existing.linkForOwner;
    final created = _create(permissionId);
    invitations[permissionId] = created;
    await _write(user.id, invitations);
    return created.linkForOwner;
  });

  /// The stored invitation of [permissionId], or null. For tests only: the
  /// app contract never exposes a token digest.
  Invitation? storedInvitationFor(String ownerUserId, String permissionId) =>
      _read(ownerUserId)[permissionId];

  /// Imitates the server's `create_invitation`: a new token, its digest and
  /// the owner's link. The token itself lives only inside the link.
  Invitation _create(String permissionId) {
    final token = generateInvitationToken(_random);
    return Invitation(
      id: _newId(),
      permissionId: permissionId,
      tokenDigest: invitationTokenDigest(token),
      linkForOwner: invitationLink(_inviteBaseUrl, token),
      createdAt: _clock.now().toUtc(),
    );
  }

  /// Throws [InvitationNotOwnerFailure] unless [permissionId] is one of
  /// [user]'s own permissions.
  Future<void> _requireOwnPermission(AppUser user, String permissionId) async {
    try {
      final view = await _permissions.getPermission(permissionId);
      if (view.permission.residentId != user.id) {
        throw const InvitationNotOwnerFailure();
      }
    } on PermissionNotFoundFailure {
      // Unknown, or another resident's permission: the same answer, so the
      // permission's existence is not revealed (FR-15).
      throw const InvitationNotOwnerFailure();
    } on PermissionNotAllowedFailure {
      // Administrators and residents who are not approved (AC-05.7).
      throw const InvitationNotOwnerFailure();
    } on PermissionUnavailableFailure catch (failure) {
      throw InvitationUnavailableFailure(detail: failure.code);
    }
  }

  /// Each call waits for the previous one, so two calls can never create
  /// two invitations for one permission. A failure does not block the next.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  // --- storage -------------------------------------------------------------

  /// The owner's invitations by permission ID. Unreadable records are
  /// skipped, so damaged data never blocks the resident.
  Map<String, Invitation> _read(String ownerUserId) {
    final String? text;
    try {
      text = _storage.getString(_key(ownerUserId));
    } on Object catch (e) {
      throw InvitationUnavailableFailure(detail: e.runtimeType.toString());
    }
    if (text == null) return {};
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return {};
    }
    if (decoded is! List) return {};
    final result = <String, Invitation>{};
    for (final item in decoded) {
      final invitation = _decode(item);
      if (invitation != null) result[invitation.permissionId] = invitation;
    }
    return result;
  }

  Future<void> _write(
    String ownerUserId,
    Map<String, Invitation> invitations,
  ) async {
    final bool saved;
    try {
      saved = await _storage.setString(
        _key(ownerUserId),
        jsonEncode([for (final item in invitations.values) _encode(item)]),
      );
    } on Object catch (e) {
      throw InvitationUnavailableFailure(detail: e.runtimeType.toString());
    }
    if (!saved) {
      throw const InvitationUnavailableFailure(detail: 'setString false');
    }
  }

  static Map<String, Object?> _encode(Invitation invitation) => {
    'v': schemaVersion,
    'id': invitation.id,
    'permissionId': invitation.permissionId,
    'tokenDigest': invitation.tokenDigest,
    'linkForOwner': invitation.linkForOwner,
    'createdAt': invitation.createdAt.toIso8601String(),
  };

  static Invitation? _decode(Object? item) {
    if (item is! Map || item['v'] != schemaVersion) return null;
    final id = item['id'];
    final permissionId = item['permissionId'];
    final digest = item['tokenDigest'];
    final link = item['linkForOwner'];
    final createdAt = DateTime.tryParse('${item['createdAt']}');
    if (id is! String ||
        permissionId is! String ||
        digest is! String ||
        link is! String ||
        createdAt == null) {
      return null;
    }
    return Invitation(
      id: id,
      permissionId: permissionId,
      tokenDigest: digest,
      linkForOwner: link,
      createdAt: createdAt,
    );
  }
}
