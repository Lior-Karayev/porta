import '../../permissions/domain/permission_status.dart';

/// Whether the invitation of a permission with [status] may be shared, copied
/// or shown as a QR code (P-F03 §10, Master S-04).
///
/// Only active and scheduled permissions can be shared: a suspended,
/// expired, exhausted or cancelled permission would only lead the guest to a
/// refusal.
bool canShareInvitation(PermissionStatus status) =>
    status == PermissionStatus.active || status == PermissionStatus.scheduled;
