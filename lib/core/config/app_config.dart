// Build-time configuration.
//
// Values come from `--dart-define` or `--dart-define-from-file=.env`:
//
//   SUPABASE_URL              e.g. http://10.0.2.2:54321 (local, emulator)
//   SUPABASE_PUBLISHABLE_KEY  the public anon / publishable key
//   TRIPMATE_DATA_MODE        "supabase" (default when the two values above
//                             are set) or "mock" for the offline demo
//
// Only the public publishable key ever goes into the app. Row Level
// Security on the database decides what each signed-in user may do. The
// service-role / secret key must never be added here.

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Where the app's data comes from.
enum DataMode {
  /// In-memory sample data. Nothing leaves the device. A "Demo data"
  /// banner is shown so it is never mistaken for real data.
  mock,

  /// The real Supabase backend.
  supabase,
}

class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseKey,
    required this.requestedMode,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabaseKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    requestedMode: String.fromEnvironment('TRIPMATE_DATA_MODE'),
  );

  final String supabaseUrl;
  final String supabaseKey;
  final String requestedMode;

  bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// The mode to run in, or null when the configuration is incomplete.
  /// There is no silent fallback to demo data: mock mode must be asked for.
  DataMode? get mode {
    final requested = requestedMode.trim().toLowerCase();
    if (requested == 'mock') return DataMode.mock;
    if (requested.isNotEmpty && requested != 'supabase') return null;
    return hasSupabase ? DataMode.supabase : null;
  }

  /// A human-readable reason why [mode] is null.
  String get problem {
    final requested = requestedMode.trim().toLowerCase();
    if (requested.isNotEmpty &&
        requested != 'mock' &&
        requested != 'supabase') {
      return 'TRIPMATE_DATA_MODE must be "supabase" or "mock", '
          'not "$requestedMode".';
    }
    final missing = [
      if (supabaseUrl.isEmpty) 'SUPABASE_URL',
      if (supabaseKey.isEmpty) 'SUPABASE_PUBLISHABLE_KEY',
    ];
    return 'Missing ${missing.join(' and ')}.';
  }

  /// Refuses keys that must never be shipped in a mobile app.
  String? get keyProblem {
    final k = supabaseKey;
    if (k.startsWith('sb_secret_')) {
      return 'SUPABASE_PUBLISHABLE_KEY holds a secret key. Use the '
          'publishable (anon) key; secret keys must stay on a server.';
    }
    if (_jwtRole(k) == 'service_role') {
      return 'SUPABASE_PUBLISHABLE_KEY holds the service-role key. Use the '
          'anon key; the service-role key must stay on a server.';
    }
    return null;
  }

  static String? _jwtRole(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = String.fromCharCodes(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final match = RegExp(r'"role"\s*:\s*"([^"]+)"').firstMatch(payload);
      return match?.group(1);
    } catch (_) {
      return null;
    }
  }
}

/// The active data mode. Defaults to [DataMode.mock] so widget tests run
/// offline; `main.dart` overrides it from [AppConfig].
final dataModeProvider = Provider<DataMode>((ref) => DataMode.mock);

/// The Supabase client. Only available in [DataMode.supabase];
/// `main.dart` (or a test) overrides it.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => throw StateError('Supabase is not configured in this build.'),
);

extension DemoModeRef on WidgetRef {
  /// True when running on in-memory demo data.
  bool get isDemo => read(dataModeProvider) == DataMode.mock;
}
