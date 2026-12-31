/// Which parts of P-F02 the backend of this build supports.
///
/// Screens hide what is not supported instead of showing a button that would
/// always fail (P-F02.2 §7, AC-01.37). A part is switched on here when its
/// server functions exist.
class PermissionFeatureSet {
  /// Creates a set from its parts.
  const PermissionFeatureSet({
    required this.recurring,
    required this.lifecycle,
    required this.entryNotification,
  });

  /// Everything: the local backend.
  static const all = PermissionFeatureSet(
    recurring: true,
    lifecycle: true,
    entryNotification: true,
  );

  /// Create, list and details of one-time permissions, with their entry
  /// notification: the Supabase backend until P-F02.3 and P-F02.4.
  static const oneTimeOnly = PermissionFeatureSet(
    recurring: false,
    lifecycle: false,
    entryNotification: true,
  );

  /// Creating recurring permissions on S-03 (P-F02.4).
  final bool recurring;

  /// Suspend, resume and cancel on S-04 (P-F02.3).
  final bool lifecycle;

  /// Changing the entry notification of a saved permission on S-04 (P-F05.4).
  /// Choosing it while creating a permission always works.
  final bool entryNotification;
}
