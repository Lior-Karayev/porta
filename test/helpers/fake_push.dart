import 'dart:async';

import 'package:porta/features/activity/domain/device_registry.dart';
import 'package:porta/features/activity/domain/phone_push.dart';

/// The push service of one phone. Like the real one it keeps the same ID when
/// it is registered again.
class FakePhonePush implements PhonePush {
  /// What the three questions answer.
  bool supported = true, allowed = true, answersYes = true;

  /// The ID a registration returns.
  String id = 'phone-1';

  /// Whether the push service has this phone now.
  bool registered = false;

  /// What each call fails with, or null.
  Object? registerFails, unregisterFails, supportedFails, allowedFails;

  /// Holds back the end of a registration, or of leaving, until completed.
  Completer<void>? registerGate, unregisterGate;

  /// Holds back the answers of [isSupported] and [mayNotify].
  Completer<void>? supportedGate, allowedGate;

  /// Reports the ID although the registration then fails.
  bool reportsBeforeFailure = false;

  /// How often [register] was called.
  int registrations = 0;

  /// How often [unregister] was called.
  int leaves = 0;

  /// How often the Android settings were opened.
  int settingsOpened = 0;

  /// How often Android's question was opened.
  int asked = 0;

  final _ids = StreamController<String>.broadcast();

  /// The push service gives the phone a new ID.
  void changeId(String next) {
    id = next;
    _ids.add(next);
  }

  @override
  Stream<String> get idChanges => _ids.stream;

  @override
  Future<bool> isSupported() async {
    await supportedGate?.future;
    if (supportedFails case final error?) throw error;
    return supported;
  }

  @override
  Future<bool> mayNotify() async {
    await allowedGate?.future;
    if (allowedFails case final error?) throw error;
    return allowed;
  }

  @override
  Future<bool> askToNotify() async {
    asked++;
    return allowed = answersYes;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<String> register() async {
    registrations++;
    await registerGate?.future;
    if (reportsBeforeFailure) _ids.add(id);
    if (registerFails case final error?) throw error;
    registered = true;
    _ids.add(id);
    return id;
  }

  @override
  Future<void> unregister() async {
    leaves++;
    await unregisterGate?.future;
    if (unregisterFails case final error?) throw error;
    registered = false;
  }
}

/// The server's list of phones: the owner of each ID.
class FakeDeviceRegistry implements DeviceRegistry {
  /// Creates the registry; [caller] is the user of the session.
  FakeDeviceRegistry(this.caller);

  /// The user of the session, or null.
  final String? Function() caller;

  /// Phone ID to user ID.
  final Map<String, String> owners = {};

  /// What every call fails with, or null.
  DeviceRegistryFailure? failWith;

  /// Stores the phone, but its answer does not come back.
  bool answerLost = false;

  /// Holds back the answers of [register] until it completes.
  Completer<void>? gate;

  /// How often [register] was called.
  int registrations = 0;

  @override
  Future<void> register(String id) async {
    registrations++;
    final user = caller();
    await gate?.future;
    if (failWith case final failure?) throw failure;
    if (user == null) throw const DeviceNotAllowedFailure();
    owners[id] = user;
    if (answerLost) throw const DeviceRegistryUnavailableFailure();
  }

  @override
  Future<void> unregister(String id) async {
    if (failWith case final failure?) throw failure;
    if (owners[id] == caller()) owners.remove(id);
  }
}
