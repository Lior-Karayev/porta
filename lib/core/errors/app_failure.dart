/// An expected failure that the UI can show to the user.
///
/// Repositories throw (or return) an [AppFailure] instead of a raw platform
/// exception, so screens only have to handle one error type. [code] is a
/// stable identifier for tests and logs; screens translate it into a
/// localised message.
class AppFailure implements Exception {
  /// Creates a failure with a stable [code] and an optional developer [detail].
  const AppFailure(this.code, {this.detail});

  /// Stable identifier, for example `network-unavailable`.
  final String code;

  /// Extra information for developers. Never shown to the user.
  final String? detail;

  @override
  String toString() =>
      detail == null ? 'AppFailure($code)' : 'AppFailure($code: $detail)';
}
