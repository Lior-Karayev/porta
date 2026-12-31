import 'dart:async';

import 'package:porta/features/invitations/domain/guest_invitation.dart';
import 'package:porta/features/invitations/domain/guest_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';

/// The moment of the server's decision in the invented answers below.
final guestServerTime = DateTime.utc(2027, 1, 5, 10);

/// An invented invitation in [state]. The period is running for every state
/// except the two that wait for a window.
GuestInvitation guestInvitation(
  GuestInvitationState state, {
  Duration startsIn = const Duration(hours: 24),
  Duration endsIn = const Duration(hours: 2),
  String guestName = 'Noa',
}) {
  if (state == GuestInvitationState.invalidLink) {
    return const GuestInvitation.invalidLink();
  }
  final waits =
      state == GuestInvitationState.notStarted ||
      state == GuestInvitationState.outsideHours;
  final start = guestServerTime.add(startsIn);
  final end = start.add(const Duration(hours: 1));
  return GuestInvitation(
    state: state,
    details: GuestInvitationDetails(
      serverTime: guestServerTime,
      communityName: 'Porta Demo',
      gateName: 'Main gate',
      guestName: guestName,
      timeZone: 'Asia/Jerusalem',
      remainingOpenings: 2,
      validFrom: waits
          ? start
          : guestServerTime.subtract(const Duration(hours: 2)),
      validUntil: waits ? end : guestServerTime.add(endsIn),
      nextWindowStart: waits ? start : null,
      nextWindowEnd: waits ? end : null,
    ),
  );
}

/// A [GuestInvitationRepository] whose answers a test gives one by one.
class FakeGuestInvitations implements GuestInvitationRepository {
  /// What every call answers; null fails as if offline.
  GuestInvitation? answer;

  /// When true, a call stays open until the test completes it in [open].
  bool manual = false;

  /// The tokens that were asked for, in order.
  final List<String> asked = [];

  /// The calls that wait for the test, in order.
  final List<Completer<GuestInvitation>> open = [];

  @override
  Future<GuestInvitation> status(String token) async {
    asked.add(token);
    if (manual) {
      final call = Completer<GuestInvitation>();
      open.add(call);
      return call.future;
    }
    return answer ?? (throw const InvitationUnavailableFailure());
  }
}
