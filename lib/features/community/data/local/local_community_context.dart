import '../../../../core/local_seed/local_seed.dart';
import '../../domain/community_context.dart';

/// **Demo-only** [CommunityContext] that reads the single community of a
/// [LocalSeed].
class LocalCommunityContext implements CommunityContext {
  /// Creates the context over [seed].
  const LocalCommunityContext({required this.seed});

  /// The demo data to read.
  final LocalSeed seed;

  @override
  Future<CommunityInfo> current() async => CommunityInfo(
    id: seed.community.id,
    name: seed.community.name,
    timeZone: seed.community.timeZone,
  );
}
