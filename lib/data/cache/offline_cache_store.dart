import 'dart:async';
import 'dart:collection';

import 'package:hive_ce_flutter/hive_flutter.dart';

import '../../core/json_isolate.dart';

class CachedDocument {
  const CachedDocument({required this.savedAt, required this.value});

  final DateTime savedAt;
  final Map<String, dynamic> value;
}

/// Versioned, lazy local storage for larger offline documents, fronted by a
/// bounded write-through in-memory LRU cache to avoid redundant JSON decoding.
class OfflineCacheStore {
  OfflineCacheStore._();

  static final OfflineCacheStore instance = OfflineCacheStore._();
  static const String _boxName = 'offline_documents_v1';
  static const int _maxMemoryEntries = 64;

  Future<Box<String>>? _boxFuture;
  final LinkedHashMap<String, CachedDocument> _memoryCache =
      LinkedHashMap<String, CachedDocument>();

  /// Incremented on every mutation made through this store instance. Callers
  /// can use it to know whether previously decoded documents are still valid.
  int get revision => _revision;
  int _revision = 0;

  Future<Box<String>> _box() => _boxFuture ??= _open();

  Future<Box<String>> _open() async {
    await Hive.initFlutter('untisplus_cache');
    return Hive.openBox<String>(_boxName);
  }

  Future<void> preWarm() async {
    await _box();
  }

  /// Drops all in-memory cached documents without modifying persisted storage.
  /// Called on app resume so writes made by background isolates become visible.
  void invalidateMemoryCache() {
    _memoryCache.clear();
  }

  CachedDocument? _getFromMemory(String key) {
    final hit = _memoryCache.remove(key);
    if (hit == null) return null;
    _memoryCache[key] = hit;
    return _cloneDocument(hit);
  }

  void _putInMemory(String key, CachedDocument doc) {
    _memoryCache.remove(key);
    _memoryCache[key] = doc;
    while (_memoryCache.length > _maxMemoryEntries) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
  }

  static CachedDocument _cloneDocument(CachedDocument doc) => CachedDocument(
    savedAt: doc.savedAt,
    value: Map<String, dynamic>.from(doc.value),
  );

  String scopedKey({
    required String accountId,
    required String dataset,
    required String entityKey,
  }) => '${accountId.trim()}|${dataset.trim()}|${entityKey.trim()}';

  Future<CachedDocument?> _readFromBox(Box<String> box, String key) async {
    final memoryHit = _getFromMemory(key);
    if (memoryHit != null) return memoryHit;
    final raw = box.get(key);
    final decoded = await _decode(raw);
    if (decoded != null) {
      _putInMemory(key, decoded);
      return _cloneDocument(decoded);
    }
    return null;
  }

  Future<CachedDocument?> read(String key) async {
    try {
      final memoryHit = _getFromMemory(key);
      if (memoryHit != null) return memoryHit;
      final box = await _box();
      return await _readFromBox(box, key);
    } catch (_) {
      return null;
    }
  }

  Future<CachedDocument?> readLatestPrefix(String prefix) async {
    try {
      final box = await _box();
      CachedDocument? latest;
      for (final key in box.keys.whereType<String>()) {
        if (!key.startsWith(prefix)) continue;
        final candidate = await _readFromBox(box, key);
        if (candidate != null &&
            (latest == null || candidate.savedAt.isAfter(latest.savedAt))) {
          latest = candidate;
        }
      }
      return latest;
    } catch (_) {
      return null;
    }
  }

  /// Whether any document key starts with [prefix]. Does not decode anything.
  Future<bool> hasKeyWithPrefix(String prefix) async {
    try {
      final box = await _box();
      return box.keys.whereType<String>().any((key) => key.startsWith(prefix));
    } catch (_) {
      return false;
    }
  }

  /// Returns all cached documents whose keys start with [prefix].
  ///
  /// [keyFilter] is evaluated on the key *before* the (comparatively costly)
  /// JSON decode, so callers that only need some documents avoid decoding the
  /// rest.
  Future<List<CachedDocument>> readAllWithPrefix(
    String prefix, {
    bool Function(String key)? keyFilter,
  }) async {
    try {
      final box = await _box();
      final docs = <CachedDocument>[];
      for (final key in box.keys.whereType<String>()) {
        if (!key.startsWith(prefix)) continue;
        if (keyFilter != null && !keyFilter(key)) continue;
        final candidate = await _readFromBox(box, key);
        if (candidate != null) {
          docs.add(candidate);
        }
      }
      return docs;
    } catch (_) {
      return const [];
    }
  }

  /// Keeps keys available for consumers that need to identify dated documents.
  Future<Map<String, CachedDocument>> readEntriesWithPrefix(String prefix) async {
    try {
      final box = await _box();
      final result = <String, CachedDocument>{};
      for (final key in box.keys.whereType<String>()) {
        if (!key.startsWith(prefix)) continue;
        final document = await _readFromBox(box, key);
        if (document != null) result[key] = document;
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  Future<void> write(String key, Map<String, dynamic> value) async {
    final now = DateTime.now().toUtc();
    final snapshot = Map<String, dynamic>.from(value);
    final payload = await encodeJsonOffMain(
      {
        'schemaVersion': 1,
        'savedAt': now.toIso8601String(),
        'value': snapshot,
      },
      preferIsolate: key.contains('|timetableWeek|') ||
          key.contains('|masterData|') ||
          snapshot.length >= 6,
    );
    await (await _box()).put(key, payload);
    _putInMemory(key, CachedDocument(savedAt: now, value: snapshot));
    _revision++;
  }

  /// Raw stored payloads of every key accepted by [keyFilter], for backups.
  Future<Map<String, String>> exportRawEntries(
    bool Function(String key) keyFilter,
  ) async {
    final box = await _box();
    return {
      for (final key in box.keys.whereType<String>())
        if (keyFilter(key))
          if (box.get(key) case final String raw when raw.isNotEmpty) key: raw,
    };
  }

  /// Writes payloads produced by [exportRawEntries]. Entries that are not a
  /// valid document are skipped.
  Future<void> importRawEntries(Map<String, String> entries) async {
    if (entries.isEmpty) return;
    final box = await _box();
    final valid = <String, String>{};
    for (final entry in entries.entries) {
      if (entry.key.isEmpty) continue;
      try {
        if (await _decode(entry.value) == null) continue;
      } catch (_) {
        continue;
      }
      valid[entry.key] = entry.value;
    }
    await box.putAll(valid);
    for (final key in valid.keys) {
      _memoryCache.remove(key);
    }
    _revision++;
  }

  Future<void> deletePrefix(String prefix) async {
    final box = await _box();
    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith(prefix))
        .toList(growable: false);
    if (keys.isNotEmpty) {
      await box.deleteAll(keys);
      for (final key in keys) {
        _memoryCache.remove(key);
      }
    }
    _memoryCache.removeWhere((key, _) => key.startsWith(prefix));
    _revision++;
  }

  Future<CachedDocument?> _decode(String? raw) async {
    if (raw == null || raw.isEmpty) return null;
    final decoded = await decodeJsonOffMain(raw);
    if (decoded is! Map) return null;
    final map = Map<String, dynamic>.from(decoded);
    final value = map['value'];
    if (value is! Map) return null;
    return CachedDocument(
      savedAt:
          DateTime.tryParse(map['savedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      value: Map<String, dynamic>.from(value),
    );
  }
}
