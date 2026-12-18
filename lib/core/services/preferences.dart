import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gives access to [SharedPreferences]. It is loaded once in `main()` and
/// injected with `ProviderScope(overrides: ...)`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

abstract final class PrefKeys {
  static const themeMode = 'theme_mode';
  static const onboardingSeen = 'onboarding_seen';
  static const rememberMe = 'remember_me';
  static const rememberedEmail = 'remembered_email';

  /// Email of a sign-up waiting for its 6-digit code, so the verify screen
  /// survives an app restart. Not a secret; cleared once verified.
  static const pendingEmail = 'pending_verification_email';

  /// Id of the sign-in session whose login email code was accepted, so an
  /// app restart does not ask again. Only a hint for the UI: the database
  /// decides what the session may do.
  static const loginVerifiedSession = 'login_verified_session';
  static const notificationPrefs = 'notification_prefs';
  static const language = 'language';
}

/// The selected theme mode (system / light / dark), persisted on the device.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final saved = ref
        .read(sharedPreferencesProvider)
        .getString(PrefKeys.themeMode);
    return ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
  }

  void set(ThemeMode mode) {
    state = mode;
    ref
        .read(sharedPreferencesProvider)
        .setString(PrefKeys.themeMode, mode.name);
  }
}

/// Notification preference toggles, persisted on the device.
final notificationPrefsProvider =
    NotifierProvider<NotificationPrefsNotifier, Map<String, bool>>(
      NotificationPrefsNotifier.new,
    );

class NotificationPrefsNotifier extends Notifier<Map<String, bool>> {
  static const defaults = <String, bool>{
    'invitations': true,
    'join_requests': true,
    'expenses': true,
    'itinerary': true,
    'settlements': true,
    'reminders': true,
    'email_digest': false,
  };

  @override
  Map<String, bool> build() {
    final saved = ref
        .read(sharedPreferencesProvider)
        .getStringList(PrefKeys.notificationPrefs);
    if (saved == null) return Map.of(defaults);
    final enabled = saved.toSet();
    return {for (final key in defaults.keys) key: enabled.contains(key)};
  }

  /// Replaces all toggles (used when loading them from the backend).
  void replaceAll(Map<String, bool> prefs) {
    state = {...defaults, ...prefs};
    _save();
  }

  void toggle(String key, bool value) {
    state = {...state, key: value};
    _save();
  }

  void _save() {
    ref
        .read(sharedPreferencesProvider)
        .setStringList(
          PrefKeys.notificationPrefs,
          state.entries.where((e) => e.value).map((e) => e.key).toList(),
        );
  }
}

/// Interface language preference. Only English is translated today; the
/// selection is stored so localisation can be added later.
final languageProvider = NotifierProvider<LanguageNotifier, String>(
  LanguageNotifier.new,
);

class LanguageNotifier extends Notifier<String> {
  @override
  String build() =>
      ref.read(sharedPreferencesProvider).getString(PrefKeys.language) ??
      'English';

  void set(String value) {
    state = value;
    ref.read(sharedPreferencesProvider).setString(PrefKeys.language, value);
  }
}
