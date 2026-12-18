import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import 'auth_controller.dart';

/// Where to go after signing in, and why sign-in was asked for.
///
/// Set when a guest tries something that needs an account (booking a tour,
/// saving a favourite, ...). Sign-in, and sign-up after profile setup, send
/// the person back there. A plain holder, not reactive state: it is written
/// from the router's redirect, which may run while widgets build.
class AuthReturn {
  String? _path;
  String? _reason;

  /// The message for the sign-in screen, if sign-in was asked for.
  String? get reason => _reason;

  /// The page to return to, if any (not cleared).
  String? get path => _path;

  void remember(String path, String reason) {
    _path = path;
    _reason = reason;
  }

  /// The page to return to, or null. Clears it.
  String? take() {
    final p = _path;
    clear();
    return p;
  }

  void clear() {
    _path = null;
    _reason = null;
  }
}

final authReturnProvider = Provider<AuthReturn>((ref) => AuthReturn());

final _bookPath = RegExp(r'^/explore/trip/([^/]+)/book$');

/// After signing in: opens the remembered page (or Home). A tour's booking
/// form opens on top of the tour, so Back leads to the tour.
void goAfterSignIn(BuildContext context, AuthReturn r) {
  final path = r.take();
  if (path == null) {
    context.go(AppRoutes.home);
    return;
  }
  final book = _bookPath.firstMatch(Uri.parse(path).path);
  if (book != null) {
    context.go(AppRoutes.exploreTrip(book.group(1)!));
    context.push(path);
    return;
  }
  context.go(path);
}

/// The current page, for returning to it after sign-in.
String currentLocation(BuildContext context) =>
    GoRouter.of(context).routerDelegate.currentConfiguration.uri.toString();

/// For actions that need an account. Returns true when signed in.
/// Otherwise remembers [returnTo] (default: the current page), opens the
/// sign-in screen with [reason] and returns false.
bool requireSignIn(
  BuildContext context, {
  required String reason,
  String? returnTo,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(authProvider).isSignedIn) return true;
  container
      .read(authReturnProvider)
      .remember(returnTo ?? currentLocation(context), reason);
  context.push(AppRoutes.signIn);
  return false;
}
