import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/services/preferences.dart';
import '../../../data/backend/backend_failure.dart';
import '../../../data/repositories/selectors.dart';
import 'explore_models.dart';
import 'explore_repository.dart';

// Failed loads are shown with a Retry button; no automatic retries.
Duration? _noRetry(int _, Object _) => null;

final exploreRepositoryProvider = Provider<ExploreRepository>((ref) {
  return switch (ref.watch(dataModeProvider)) {
    DataMode.mock => DemoExploreRepository(
      ref.watch(sharedPreferencesProvider),
      ref.watch(currentUserIdProvider),
    ),
    DataMode.supabase => SupabaseExploreRepository(
      ref.watch(supabaseClientProvider),
    ),
  };
});

/// Every published destination. Refresh with `ref.invalidate`.
final exploreCatalogProvider = FutureProvider<ExploreCatalog>(
  (ref) => ref.watch(exploreRepositoryProvider).loadCatalog(),
  retry: _noRetry,
);

/// One destination, or null when it is unknown or unpublished.
final exploreDestinationProvider =
    Provider.family<AsyncValue<ExploreDestination?>, String>(
      (ref, id) =>
          ref.watch(exploreCatalogProvider).whenData((c) => c.byId(id)),
    );

/// The signed-in user's saved destinations (ids, newest first).
final exploreSavedProvider =
    AsyncNotifierProvider<ExploreSavedNotifier, List<String>>(
      ExploreSavedNotifier.new,
      retry: _noRetry,
    );

class ExploreSavedNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async {
    // Reload for each signed-in user; guests have no saved list.
    if (ref.watch(currentUserIdProvider).isEmpty) return const [];
    return ref.watch(exploreRepositoryProvider).loadSaved();
  }

  bool isSaved(String id) => state.value?.contains(id) ?? false;

  /// Saves or removes [id]. Updates at once and rolls back on failure.
  Future<void> toggle(String id) async {
    final before = state.value ?? const <String>[];
    final saved = !before.contains(id);
    state = AsyncData(
      // (A cascade here would apply to the whole conditional.)
      saved
          ? [id, ...before]
          : [
              for (final x in before)
                if (x != id) x,
            ],
    );
    try {
      await ref.read(exploreRepositoryProvider).setSaved(id, saved: saved);
    } catch (e) {
      state = AsyncData(before);
      throw BackendFailure.from(e);
    }
  }
}

/// Recently viewed destinations (ids, newest first).
final exploreRecentProvider =
    AsyncNotifierProvider<ExploreRecentNotifier, List<String>>(
      ExploreRecentNotifier.new,
      retry: _noRetry,
    );

class ExploreRecentNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async {
    // Reload for each signed-in user; guests have no history.
    if (ref.watch(currentUserIdProvider).isEmpty) return const [];
    return ref.watch(exploreRepositoryProvider).loadRecent();
  }

  /// Records a view. Failures are ignored: history is a convenience.
  /// Nothing is recorded for guests.
  Future<void> record(String id) async {
    if (ref.read(currentUserIdProvider).isEmpty) return;
    final before = state.value ?? const <String>[];
    state = AsyncData(
      [id, ...before.where((x) => x != id)].take(exploreRecentLimit).toList(),
    );
    try {
      await ref.read(exploreRepositoryProvider).recordView(id);
    } catch (_) {}
  }
}

/// Shares of a destination in the user's trips.
final exploreSharesProvider = FutureProvider.family<List<ExploreShare>, String>(
  (ref, destinationId) async => ref.watch(currentUserIdProvider).isEmpty
      ? const <ExploreShare>[]
      : ref.watch(exploreRepositoryProvider).loadShares(destinationId),
  retry: _noRetry,
);

/// Language of destination content (English / বাংলা), remembered on the
/// device. Only Explore Bangladesh destination pages use it; the rest of
/// the app is unaffected.
final exploreLanguageProvider =
    NotifierProvider<ExploreLanguageNotifier, ExploreLang>(
      ExploreLanguageNotifier.new,
    );

class ExploreLanguageNotifier extends Notifier<ExploreLang> {
  static const key = 'explore_bd_language';

  @override
  ExploreLang build() =>
      ExploreLang.parse(ref.read(sharedPreferencesProvider).getString(key));

  void set(ExploreLang lang) {
    state = lang;
    ref.read(sharedPreferencesProvider).setString(key, lang.name);
  }
}
