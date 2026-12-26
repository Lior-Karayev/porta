import '../../domain/membership_failure.dart';
import '../../domain/membership_repository.dart';
import 'membership_port.dart';

/// [MembershipRepository] for the Supabase backend: maps the rows and the
/// error codes of CONTRACTS §14 to the domain types.
class SupabaseMembershipRepository implements MembershipRepository {
  /// Creates the repository over [port].
  SupabaseMembershipRepository({required this._port, this._log});

  final MembershipPort _port;
  final void Function(String message)? _log;

  @override
  Future<JoinOutcome> join(String code) => _guard('join', () async {
    final row = _singleRow(await _port.joinCommunity(normalizeJoinCode(code)));
    return switch (row['result']) {
      'JOINED' => JoinOutcome.joined,
      'CODE_NOT_FOUND' => JoinOutcome.codeNotFound,
      'ALREADY_MEMBER' => JoinOutcome.alreadyMember,
      final other => throw FormatException('join result $other'),
    };
  });

  @override
  Future<void> cancelJoin() => _guard('cancel', _port.cancelJoin);

  @override
  Future<List<PendingMember>> listPending() => _guard('list', () async {
    return [
      for (final row in _rows(await _port.listPendingMembers()))
        PendingMember(
          userId: _text(row, 'user_id'),
          fullName: _text(row, 'full_name'),
          email: _text(row, 'email'),
          requestedAt: DateTime.parse(_text(row, 'requested_at')).toUtc(),
        ),
    ];
  });

  @override
  Future<void> decide(String userId, MembershipDecision decision) =>
      _guard('decide', () async {
        await _port.decideMember(userId, switch (decision) {
          MembershipDecision.approve => 'APPROVED',
          MembershipDecision.reject => 'REJECTED',
        });
      });

  @override
  Future<String?> communityName() => _guard('community', () async {
    final rows = _rows(await _port.communityContext());
    return rows.isEmpty ? null : _text(rows.first, 'name');
  });

  /// Runs [operation] and turns everything it throws into a
  /// [MembershipFailure]. The log names the operation and the failure code
  /// only: never a join code, a name or an email.
  Future<T> _guard<T>(String name, Future<T> Function() operation) async {
    try {
      return await operation();
    } on MembershipRefused catch (refusal) {
      final failure = _failureFor(refusal.code);
      _log?.call('membership $name: ${failure.code}');
      throw failure;
    } on Object catch (error) {
      _log?.call('membership $name: community-unavailable');
      throw CommunityUnavailableFailure(detail: '${error.runtimeType}');
    }
  }

  static MembershipFailure _failureFor(String code) => switch (code) {
    'rate-limited' => const JoinBlockedFailure(),
    'community-membership-removed' => const MembershipRemovedFailure(),
    'community-not-pending' => const MembershipNotPendingFailure(),
    'permission-not-allowed' => const MembershipNotAllowedFailure(),
    _ => const CommunityUnavailableFailure(),
  };

  static List<Map<String, Object?>> _rows(Object? data) {
    if (data is! List) throw const FormatException('expected a list of rows');
    return [for (final row in data) (row as Map).cast<String, Object?>()];
  }

  static Map<String, Object?> _singleRow(Object? data) {
    final rows = _rows(data);
    if (rows.length != 1) throw const FormatException('expected one row');
    return rows.single;
  }

  static String _text(Map<String, Object?> row, String column) {
    final value = row[column];
    if (value is! String) throw FormatException('missing column $column');
    return value;
  }
}
