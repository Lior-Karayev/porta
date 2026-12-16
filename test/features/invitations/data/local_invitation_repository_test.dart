import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/invitations/data/local/local_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';
import 'package:porta/features/invitations/domain/invitation_token.dart';
import 'package:porta/features/permissions/data/local/local_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

AppUser user(String id, {UserRole role = UserRole.resident}) => AppUser(
  id: id,
  fullName: id,
  email: '$id@porta.local',
  role: role,
  membershipStatus: MembershipStatus.approved,
  communityId: 'community-demo',
);

void main() {
  late FakeClock clock;
  late SharedPreferences storage;
  late AppUser? signedIn;
  late LocalPermissionRepository permissions;
  late LocalInvitationRepository invitations;

  LocalInvitationRepository openInvitations() => LocalInvitationRepository(
    storage: storage,
    clock: clock,
    currentUser: () => signedIn,
    permissions: permissions,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    clock = FakeClock();
    signedIn = user('resident-a');
    permissions = LocalPermissionRepository(
      storage: storage,
      clock: clock,
      currentUser: () => signedIn,
      gates: const LocalGateRepository(seed: draftTestSeed),
      community: const LocalCommunityContext(seed: draftTestSeed),
    );
    invitations = openInvitations();
  });

  Future<String> createPermission(String guest) async {
    final start = clock.now().add(const Duration(hours: 1));
    final view = await permissions.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: guest,
        gateId: 'gate-main',
        validFrom: start,
        validUntil: start.add(const Duration(hours: 4)),
      ),
      clientRequestId: 'request-$guest',
    );
    return view.id;
  }

  test('the owner gets a link with a 32-byte token in the fragment', () async {
    final id = await createPermission('Noa');
    final link = await invitations.linkFor(id);
    expect(link, startsWith('${LocalInvitationRepository.demoInviteBaseUrl}#'));
    final token = Uri.parse(link).fragment;
    expect(RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token), isTrue);
  });

  test('AC-05.5 one invitation per permission: the same link every time, '
      'also after the app restarts', () async {
    final id = await createPermission('Noa');
    final first = await invitations.linkFor(id);
    expect(await invitations.linkFor(id), first);
    expect(await openInvitations().linkFor(id), first);
  });

  test('two calls at the same moment create one invitation', () async {
    final id = await createPermission('Noa');
    final links = await Future.wait([
      invitations.linkFor(id),
      invitations.linkFor(id),
    ]);
    expect(links.toSet(), hasLength(1));
  });

  test('each permission has its own link', () async {
    final noa = await invitations.linkFor(await createPermission('Noa'));
    final dan = await invitations.linkFor(await createPermission('Dan'));
    expect(noa, isNot(dan));
  });

  test('NFR-05 only the SHA-256 digest of the token is stored, never the '
      'token on its own', () async {
    final id = await createPermission('Noa');
    final link = await invitations.linkFor(id);
    final token = Uri.parse(link).fragment;
    final stored = invitations.storedInvitationFor('resident-a', id)!;
    expect(stored.tokenDigest, invitationTokenDigest(token));
    expect(stored.permissionId, id);
    // The token appears in storage only inside the owner's link.
    final raw = storage.getString('porta.invitations.resident-a')!;
    expect(token.allMatches(raw), hasLength(1));
    expect(raw, contains(link));
  });

  test('AC-05.7 another resident gets "not owner" and no link', () async {
    final id = await createPermission('Noa');
    signedIn = user('resident-b');
    await expectLater(
      invitations.linkFor(id),
      throwsA(isA<InvitationNotOwnerFailure>()),
    );
  });

  test('AC-05.7 an administrator gets "not owner" and no link', () async {
    final id = await createPermission('Noa');
    signedIn = user('admin-1', role: UserRole.admin);
    await expectLater(
      invitations.linkFor(id),
      throwsA(isA<InvitationNotOwnerFailure>()),
    );
  });

  test('signed out: "not owner"', () async {
    final id = await createPermission('Noa');
    signedIn = null;
    await expectLater(
      invitations.linkFor(id),
      throwsA(isA<InvitationNotOwnerFailure>()),
    );
  });

  test('an unknown permission ID gives "not owner", like another '
      "resident's permission", () async {
    await expectLater(
      invitations.linkFor('no-such-permission'),
      throwsA(isA<InvitationNotOwnerFailure>()),
    );
  });

  test('the link of a cancelled permission is kept for the owner', () async {
    final id = await createPermission('Noa');
    final link = await invitations.linkFor(id);
    await permissions.cancelPermission(id);
    expect(await invitations.linkFor(id), link);
  });
}
