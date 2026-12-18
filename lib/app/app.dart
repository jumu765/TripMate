import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/services/preferences.dart';
import '../core/theme/app_theme.dart';
import 'phone_frame.dart';
import 'router.dart';
import 'sync_gate.dart';

class TripMateApp extends ConsumerWidget {
  const TripMateApp({super.key, this.useGoogleFonts = true});

  /// Tests pass false so no fonts are fetched from the network.
  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'TripMate',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(useGoogleFonts: useGoogleFonts),
      darkTheme: AppTheme.dark(useGoogleFonts: useGoogleFonts),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      // go_router and fl_chart still import the legacy
      // `package:flutter/material.dart`. The bridge passes our theme to
      // them. Remove it once those packages migrate to `material_ui`.
      // On wide web windows the whole app is shown inside a phone frame;
      // elsewhere PhoneFrame returns the app unchanged.
      builder: (context, child) => PhoneFrame(
        // ignore: deprecated_member_use
        child: MaterialUiCompatibilityBridge(child: SyncGate(child: child!)),
      ),
    );
  }
}
