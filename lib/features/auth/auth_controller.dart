// Authentication.
//
// Backend mode (DataMode.supabase) uses Supabase Auth: email + password,
// 6-digit email codes for sign-up verification and password reset, and a
// session that supabase_flutter keeps on the device and refreshes.
//
// Signing in is two steps. The password gives a session the database keeps
// closed (migration 019); the `login-code` Edge Function emails a 6-digit
// code to the account's registered address, and the database checks it
// (public.verify_login_code). Only then is the user signed in here. The app
// never creates, sees or checks a code itself.
//
// Demo mode (DataMode.mock) keeps the original UI-phase behaviour: no
// password is checked, stored or sent anywhere, no email is sent, and the
// code steps are skipped; signing in always signs in as the demo user.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/app_config.dart';
import '../../core/services/preferences.dart';
import '../../data/backend/backend.dart';
import '../../data/mock/mock_data.dart';
import '../../data/repositories/repositories.dart';

class AuthState {
  const AuthState({
    this.userId,
    this.pendingEmail,
    this.email,
    this.displayName,
    this.recoveryEmail,
    this.loginEmail,
  });

  /// The signed-in user's id, or null when signed out.
  final String? userId;

  /// Email awaiting verification after sign-up.
  final String? pendingEmail;

  /// The signed-in user's email and name, from the auth session.
  final String? email;
  final String? displayName;

  /// Email a password-reset code was sent to.
  final String? recoveryEmail;

  /// The password was right, and the login email code is still needed.
  /// Not signed in until the database accepts the code.
  final String? loginEmail;

  bool get isSignedIn => userId != null;
}

class AuthFailure implements Exception {
  const AuthFailure(
    this.message, {
    this.needsVerification = false,
    this.retryAfter,
    this.needsNewCode = false,
    this.signInAgain = false,
  });
  final String message;

  /// The code can no longer be used (expired, replaced or too many wrong
  /// tries): the user should request a new one.
  final bool needsNewCode;

  /// The sign-in attempt is over (session ended): start again from the
  /// sign-in form.
  final bool signInAgain;

  /// The account exists but its email is not verified yet; the UI should
  /// open the verification screen.
  final bool needsVerification;

  /// Set when Supabase rate-limited an email request: how long to wait
  /// before asking for another code.
  final Duration? retryAfter;

  @override
  String toString() => message;
}

final authProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  /// Demo mode only: entering this email shows the error state.
  static const demoErrorEmail = 'error@example.com';

  /// Seconds before another code may be requested. Matches Supabase's
  /// default email rate limit (one email per address per 60 seconds).
  static const resendCooldown = Duration(seconds: 60);

  /// Name typed at sign-up, kept so "Change email" can refill the form.
  String? pendingName;

  /// True while a password-reset session is open. The user is not treated
  /// as signed in during it.
  bool _recovering = false;
  bool _recoveryVerified = false;

  /// Session id whose login code the database accepted (UI hint only).
  String? _verifiedSession;

  /// Set when the first login code could not be sent during sign-in; the
  /// code screen shows it and offers "Resend code".
  AuthFailure? loginCodeIssue;

  /// When the current login code expires, as the server reported it.
  DateTime? loginCodeExpiresAt;

  bool get _isMock => ref.read(dataModeProvider) == DataMode.mock;
  sb.SupabaseClient get _db => ref.read(supabaseClientProvider);

  @override
  AuthState build() {
    final prefs = ref.read(sharedPreferencesProvider);
    if (ref.watch(dataModeProvider) == DataMode.mock) {
      final remembered = prefs.getBool(PrefKeys.rememberMe) ?? false;
      return AuthState(userId: remembered ? mockCurrentUserId : null);
    }

    final auth = ref.watch(supabaseClientProvider).auth;
    _verifiedSession = prefs.getString(PrefKeys.loginVerifiedSession);
    final sub = auth.onAuthStateChange.listen(
      _onAuthEvent,
      onError: (Object e) => debugPrint('TripMate: auth stream error: $e'),
    );
    ref.onDispose(sub.cancel);

    // Load in the background: a saved session's data, or for a guest the
    // public tours they may browse.
    scheduleMicrotask(() => ref.read(backendProvider).refresh());
    final restored = _stateFor(auth.currentSession);
    if (restored.loginEmail != null) {
      // Restarted during the code step: ask the server where it stands.
      scheduleMicrotask(_checkLoginStatus);
    }
    if (!restored.isSignedIn &&
        restored.pendingEmail == null &&
        restored.loginEmail == null) {
      // A sign-up waiting for its code before the app was closed.
      final pending = prefs.getString(PrefKeys.pendingEmail);
      if (pending != null) return AuthState(pendingEmail: pending);
    }
    return restored;
  }

  /// Supabase's own record of a confirmed email. Never a client-side flag.
  static bool _isVerified(sb.User user) => user.emailConfirmedAt != null;

  /// Sign-in methods that already proved the email (a code from Supabase
  /// Auth: sign-up verification, password reset).
  static const _emailedCodeMethods = {
    'otp',
    'magiclink',
    'email/signup',
    'invite',
    'recovery',
    'email_change',
  };

  /// Claims of the session's access token (already checked by Supabase).
  static Map<String, dynamic> _claims(sb.Session s) {
    try {
      final part = s.accessToken.split('.')[1];
      final json = utf8.decode(base64Url.decode(base64Url.normalize(part)));
      final claims = jsonDecode(json);
      return claims is Map<String, dynamic> ? claims : const {};
    } catch (_) {
      return const {};
    }
  }

  static String? sessionIdOf(sb.Session s) {
    final id = _claims(s)['session_id'];
    return id is String ? id : null;
  }

  bool _loginVerified(sb.Session s) {
    final amr = _claims(s)['amr'];
    if (amr is List &&
        amr.any((a) => a is Map && _emailedCodeMethods.contains(a['method']))) {
      return true;
    }
    final id = sessionIdOf(s);
    return id != null && id == _verifiedSession;
  }

  AuthState _stateFor(sb.Session? session) {
    final user = session?.user;
    if (user == null) return const AuthState();
    if (!_isVerified(user)) {
      // A session for an unconfirmed email (possible if the project turns
      // email confirmation off) never counts as signed in.
      return AuthState(pendingEmail: user.email);
    }
    if (!_loginVerified(session!)) {
      // Password accepted; the login email code is still outstanding.
      return AuthState(loginEmail: user.email);
    }
    final name = user.userMetadata?['full_name'];
    return AuthState(
      userId: user.id,
      email: user.email,
      displayName: name is String ? name : null,
    );
  }

  void _setSession(sb.Session? session) {
    final before = state.userId;
    state = _stateFor(session);
    if (state.isSignedIn && session!.user.id != before) {
      unawaited(ref.read(backendProvider).refresh());
    }
  }

  Future<void> _markLoginVerified(sb.Session session) async {
    _verifiedSession = sessionIdOf(session);
    final prefs = ref.read(sharedPreferencesProvider);
    if (_verifiedSession != null) {
      await prefs.setString(PrefKeys.loginVerifiedSession, _verifiedSession!);
    }
    loginCodeIssue = null;
    loginCodeExpiresAt = null;
    _setSession(session);
  }

  /// After a restart during the code step: the server may already have
  /// accepted this session's code.
  Future<void> _checkLoginStatus() async {
    final session = _db.auth.currentSession;
    if (session == null || state.loginEmail == null) return;
    try {
      final res = await _db.rpc('login_challenge_status');
      if (!ref.mounted) return;
      if (res is Map && res['verified'] == true) {
        await _markLoginVerified(session);
      } else if (res is Map && res['expires_at'] is String) {
        loginCodeExpiresAt = DateTime.tryParse(res['expires_at'] as String);
      }
    } catch (e) {
      debugPrint('TripMate: login status check failed: ${e.runtimeType}');
    }
  }

  void _onAuthEvent(sb.AuthState event) {
    if (_recovering) return;
    switch (event.event) {
      case sb.AuthChangeEvent.signedIn:
      case sb.AuthChangeEvent.tokenRefreshed:
      case sb.AuthChangeEvent.userUpdated:
      case sb.AuthChangeEvent.initialSession:
        if (event.session?.user != null) _setSession(event.session);
      case sb.AuthChangeEvent.signedOut:
        if (state.loginEmail != null) state = const AuthState();
        if (state.isSignedIn) {
          ref.read(backendProvider).clear();
          state = const AuthState();
          // Now a guest: load the public tours again.
          unawaited(ref.read(backendProvider).refresh());
        }
      default:
        break;
    }
  }

  bool get onboardingSeen =>
      ref.read(sharedPreferencesProvider).getBool(PrefKeys.onboardingSeen) ??
      false;

  String? get rememberedEmail =>
      ref.read(sharedPreferencesProvider).getString(PrefKeys.rememberedEmail);

  void completeOnboarding() => ref
      .read(sharedPreferencesProvider)
      .setBool(PrefKeys.onboardingSeen, true);

  Future<void> _remember(String email, bool rememberMe) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(PrefKeys.rememberMe, rememberMe);
    if (rememberMe) {
      await prefs.setString(PrefKeys.rememberedEmail, email.trim());
    } else {
      await prefs.remove(PrefKeys.rememberedEmail);
    }
  }

  Future<void> _setPending(String? email) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (email == null) {
      await prefs.remove(PrefKeys.pendingEmail);
    } else {
      await prefs.setString(PrefKeys.pendingEmail, email);
    }
  }

  AuthFailure _failure(Object e) {
    if (e is AuthFailure) return e;
    final wait = retryAfterOf(e);
    if (wait != null) {
      return AuthFailure(
        'Too many requests. You can ask for a new code in '
        '${wait.inSeconds} seconds.',
        retryAfter: wait,
      );
    }
    return AuthFailure(BackendFailure.from(e).message);
  }

  /// Reads the wait time from a Supabase email rate-limit error, e.g.
  /// "For security purposes, you can only request this after 42 seconds."
  static Duration? retryAfterOf(Object e) {
    if (e is! sb.AuthException) return null;
    final limited =
        e.code == 'over_email_send_rate_limit' ||
        e.code == 'over_request_rate_limit' ||
        e.statusCode == '429';
    if (!limited) return null;
    final m = RegExp(r'after (\d+) seconds?').firstMatch(e.message);
    return m == null
        ? resendCooldown
        : Duration(seconds: int.parse(m.group(1)!));
  }

  // ------------------------------------------------------------ Sign in --

  Future<void> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    final address = email.trim();
    if (_isMock) {
      await mockLatency(900);
      if (address.toLowerCase() == demoErrorEmail) {
        throw const AuthFailure(
          'Incorrect email or password. Please try again.',
        );
      }
      await _remember(address, rememberMe);
      state = const AuthState(userId: mockCurrentUserId);
      return;
    }

    try {
      final res = await _db.auth.signInWithPassword(
        email: address,
        password: password,
      );
      await _remember(address, rememberMe);
      await _setPending(null);
      _setSession(res.session);
      if (state.loginEmail == null) return;
      // Step 2: email a code to the registered address. A problem here does
      // not undo step 1; the code screen shows it and offers a resend.
      loginCodeIssue = null;
      try {
        await _requestLoginCode();
      } on AuthFailure catch (f) {
        loginCodeIssue = f;
      }
    } on sb.AuthException catch (e) {
      if (e.code == 'email_not_confirmed') {
        state = AuthState(pendingEmail: address);
        await _setPending(address);
        try {
          await _db.auth.resend(type: sb.OtpType.signup, email: address);
        } catch (_) {
          // The user can tap "Resend code" on the next screen.
        }
        throw const AuthFailure(
          'Please verify your email first. We sent a new 6-digit code.',
          needsVerification: true,
        );
      }
      throw _failure(e);
    } catch (e) {
      throw _failure(e);
    }
  }

  // -------------------------------------------------- Login email code --

  /// Asks the server to email a new login code. The response never holds
  /// the code.
  Future<void> _requestLoginCode() async {
    final session = _db.auth.currentSession;
    if (session == null) {
      state = const AuthState();
      throw const AuthFailure(
        'Your sign-in has ended. Please sign in again.',
        signInAgain: true,
      );
    }
    try {
      final res = await _db.functions.invoke('login-code');
      final data = res.data;
      if (data is Map && data['status'] == 'verified') {
        await _markLoginVerified(session);
        return;
      }
      if (data is Map && data['expires_at'] is String) {
        loginCodeExpiresAt = DateTime.tryParse(data['expires_at'] as String);
      }
    } on sb.FunctionException catch (e) {
      throw codeSendFailure(e);
    } catch (e) {
      throw _failure(e);
    }
  }

  /// The message for a failed `login-code` call (public for tests).
  @visibleForTesting
  static AuthFailure codeSendFailure(sb.FunctionException e) {
    final details = e.details;
    final error = details is Map ? details['error'] : null;
    if (e.status == 429) {
      final wait = details is Map && details['retry_after'] is num
          ? Duration(seconds: (details['retry_after'] as num).ceil())
          : resendCooldown;
      final hourly = details is Map && details['status'] == 'rate_limited';
      return AuthFailure(
        hourly
            ? 'Too many codes were requested. You can ask for a new code '
                  'in ${_minutesOrSeconds(wait)}.'
            : 'A code was sent recently. You can ask for a new one in '
                  '${wait.inSeconds} seconds.',
        retryAfter: wait,
      );
    }
    if (e.status == 401) {
      return const AuthFailure(
        'Your sign-in has ended. Please sign in again.',
        signInAgain: true,
      );
    }
    if (error == 'email_not_configured') {
      return const AuthFailure(
        'Sign-in codes cannot be emailed right now. Please try again later.',
      );
    }
    // The server refuses accounts that cannot receive a code. Resending
    // would not help, so the person goes back to sign in.
    if (error == 'email_not_confirmed') {
      return const AuthFailure(
        'Confirm your email address first, using the code we sent when you '
        'signed up.',
        signInAgain: true,
      );
    }
    if (error == 'email_not_eligible') {
      return const AuthFailure(
        'This account has no valid email address for sign-in codes. Please '
        'contact support.',
        signInAgain: true,
      );
    }
    if (error == 'account_suspended') {
      return const AuthFailure(
        'This account is suspended. Please contact support.',
        signInAgain: true,
      );
    }
    return const AuthFailure(
      'We could not send the code email. Check your connection and tap '
      '"Resend code".',
    );
  }

  static String _minutesOrSeconds(Duration d) => d.inSeconds >= 120
      ? '${(d.inSeconds / 60).ceil()} minutes'
      : '${d.inSeconds} seconds';

  /// Checks the login [code] with the server. Signed in only when the
  /// database accepts it.
  Future<void> verifyLogin(String code) async {
    if (_isMock) {
      // Demo mode skips the code step (no email exists to send it to).
      await mockLatency(600);
      state = const AuthState(userId: mockCurrentUserId);
      return;
    }
    final token = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(token)) {
      throw const AuthFailure('Enter the 6 digits from the email.');
    }
    final session = _db.auth.currentSession;
    if (session == null || state.loginEmail == null) {
      state = const AuthState();
      throw const AuthFailure(
        'Your sign-in has ended. Please sign in again.',
        signInAgain: true,
      );
    }
    final Object? res;
    try {
      res = await _db.rpc('verify_login_code', params: {'p_code': token});
    } catch (e) {
      throw _failure(e);
    }
    final failure = loginCodeFailure(res);
    if (failure != null) throw failure;
    await _markLoginVerified(session);
  }

  /// What the server's answer to a login code means for the user: null when
  /// the code was accepted, otherwise the message to show.
  static AuthFailure? loginCodeFailure(Object? res) {
    final status = res is Map ? res['status'] : null;
    switch (status) {
      case 'verified':
        return null;
      case 'invalid':
        final left = res is Map ? res['attempts_left'] : null;
        return AuthFailure(
          left == 1
              ? 'That code is incorrect. 1 attempt left.'
              : 'That code is incorrect. $left attempts left.',
        );
      case 'locked':
        return const AuthFailure(
          'Too many incorrect attempts. Request a new code.',
          needsNewCode: true,
        );
      case 'expired':
        return const AuthFailure(
          'This code has expired. Request a new code.',
          needsNewCode: true,
        );
      case 'invalid_format':
        return const AuthFailure('Enter the 6 digits from the email.');
      default:
        return const AuthFailure(
          'This code is no longer valid. Request a new code.',
          needsNewCode: true,
        );
    }
  }

  Future<void> resendLoginCode() async {
    if (_isMock) return mockLatency(500);
    if (state.loginEmail == null) {
      throw const AuthFailure(
        'Your sign-in has ended. Please sign in again.',
        signInAgain: true,
      );
    }
    loginCodeIssue = null;
    await _requestLoginCode();
  }

  /// Leaves the code step ("Use a different account"): ends the
  /// password-only session on the server and returns to browsing as a guest.
  Future<void> cancelLogin() async {
    loginCodeIssue = null;
    loginCodeExpiresAt = null;
    if (!_isMock && _db.auth.currentSession != null) {
      try {
        await _db.auth.signOut(scope: sb.SignOutScope.local);
      } catch (_) {}
    }
    state = const AuthState();
    if (!_isMock) unawaited(ref.read(backendProvider).refresh());
  }

  // ------------------------------------------------------------ Sign up --

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final address = email.trim();
    if (_isMock) {
      await mockLatency(1000);
      if (address.toLowerCase() == demoErrorEmail) {
        throw const AuthFailure('An account with this email already exists.');
      }
      final users = ref.read(usersProvider.notifier);
      final me = ref
          .read(usersProvider)
          .firstWhere((u) => u.id == mockCurrentUserId);
      users.update(me.copyWith(name: name.trim(), email: address));
      pendingName = name.trim();
      // Demo mode skips the email code step: no email is sent.
      state = const AuthState(userId: mockCurrentUserId);
      return;
    }

    try {
      final res = await _db.auth.signUp(
        email: address,
        password: password,
        data: {'full_name': name.trim()},
      );
      final user = res.user;
      // Supabase answers an existing, confirmed email with a user that has
      // no identities (it does not send a code).
      if (user != null && (user.identities?.isEmpty ?? false)) {
        throw const AuthFailure(
          'An account with this email already exists. Sign in instead.',
        );
      }
      pendingName = name.trim();
      if (res.session != null && user != null && _isVerified(user)) {
        // Email confirmation is turned off on this project.
        _setSession(res.session);
      } else {
        // The code was sent to exactly the address the user typed.
        state = AuthState(pendingEmail: address);
        await _setPending(address);
      }
    } catch (e) {
      throw _failure(e);
    }
  }

  Future<void> verifyEmail(String code) async {
    if (_isMock) {
      // Demo mode skips the code step (no email exists to send it to).
      await mockLatency(600);
      state = const AuthState(userId: mockCurrentUserId);
      return;
    }
    final email = state.pendingEmail;
    if (email == null) {
      throw const AuthFailure(
        'We lost track of your email. Go back and sign in again.',
      );
    }
    final token = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(token)) {
      throw const AuthFailure('Enter the 6 digits from the email.');
    }
    try {
      final res = await _db.auth.verifyOTP(
        type: sb.OtpType.signup,
        email: email,
        token: token,
      );
      // Only trust what Supabase returns: a live session for a user whose
      // email it has confirmed.
      final user = res.session?.user ?? res.user;
      if (res.session == null || user == null || !_isVerified(user)) {
        throw const AuthFailure(
          'We could not confirm your email. Request a new code and try again.',
        );
      }
      await _remember(email, true);
      await _setPending(null);
      // This session came from the emailed code, so it is fully signed in.
      _setSession(res.session);
    } catch (e) {
      throw _failure(e);
    }
  }

  /// Abandons a sign-up that is waiting for its code ("Change email").
  /// The unconfirmed account cannot sign in and is harmless.
  Future<void> cancelVerification() async {
    await _setPending(null);
    if (!_isMock && _db.auth.currentSession != null) {
      try {
        await _db.auth.signOut(scope: sb.SignOutScope.local);
      } catch (_) {}
    }
    state = const AuthState();
  }

  Future<void> resendVerification() async {
    if (_isMock) return mockLatency(700);
    final email = state.pendingEmail;
    if (email == null) {
      throw const AuthFailure('Go back and sign up again.');
    }
    try {
      await _db.auth.resend(type: sb.OtpType.signup, email: email);
    } catch (e) {
      throw _failure(e);
    }
  }

  // ----------------------------------------------------- Password reset --

  Future<void> sendPasswordReset(String email) async {
    final address = email.trim();
    if (_isMock) {
      await mockLatency(900);
      if (address.toLowerCase() == demoErrorEmail) {
        throw const AuthFailure(
          'We could not send the email right now. Check your connection.',
        );
      }
      return;
    }
    try {
      await _db.auth.resetPasswordForEmail(address);
      _recoveryVerified = false;
      // Keep a signed-in user signed in ("Change password" in Settings).
      state = AuthState(
        userId: state.userId,
        email: state.email,
        displayName: state.displayName,
        recoveryEmail: address,
      );
    } catch (e) {
      throw _failure(e);
    }
  }

  /// Sets a new password using the 6-digit [code] from the reset email,
  /// then signs out so the user signs in with the new password.
  Future<void> resetPassword(String newPassword, {String? code}) async {
    if (_isMock) return mockLatency(900);
    final email = state.recoveryEmail;
    if (email == null) {
      throw const AuthFailure('Request a new reset code first.');
    }
    _recovering = true;
    try {
      if (!_recoveryVerified) {
        if (code == null || code.trim().length != 6) {
          throw const AuthFailure('Enter the 6-digit code from the email.');
        }
        await _db.auth.verifyOTP(
          type: sb.OtpType.recovery,
          email: email,
          token: code.trim(),
        );
        _recoveryVerified = true;
      }
      await _db.auth.updateUser(sb.UserAttributes(password: newPassword));
      await _db.auth.signOut(scope: sb.SignOutScope.local);
      _recoveryVerified = false;
      if (state.isSignedIn) ref.read(backendProvider).clear();
      await ref
          .read(sharedPreferencesProvider)
          .setBool(PrefKeys.rememberMe, false);
      state = const AuthState();
    } catch (e) {
      throw _failure(e);
    } finally {
      _recovering = false;
    }
  }

  /// True once the reset code has been accepted, so a retry (for example
  /// after a weak password) only needs the new password.
  bool get recoveryCodeAccepted => _recoveryVerified;

  // ----------------------------------------------------- Delete account --

  /// Deletes the signed-in account with the `delete-account` Edge Function
  /// (the rules are in migration 023: trips the user owns with other people
  /// in them block it; records other members need are kept as "Deleted
  /// user"), then signs out on this device. Throws a [BackendFailure] with a
  /// message for the user. Demo mode has no server account: it signs out.
  Future<void> deleteAccount() async {
    if (_isMock) {
      await mockLatency(600);
      await signOut();
      return;
    }
    try {
      await _db.functions.invoke(
        'delete-account',
        body: const {'confirm': 'DELETE'},
      );
    } on sb.FunctionException catch (e) {
      throw deleteAccountFailure(e);
    } catch (e) {
      throw BackendFailure.from(e);
    }
    await signOut();
  }

  /// The message for a failed `delete-account` call (public for tests).
  @visibleForTesting
  static BackendFailure deleteAccountFailure(sb.FunctionException e) {
    final details = e.details;
    final error = details is Map ? details['error'] : null;
    if (e.status == 409 || error == 'owns_shared_trips') {
      final trips = details is Map && details['trips'] is List
          ? (details['trips'] as List).whereType<String>().toList()
          : const <String>[];
      final which = trips.isEmpty
          ? 'trips'
          : 'these trips: ${trips.join(', ')}';
      return BackendFailure(
        'You own $which, and other people are part of them. Transfer '
        'ownership to another member, or delete the trip, then try again.',
        cause: e,
      );
    }
    if (e.status == 401 || e.status == 403) {
      return BackendFailure(
        'For your security, sign out and sign in again, then delete your '
        'account.',
        cause: e,
      );
    }
    return BackendFailure(
      'Your account could not be deleted. Please try again later.',
      cause: e,
    );
  }

  // ----------------------------------------------------------- Sign out --

  Future<void> signOut() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (_isMock) {
      await mockLatency(400);
      await prefs.setBool(PrefKeys.rememberMe, false);
      state = const AuthState();
      return;
    }
    try {
      await _db.auth.signOut();
    } catch (_) {
      // Offline: forget the session on this device anyway.
      try {
        await _db.auth.signOut(scope: sb.SignOutScope.local);
      } catch (_) {}
    }
    await prefs.setBool(PrefKeys.rememberMe, false);
    await prefs.remove(PrefKeys.loginVerifiedSession);
    _verifiedSession = null;
    await _setPending(null);
    ref.read(backendProvider).clear();
    state = const AuthState();
    // Now a guest: load the public tours again.
    unawaited(ref.read(backendProvider).refresh());
  }
}
