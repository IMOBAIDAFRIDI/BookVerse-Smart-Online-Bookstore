import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/theme_controller.dart';
import 'firebase_providers.dart';

/// Instant data for repeat visits.
///
/// The last server result of a catalogue query is kept on the device
/// (localStorage on the web, SharedPreferences on Android/iOS). A provider
/// using this returns that saved copy immediately – no network wait – and
/// asks Firestore for the latest data in the background; if anything changed
/// the provider refreshes itself on screen. The first visit waits for the
/// server as usual. Prices are always re-checked on the server at checkout.
Future<List<Map<String, dynamic>>> cachedQuery(Ref ref, String key, Query<Map<String, dynamic>> query) async {
  final prefs = ref.read(sharedPrefsProvider);
  final storeKey = 'qc_v1_$key';
  final saved = prefs.getString(storeKey);

  Future<(List<Map<String, dynamic>>, bool)> fromServer() async {
    final snap = await query.get();
    final rows = snap.docs.map(docData).toList();
    final encoded = jsonEncode(rows, toEncodable: _encode);
    final changed = encoded != saved;
    if (changed) await prefs.setString(storeKey, encoded);
    return (rows, changed);
  }

  if (saved != null) {
    try {
      final rows = (jsonDecode(saved) as List).cast<Map<String, dynamic>>();
      fromServer().then((r) {
        if (r.$2) {
          try {
            ref.invalidateSelf();
          } catch (_) {
            // provider already disposed – the next visit gets the new copy
          }
        }
      }).ignore();
      return rows;
    } catch (_) {
      // unreadable copy – fall through to the server
    }
  }
  return (await fromServer()).$1;
}

Object? _encode(Object? v) => switch (v) {
      Timestamp t => t.toDate().toUtc().toIso8601String(),
      DateTime d => d.toUtc().toIso8601String(),
      GeoPoint g => {'lat': g.latitude, 'lng': g.longitude},
      DocumentReference r => r.path,
      _ => v.toString(),
    };

/// Finds one document (by id) in the saved copies whose key starts with
/// [prefix], e.g. a book inside any saved section list.
Map<String, dynamic>? savedRow(Ref ref, String prefix, String id) {
  final prefs = ref.read(sharedPrefsProvider);
  for (final k in prefs.getKeys()) {
    if (!k.startsWith('qc_v1_$prefix')) continue;
    final raw = prefs.getString(k);
    if (raw == null || !raw.contains('"$id"')) continue;
    try {
      for (final row in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) {
        if (row['id'] == id) return row;
      }
    } catch (_) {}
  }
  return null;
}
