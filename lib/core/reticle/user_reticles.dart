// Reticles the user imported from `.reticle` files.
//
// They are kept as the original XML, keyed by reticle id, in
// shared_preferences: it works the same on Android, desktop and web, and the
// files are a few kilobytes each. They are not part of the .ebcp backup.

import 'dart:convert';

import 'package:riverpod/riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ebalistyka/core/reticle/reticle_file.dart';

const userReticlesPrefsKey = 'user_reticles_v1';

/// Turns a reticle or file name into an id that is safe to show and store.
/// Returns an empty string when nothing usable is left.
String reticleIdFromName(String name) {
  var id = name.trim();
  if (id.toLowerCase().endsWith('.reticle')) {
    id = id.substring(0, id.length - '.reticle'.length);
  }
  id = id
      .replaceAll(RegExp(r'[\x00-\x1f/\\:*?"<>|]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return id.length > 60 ? id.substring(0, 60).trim() : id;
}

class UserReticlesNotifier extends AsyncNotifier<Map<String, String>> {
  @override
  Future<Map<String, String>> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(userReticlesPrefsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final e in decoded.entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _save(Map<String, String> next) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(userReticlesPrefsKey, jsonEncode(next));
    state = AsyncData(next);
  }

  /// Validates [xml] and stores it. The id comes from the reticle's own name,
  /// or from [fileName] when the file has none; an existing reticle with the
  /// same id is replaced. Returns the id.
  ///
  /// Throws [ReticleFormatException] when the file cannot be read.
  Future<String> import(String xml, {required String fileName}) async {
    final parsed = ReticleFile.parse(xml);
    var id = reticleIdFromName(parsed.name);
    if (id.isEmpty) id = reticleIdFromName(fileName);
    if (id.isEmpty) {
      throw ReticleFormatException('The reticle has no name');
    }
    final current = await future;
    await _save({...current, id: xml});
    return id;
  }

  Future<void> remove(String id) async {
    final current = await future;
    if (!current.containsKey(id)) return;
    await _save({...current}..remove(id));
  }
}

final userReticlesProvider =
    AsyncNotifierProvider<UserReticlesNotifier, Map<String, String>>(
      UserReticlesNotifier.new,
    );
