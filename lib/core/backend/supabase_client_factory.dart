import 'package:supabase_flutter/supabase_flutter.dart';

/// Creates the one [SupabaseClient] of the app from the build-time values.
///
/// The composition root takes a factory so tests can pass one that returns a
/// client without any plugin or network (AC-INF1.1, AC-INF1.7).
typedef SupabaseClientFactory = Future<SupabaseClient> Function({
  required String url,
  required String publishableKey,
});

/// The real factory: initialises `supabase_flutter` once and returns its
/// client (INF1-2, D-69).
///
/// Only the project URL and the **publishable** key are passed. `initialize`
/// reads a stored session from the device but makes no request when there is
/// none; whether a stored session survives offline is P-F01.2's (INF1-6).
Future<SupabaseClient> initializeSupabaseClient({
  required String url,
  required String publishableKey,
}) async {
  final supabase = await Supabase.initialize(
    url: url,
    publishableKey: publishableKey,
  );
  return supabase.client;
}
