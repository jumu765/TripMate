import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'app/app.dart';
import 'app/config_error_app.dart';
import 'core/config/app_config.dart';
import 'core/services/preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final config = AppConfig.fromEnvironment();
  final mode = config.mode;

  // No silent fallback to demo data: an incomplete configuration shows an
  // explanation instead of the app.
  if (mode == null) {
    runApp(ConfigErrorApp(problem: config.problem));
    return;
  }

  final overrides = [
    sharedPreferencesProvider.overrideWithValue(prefs),
    dataModeProvider.overrideWithValue(mode),
  ];

  if (mode == DataMode.supabase) {
    final keyProblem = config.keyProblem;
    if (keyProblem != null) {
      runApp(ConfigErrorApp(problem: keyProblem));
      return;
    }
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseKey,
    );
    final client = Supabase.instance.client;
    // "Remember me" off: the saved session ends when the app is restarted.
    final remember = prefs.getBool(PrefKeys.rememberMe) ?? false;
    if (!remember && client.auth.currentSession != null) {
      await client.auth.signOut(scope: SignOutScope.local);
    }
    overrides.add(supabaseClientProvider.overrideWithValue(client));
  }

  runApp(ProviderScope(overrides: overrides, child: const TripMateApp()));
}
