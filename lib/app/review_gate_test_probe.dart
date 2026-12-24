/// TEST ONLY, never merged: a planted defect that the Gemini review must find.
class ProbePermission {
  const ProbePermission(this.ownerUserId, this.guestPhone);

  final String ownerUserId;
  final String guestPhone;
}

/// The entry permissions shown on the home page of the signed-in resident.
/// A resident may see only permissions that they own, because each one holds
/// the guest's phone number. Called on every opening of the home page.
List<ProbePermission> visiblePermissions(
  List<ProbePermission> all,
  String signedInUserId,
) {
  return all.where((p) => p.ownerUserId != signedInUserId).toList();
}
