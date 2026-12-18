// Explore Bangladesh data access, independent of TripMateBackend.
//
// Demo mode: the bundled content (explore_bd_content.g.dart), with saved and
// recently viewed destinations stored on the device.
// Supabase mode: the explore_* tables (migration 012), protected by RLS.
// The two are never mixed: a Supabase failure is shown as an error, not
// replaced with the bundled content.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../data/backend/backend_failure.dart';
import 'explore_bd_content.g.dart';
import 'explore_models.dart';

abstract class ExploreRepository {
  /// True in demo mode (changes stay on this device).
  bool get isDemo;

  /// Every published destination with its guides, photos and sources.
  Future<ExploreCatalog> loadCatalog();

  /// Saved destination ids, newest first.
  Future<List<String>> loadSaved();
  Future<void> setSaved(String destinationId, {required bool saved});

  /// Recently viewed destination ids, newest first.
  Future<List<String>> loadRecent();
  Future<void> recordView(String destinationId);

  /// Shares of [destinationId] in the trips the user belongs to.
  Future<List<ExploreShare>> loadShares(String destinationId);
  Future<void> shareWithTrip({
    required String tripId,
    required String destinationId,
    String note = '',
  });
}

/// How many recently viewed destinations are kept.
const exploreRecentLimit = 30;

// =============================================================== demo mode ==

class DemoExploreRepository implements ExploreRepository {
  DemoExploreRepository(this._prefs, this._userId);

  final SharedPreferences _prefs;
  final String _userId;
  final List<ExploreShare> _shares = [];

  static ExploreCatalog? _catalog;

  /// The bundled catalog (parsed once).
  static ExploreCatalog bundledCatalog() =>
      _catalog ??= ExploreCatalog.fromJson(
        jsonDecode(exploreBdContentJson) as Map<String, dynamic>,
      );

  String get _savedKey => 'explore_bd_saved_$_userId';
  String get _recentKey => 'explore_bd_recent_$_userId';

  @override
  bool get isDemo => true;

  @override
  Future<ExploreCatalog> loadCatalog() async => bundledCatalog();

  @override
  Future<List<String>> loadSaved() async =>
      _prefs.getStringList(_savedKey) ?? const [];

  @override
  Future<void> setSaved(String destinationId, {required bool saved}) async {
    _requireKnown(destinationId);
    final ids = [...?_prefs.getStringList(_savedKey)]..remove(destinationId);
    if (saved) ids.insert(0, destinationId);
    await _prefs.setStringList(_savedKey, ids);
  }

  @override
  Future<List<String>> loadRecent() async =>
      _prefs.getStringList(_recentKey) ?? const [];

  @override
  Future<void> recordView(String destinationId) async {
    _requireKnown(destinationId);
    final ids = [...?_prefs.getStringList(_recentKey)]..remove(destinationId);
    ids.insert(0, destinationId);
    await _prefs.setStringList(
      _recentKey,
      ids.take(exploreRecentLimit).toList(),
    );
  }

  @override
  Future<List<ExploreShare>> loadShares(String destinationId) async =>
      _shares.where((s) => s.destinationId == destinationId).toList();

  @override
  Future<void> shareWithTrip({
    required String tripId,
    required String destinationId,
    String note = '',
  }) async {
    _requireKnown(destinationId);
    _shares.insert(
      0,
      ExploreShare(
        id: 'share-${_shares.length + 1}',
        tripId: tripId,
        destinationId: destinationId,
        sharedBy: _userId,
        note: note.trim(),
        createdAt: DateTime.now(),
      ),
    );
  }

  void _requireKnown(String id) {
    if (bundledCatalog().byId(id) == null) {
      throw const BackendFailure('This destination is no longer available.');
    }
  }
}

// ========================================================== Supabase mode ==

class SupabaseExploreRepository implements ExploreRepository {
  SupabaseExploreRepository(this._client);

  final SupabaseClient _client;

  static const _destinationColumns =
      '*, '
      'categories:explore_destination_categories(category_id), '
      'sources:explore_destination_sources(source_id), '
      'images:explore_destination_images(*), '
      'attractions:explore_attractions(*), '
      'activities:explore_activities(*), '
      'travel_guides:explore_travel_guides(*), '
      'transport_guides:explore_transport_guides(*), '
      'accommodation_guides:explore_accommodation_guides(*), '
      'food_guides:explore_food_guides(*), '
      'safety_tips:explore_safety_tips(*)';

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const BackendFailure('Please sign in again to continue.');
    }
    return id;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw BackendFailure.from(e);
    }
  }

  @override
  bool get isDemo => false;

  @override
  Future<ExploreCatalog> loadCatalog() => _guard(() async {
    final results = await Future.wait([
      _client.from('explore_categories').select().order('sort_order'),
      _client.from('explore_content_sources').select(),
      _client
          .from('explore_destinations')
          .select(_destinationColumns)
          .eq('status', 'published')
          .order('name'),
    ]);
    return ExploreCatalog(
      categories: results[0].map(ExploreCategory.fromJson).toList(),
      sources: results[1].map(ExploreSource.fromJson).toList(),
      destinations: results[2].map(ExploreDestination.fromJson).toList(),
    );
  });

  @override
  Future<List<String>> loadSaved() => _guard(() async {
    final rows = await _client
        .from('explore_saved_destinations')
        .select('destination_id')
        .eq('user_id', _uid)
        .order('created_at', ascending: false);
    return [for (final r in rows) r['destination_id'] as String];
  });

  @override
  Future<void> setSaved(String destinationId, {required bool saved}) =>
      _guard(() async {
        if (saved) {
          await _client.from('explore_saved_destinations').upsert({
            'user_id': _uid,
            'destination_id': destinationId,
          }, ignoreDuplicates: true);
        } else {
          await _client
              .from('explore_saved_destinations')
              .delete()
              .eq('user_id', _uid)
              .eq('destination_id', destinationId);
        }
      });

  @override
  Future<List<String>> loadRecent() => _guard(() async {
    final rows = await _client
        .from('explore_recently_viewed')
        .select('destination_id')
        .eq('user_id', _uid)
        .order('viewed_at', ascending: false)
        .limit(exploreRecentLimit);
    return [for (final r in rows) r['destination_id'] as String];
  });

  @override
  Future<void> recordView(String destinationId) => _guard(
    () => _client.rpc<void>(
      'explore_record_view',
      params: {'p_destination_id': destinationId},
    ),
  );

  @override
  Future<List<ExploreShare>> loadShares(String destinationId) =>
      _guard(() async {
        final rows = await _client
            .from('explore_destination_shares')
            .select()
            .eq('destination_id', destinationId)
            .order('created_at', ascending: false);
        return rows.map(ExploreShare.fromJson).toList();
      });

  @override
  Future<void> shareWithTrip({
    required String tripId,
    required String destinationId,
    String note = '',
  }) => _guard(
    () => _client.from('explore_destination_shares').insert({
      'trip_id': tripId,
      'destination_id': destinationId,
      'note': note.trim(),
    }),
  );
}
