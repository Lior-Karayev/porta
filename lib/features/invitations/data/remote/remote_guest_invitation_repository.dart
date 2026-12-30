import '../../../../core/time/community_time.dart';
import '../../domain/guest_invitation.dart';
import '../../domain/guest_invitation_repository.dart';
import '../../domain/invitation_failure.dart';
import 'invitation_status_client.dart';

/// Reads the status of an invitation from the same Edge Function as the
/// browser page W-01 (P-F03.3 §8 rule 2), so both always say the same.
///
/// An answer that is not complete counts as no answer, exactly as on the page:
/// the guest sees "could not check" and never a guess.
class RemoteGuestInvitationRepository implements GuestInvitationRepository {
  /// Creates the repository over [call].
  const RemoteGuestInvitationRepository(this._call);

  static const _states = {
    'READY': GuestInvitationState.ready,
    'NOT_STARTED': GuestInvitationState.notStarted,
    'OUTSIDE_HOURS': GuestInvitationState.outsideHours,
    'SUSPENDED': GuestInvitationState.suspended,
    'GATE_INACTIVE': GuestInvitationState.gateInactive,
    'CANCELLED': GuestInvitationState.cancelled,
    'EXPIRED': GuestInvitationState.expired,
    'EXHAUSTED': GuestInvitationState.exhausted,
    'INVALID_LINK': GuestInvitationState.invalidLink,
  };

  final InvitationStatusCall _call;

  @override
  Future<GuestInvitation> status(String token) async {
    // A link without a token is wrong whatever the server says (AC-08.37).
    if (token.isEmpty) return const GuestInvitation.invalidLink();
    try {
      return _decode(await _call(token));
    } on Object catch (error) {
      // Only the type is kept: the text of an unknown error is not ours to
      // repeat, and it could hold what was sent.
      throw InvitationUnavailableFailure(detail: '${error.runtimeType}');
    }
  }

  static GuestInvitation _decode(Object? answer) {
    if (answer is! Map<String, Object?>) throw const FormatException();
    final state = _states[answer['state']];
    if (state == null) throw const FormatException();
    if (state == GuestInvitationState.invalidLink) {
      return const GuestInvitation.invalidLink();
    }
    final gate = answer['gate'];
    if (gate is! Map<String, Object?>) throw const FormatException();
    final timeZone = answer['timeZone'] as String;
    final serverTime = _instant(answer['serverTime'], timeZone);
    final waits =
        state == GuestInvitationState.notStarted ||
        state == GuestInvitationState.outsideHours;
    final from = answer['validFrom'];
    final until = answer['validUntil'];
    final hasPeriod = from != null && until != null;
    return GuestInvitation(
      state: state,
      details: GuestInvitationDetails(
        serverTime: serverTime,
        communityName: answer['communityName'] as String,
        gateName: gate['name'] as String,
        guestName: answer['guestName'] as String,
        timeZone: timeZone,
        remainingOpenings: answer['remainingOpenings'] as int,
        validFrom: hasPeriod ? _instant(from, timeZone) : null,
        validUntil: hasPeriod ? _instant(until, timeZone) : null,
        nextWindowStart: waits
            ? _instant(answer['nextWindowStart'], timeZone)
            : null,
        nextWindowEnd: waits
            ? _instant(answer['nextWindowEnd'], timeZone)
            : null,
      ),
    );
  }

  /// An instant with its offset. A text without one would be read in the
  /// phone's own zone, so it is refused.
  ///
  /// It must also be possible to show it in [zone]. That fails for a zone that
  /// this phone does not know, where any other time would be wrong without
  /// anybody noticing, and for a date at the very end of the calendar.
  static DateTime _instant(Object? value, String zone) {
    final parsed = DateTime.parse(value as String);
    if (!parsed.isUtc) throw const FormatException();
    communityWallClock(parsed, zone: zone);
    return parsed;
  }
}
