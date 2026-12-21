import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny key-value store of strings.
///
/// The local stores keep their data as one JSON string per key. Putting the
/// real storage behind this interface lets tests use [InMemoryStringStorage]
/// and even read the raw saved text (for example to check that no password
/// is stored, AC-14.15).
abstract interface class LocalStringStorage {
  /// Returns the string saved under [key], or null.
  Future<String?> read(String key);

  /// Saves [value] under [key].
  Future<void> write(String key, String value);

  /// Removes [key].
  Future<void> remove(String key);
}

/// A [LocalStringStorage] that lives in memory (tests, and a "device" that
/// can be re-used by a new repository object to model an app restart).
class InMemoryStringStorage implements LocalStringStorage {
  /// Creates the storage, optionally with starting [values].
  InMemoryStringStorage([Map<String, String>? values])
    : values = values ?? <String, String>{};

  /// The raw saved data, visible so tests can inspect or tamper with it.
  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

/// A [LocalStringStorage] backed by `shared_preferences` (app-private,
/// not encrypted). Used for the demo user store.
class SharedPreferencesStringStorage implements LocalStringStorage {
  /// Creates the storage over [preferences].
  const SharedPreferencesStringStorage(this.preferences);

  /// The opened preferences.
  final SharedPreferences preferences;

  @override
  Future<String?> read(String key) async => preferences.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await preferences.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await preferences.remove(key);
  }
}

/// A [LocalStringStorage] backed by the platform's secure storage (Keychain,
/// Keystore). Used for the saved session.
class SecureStringStorage implements LocalStringStorage {
  /// Creates the storage over [storage].
  const SecureStringStorage(this.storage);

  /// The platform secure storage.
  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);

  @override
  Future<void> remove(String key) => storage.delete(key: key);
}

/// Opens the app's `shared_preferences` as a [LocalStringStorage].
Future<LocalStringStorage> openSharedPreferencesStorage() async =>
    SharedPreferencesStringStorage(await SharedPreferences.getInstance());

/// Creates the platform secure storage as a [LocalStringStorage].
LocalStringStorage createSecureStorage() => const SecureStringStorage(
  FlutterSecureStorage(
    // Not part of a backup and not moved to another device (PR169-04). Android
    // is the only verified platform (D-36), so no iOS item exists to migrate.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  ),
);
