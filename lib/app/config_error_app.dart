import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// Shown instead of the app when the backend configuration is missing or
/// unsafe. The app never falls back to demo data on its own.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key, required this.problem});

  final String problem;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TripMate',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(useGoogleFonts: false),
      darkTheme: AppTheme.dark(useGoogleFonts: false),
      home: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 40),
              const Icon(LucideIcons.plugZap, size: 48),
              const SizedBox(height: 16),
              const Text(
                'Backend not configured',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(problem, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              const Text(
                'Run the app with your Supabase project settings:\n\n'
                'flutter run --dart-define-from-file=.env\n\n'
                'Copy .env.example to .env and fill in SUPABASE_URL and '
                'SUPABASE_PUBLISHABLE_KEY (the public key only).\n\n'
                'To try the app offline with sample data instead, add '
                'TRIPMATE_DATA_MODE=mock.',
                style: TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
