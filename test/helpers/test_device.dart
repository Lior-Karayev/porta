import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/features/auth/data/local/local_auth_repository.dart';
import 'package:porta/features/auth/data/local/local_session_store.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/local/local_user_store.dart';

import 'fake_clock.dart';

/// A pretend phone: its storages survive while repository objects are
/// re-created, which models closing and reopening the app (AC-14.6).
class TestDevice {
  /// The saved users (shared_preferences in the real app).
  final InMemoryStringStorage userStorage = InMemoryStringStorage();

  /// The saved session (secure storage in the real app).
  final InMemoryStringStorage sessionStorage = InMemoryStringStorage();

  /// The time source shared by every app instance on this device.
  final FakeClock clock = FakeClock();

  /// Creates a new repository over this device's storage ("opens the app").
  LocalAuthRepository openApp() => LocalAuthRepository(
    seed: LocalSeed.demo,
    clock: clock,
    users: LocalUserStore(userStorage),
    session: LocalSessionStore(sessionStorage),
  );
}
