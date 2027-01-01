import 'permission_view.dart';

/// The last list the server returned, with what a screen needs to show it
/// without a connection (NFR-14, P-F02.2 §8 rule 9).
class SavedPermissionList {
  /// Creates the copy.
  const SavedPermissionList({
    required this.views,
    required this.timeZone,
    required this.gateNames,
    required this.savedAt,
  });

  /// The permissions, newest first. Their status is the one of [savedAt], not
  /// of now, so a screen must say when the list was saved.
  final List<PermissionView> views;

  /// The IANA time zone of the community, or null when it was not known.
  final String? timeZone;

  /// Gate names by gate ID.
  final Map<String, String> gateNames;

  /// When the list was loaded from the server.
  final DateTime savedAt;
}

/// Keeps one read-only copy of the signed-in resident's list.
///
/// No method throws: a copy that cannot be saved or read is the same as no
/// copy. The copy is never used to change or to share a permission.
abstract interface class SavedPermissions {
  /// Replaces the copy of the signed-in resident by [views], a complete
  /// answer of the server.
  Future<void> save({
    required List<PermissionView> views,
    required String? timeZone,
    required Map<String, String> gateNames,
  });

  /// Replaces one permission of the copy by [view], a newer answer of the
  /// server (P-F02.3 §8 rule 9).
  ///
  /// The time of the copy does not change, so the other permissions never look
  /// fresher than they are. Without a copy, or when the permission is not in
  /// it, nothing happens.
  Future<void> replace(PermissionView view);

  /// The copy of the signed-in resident in their community, or null.
  Future<SavedPermissionList?> read();

  /// Deletes the copy of the signed-in resident.
  Future<void> clear();
}
