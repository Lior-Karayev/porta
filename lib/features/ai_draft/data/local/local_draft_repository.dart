import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/time/clock.dart';
import '../../domain/draft.dart';
import '../../domain/draft_repository.dart';
import '../../domain/permission_draft.dart';

/// Saves drafts as JSON in the app's private storage (`shared_preferences`),
/// with no network (D-48).
///
/// - One storage key per owner, so a user never reads another user's drafts
///   (AC-13.21). Drafts stay after sign-out and restart (AC-13.20).
/// - Every record carries `schemaVersion`. A record that cannot be read, or
///   has another version, is skipped, kept untouched in storage, and reported
///   through [DraftList.someUnreadable] (AC-13.24).
/// - It never stores the resident's original text, any raw AI answer or any
///   key: [PermissionDraft] has no field for them.
class LocalDraftRepository implements DraftRepository {
  /// Creates the repository over [storage]. [clock] gives `updatedAt`.
  LocalDraftRepository({required this._storage, required this._clock});

  final SharedPreferences _storage;
  final Clock _clock;

  static String _key(String ownerUserId) => 'porta.drafts.$ownerUserId';

  @override
  Future<DraftList> list({required String ownerUserId}) async {
    final raw = _readRecords(ownerUserId);
    final drafts = <PermissionDraft>[];
    var someUnreadable = raw.blobUnreadable;
    for (final record in raw.records) {
      final draft = _decode(record, ownerUserId);
      if (draft == null) {
        someUnreadable = true;
      } else {
        drafts.add(draft);
      }
    }
    drafts.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return DraftList(drafts: drafts, someUnreadable: someUnreadable);
  }

  @override
  Future<PermissionDraft?> get({
    required String id,
    required String ownerUserId,
  }) async {
    for (final record in _readRecords(ownerUserId).records) {
      if (record is Map && record['id'] == id) {
        return _decode(record, ownerUserId);
      }
    }
    return null;
  }

  @override
  Future<PermissionDraft> save(PermissionDraft draft) async {
    final records = _readRecords(draft.ownerUserId).records;
    final index = records.indexWhere((r) => r is Map && r['id'] == draft.id);

    // Keep the first save time when this is an update.
    var createdAt = draft.createdAt;
    if (index >= 0) {
      final existing = _decode(records[index], draft.ownerUserId);
      if (existing != null) createdAt = existing.createdAt;
    }
    final stored = PermissionDraft(
      id: draft.id,
      ownerUserId: draft.ownerUserId,
      source: draft.source,
      draft: draft.draft,
      createdAt: createdAt,
      updatedAt: _clock.now(),
    );

    final encoded = _encode(stored);
    if (index >= 0) {
      records[index] = encoded;
    } else {
      records.add(encoded);
    }
    await _write(draft.ownerUserId, records);
    return stored;
  }

  @override
  Future<void> delete({required String id, required String ownerUserId}) async {
    final records = _readRecords(ownerUserId).records;
    final before = records.length;
    records.removeWhere((r) => r is Map && r['id'] == id);
    if (records.length == before) return;
    await _write(ownerUserId, records);
  }

  // --- storage ------------------------------------------------------------

  ({List<Object?> records, bool blobUnreadable}) _readRecords(
    String ownerUserId,
  ) {
    try {
      final text = _storage.getString(_key(ownerUserId));
      if (text == null) return (records: <Object?>[], blobUnreadable: false);
      final decoded = jsonDecode(text);
      if (decoded is List) {
        return (records: List<Object?>.of(decoded), blobUnreadable: false);
      }
    } catch (_) {
      // Fall through: unreadable.
    }
    return (records: <Object?>[], blobUnreadable: true);
  }

  Future<void> _write(String ownerUserId, List<Object?> records) async {
    try {
      final saved = await _storage.setString(
        _key(ownerUserId),
        jsonEncode(records),
      );
      if (!saved) throw const DraftStorageFailure(detail: 'setString false');
    } on DraftStorageFailure {
      rethrow;
    } catch (e) {
      throw DraftStorageFailure(detail: e.toString());
    }
  }

  // --- JSON ---------------------------------------------------------------

  Map<String, Object?> _encode(PermissionDraft d) {
    final draft = d.draft;
    return {
      'schemaVersion': d.schemaVersion,
      'id': d.id,
      'ownerUserId': d.ownerUserId,
      'source': d.source.name,
      'createdAt': d.createdAt.toIso8601String(),
      'updatedAt': d.updatedAt.toIso8601String(),
      'draft': {
        'type': draft.type?.name,
        'guestName': draft.guestName,
        'gateName': draft.gateName,
        'validFrom': draft.validFrom?.toIso8601String(),
        'validUntil': draft.validUntil?.toIso8601String(),
        'startDate': draft.startDate?.toIso8601String(),
        'endDate': draft.endDate?.toIso8601String(),
        'daysOfWeek': draft.daysOfWeek,
        'startTimeMinutes': draft.startTime?.inMinutes,
        'endTimeMinutes': draft.endTime?.inMinutes,
        'maxOpenings': draft.maxOpenings,
        'flags': [
          for (final flag in draft.flags)
            {'field': flag.field.name, 'reason': flag.reason.name},
        ],
      },
    };
  }

  /// Reads one record. Returns null if it is damaged, has another schema
  /// version, or belongs to another owner.
  PermissionDraft? _decode(Object? record, String ownerUserId) {
    try {
      if (record is! Map) return null;
      if (record['schemaVersion'] != PermissionDraft.currentSchemaVersion) {
        return null;
      }
      if (record['ownerUserId'] != ownerUserId) return null;
      final body = record['draft'] as Map;
      DateTime? date(String key) {
        final value = body[key] as String?;
        return value == null ? null : DateTime.parse(value);
      }

      Duration? minutes(String key) {
        final value = body[key] as int?;
        return value == null ? null : Duration(minutes: value);
      }

      final typeName = body['type'] as String?;
      return PermissionDraft(
        id: record['id'] as String,
        ownerUserId: ownerUserId,
        source: DraftSource.values.byName(record['source'] as String),
        createdAt: DateTime.parse(record['createdAt'] as String),
        updatedAt: DateTime.parse(record['updatedAt'] as String),
        draft: Draft(
          type: typeName == null
              ? null
              : DraftPermissionType.values.byName(typeName),
          guestName: body['guestName'] as String?,
          gateName: body['gateName'] as String?,
          validFrom: date('validFrom'),
          validUntil: date('validUntil'),
          startDate: date('startDate'),
          endDate: date('endDate'),
          daysOfWeek: [for (final d in body['daysOfWeek'] as List) d as int],
          startTime: minutes('startTimeMinutes'),
          endTime: minutes('endTimeMinutes'),
          maxOpenings: body['maxOpenings'] as int?,
          flags: [
            for (final f in body['flags'] as List)
              DraftFlag(
                DraftField.values.byName((f as Map)['field'] as String),
                DraftFlagReason.values.byName(f['reason'] as String),
              ),
          ],
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
