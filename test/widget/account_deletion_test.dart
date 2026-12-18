// Account deletion in the app. The server side (what is deleted, what is
// kept as "Deleted user", and when deletion is refused) is tested in
// supabase/tests/database/14_account_deletion.test.sql and
// supabase/functions/delete-account/handler.test.ts. Here: the confirmation
// dialog, the demo-mode flow and the messages for server answers.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/features/auth/auth_controller.dart';
import 'package:tripmate/features/home/home_screen.dart';
import 'package:tripmate/features/profile/settings_screen.dart';

import 'interactions_test.dart' show Harness, start, finish;

Finder _dialogButton(String text) => find.descendant(
  of: find.byType(DeleteAccountDialog),
  matching: find.widgetWithText(FilledButton, text),
);

Future<void> _openDialog(Harness h) async {
  await h.go(AppRoutes.settings);
  await h.tap(find.widgetWithText(TextButton, 'Delete account'));
  await h.settle(500);
  expect(find.byType(DeleteAccountDialog), findsOneWidget);
}

void main() {
  testWidgets('the dialog explains the policy and needs DELETE typed', (
    tester,
  ) async {
    final h = await start(tester);
    await _openDialog(h);
    expect(find.textContaining('cannot be undone'), findsOneWidget);
    expect(find.textContaining('"Deleted user"'), findsOneWidget);

    FilledButton button() =>
        tester.widget<FilledButton>(_dialogButton('Delete account'));
    expect(button().onPressed, isNull, reason: 'disabled until confirmed');
    await tester.enterText(
      find.byKey(const Key('delete-account-confirm')),
      'delete me',
    );
    await tester.pump();
    expect(button().onPressed, isNull, reason: 'only the exact word works');
    await tester.enterText(
      find.byKey(const Key('delete-account-confirm')),
      'DELETE',
    );
    await tester.pump();
    expect(button().onPressed, isNotNull);

    await tester.tap(find.text('Cancel'));
    await h.settle(500);
    expect(find.byType(DeleteAccountDialog), findsNothing);
    expect(h.read(authProvider).isSignedIn, isTrue, reason: 'cancel keeps it');
    await finish(h);
  });

  testWidgets('confirming deletes (demo: signs out) and opens Home', (
    tester,
  ) async {
    final h = await start(tester);
    await _openDialog(h);
    await tester.enterText(
      find.byKey(const Key('delete-account-confirm')),
      'DELETE',
    );
    await tester.pump();
    await tester.tap(_dialogButton('Delete account'));
    await h.settle();
    expect(h.read(authProvider).isSignedIn, isFalse);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Your account was deleted'), findsOneWidget);
    await finish(h);
  });

  group('server answers become clear messages', () {
    test('owning shared trips names them', () {
      final f = AuthController.deleteAccountFailure(
        const sb.FunctionException(
          status: 409,
          details: {
            'error': 'owns_shared_trips',
            'trips': ['Sajek Clouds', 'Sylhet'],
          },
        ),
      );
      expect(f.message, contains('these trips: Sajek Clouds, Sylhet'));
      expect(f.message, contains('Transfer ownership'));
    });

    test('a session without the login code asks to sign in again', () {
      for (final status in [401, 403]) {
        final f = AuthController.deleteAccountFailure(
          sb.FunctionException(status: status),
        );
        expect(f.message, contains('sign in again'));
      }
    });

    test('other errors are generic and reveal nothing', () {
      final f = AuthController.deleteAccountFailure(
        const sb.FunctionException(
          status: 500,
          details: {'error': 'server_error'},
        ),
      );
      expect(
        f.message,
        'Your account could not be deleted. Please try again later.',
      );
    });
  });
}
