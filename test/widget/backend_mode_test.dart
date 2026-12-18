import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripmate/app/config_error_app.dart';
import 'package:tripmate/app/sync_gate.dart';
import 'package:tripmate/core/config/app_config.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/core/theme/app_theme.dart';
import 'package:tripmate/core/widgets/states.dart';
import 'package:tripmate/data/backend/backend.dart';
import 'package:tripmate/data/backend/mock_backend.dart';
import 'package:tripmate/features/auth/auth_controller.dart';

/// Signed in without a real Supabase client.
class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(userId: 'u-test');
}

/// Counts refresh calls; the sync result is set by the test.
class _FakeBackend extends MockBackend {
  _FakeBackend(super.ref);
  int refreshes = 0;
  @override
  DataMode get mode => DataMode.supabase;
  @override
  Future<void> refresh() async => refreshes++;
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<ProviderContainer> pumpGate(WidgetTester tester) async {
    late _FakeBackend backend;
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        dataModeProvider.overrideWithValue(DataMode.supabase),
        authProvider.overrideWith(_SignedIn.new),
        backendProvider.overrideWith((ref) => backend = _FakeBackend(ref)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const SyncGate(
            child: Scaffold(
              body: Column(children: [Text('APP CONTENT'), MockDataBanner()]),
            ),
          ),
        ),
      ),
    );
    container.read(backendProvider);
    expect(backend, isNotNull);
    return container;
  }

  testWidgets('first load shows a loading screen', (tester) async {
    final c = await pumpGate(tester);
    c.read(syncStatusProvider.notifier).started();
    await tester.pump();
    expect(find.text('Loading your trips…'), findsOneWidget);
    expect(find.text('APP CONTENT'), findsNothing);
  });

  testWidgets('failed first load shows the error with Retry', (tester) async {
    final c = await pumpGate(tester);
    c
        .read(syncStatusProvider.notifier)
        .failed(BackendFailure.offlineMessage, isNetwork: true);
    await tester.pump();
    expect(find.text("You're offline"), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect((c.read(backendProvider) as _FakeBackend).refreshes, 1);
  });

  testWidgets('later failures keep the data and show a strip', (tester) async {
    final c = await pumpGate(tester);
    c.read(syncStatusProvider.notifier).succeeded();
    await tester.pump();
    expect(find.text('APP CONTENT'), findsOneWidget);
    // Demo explanations are hidden when connected to the backend.
    expect(find.textContaining('Demo mode'), findsNothing);
    c
        .read(syncStatusProvider.notifier)
        .failed(BackendFailure.offlineMessage, isNetwork: true);
    await tester.pump();
    expect(find.text('APP CONTENT'), findsOneWidget);
    expect(find.textContaining('Offline'), findsOneWidget);
  });

  testWidgets('missing configuration explains itself', (tester) async {
    await tester.pumpWidget(
      const ConfigErrorApp(problem: 'Missing SUPABASE_URL.'),
    );
    expect(find.text('Backend not configured'), findsOneWidget);
    expect(find.text('Missing SUPABASE_URL.'), findsOneWidget);
  });
}
