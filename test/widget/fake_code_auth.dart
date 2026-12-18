// Widget tests only: a stand-in for the Supabase server's email codes, so
// the code screens can be exercised in demo mode (which skips codes).
//
// Each code is random (Random.secure), never a fixed value. Login codes
// follow the server's rules from migration 019 (5 tries, expiry, one use,
// a new code replaces the old one), and the answers are mapped to messages
// by the app's own AuthController.loginCodeFailure.

import 'dart:math';

import 'package:tripmate/data/mock/mock_data.dart';
import 'package:tripmate/features/auth/auth_controller.dart';

class FakeCodeAuth extends AuthController {
  static final _random = Random.secure();

  static String _newCode() =>
      List.generate(6, (_) => _random.nextInt(10)).join();

  /// The latest login code "emailed" to the user.
  String? loginCode;

  /// The latest sign-up verification code "emailed" to the user.
  String? signUpCode;

  int attempts = 0;
  bool used = false;
  bool expired = false;
  int loginCodesSent = 0;

  void _issueLoginCode() {
    loginCode = _newCode();
    attempts = 0;
    used = false;
    expired = false;
    loginCodesSent++;
    loginCodeExpiresAt = DateTime.now().add(const Duration(minutes: 5));
  }

  /// Makes the current login code run out (as if 5 minutes had passed).
  void expireLoginCode() {
    expired = true;
    loginCodeExpiresAt = DateTime.now().subtract(const Duration(seconds: 1));
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    loginCodeIssue = null;
    state = AuthState(loginEmail: email.trim());
    _issueLoginCode();
  }

  Map<String, Object?> _check(String code) {
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      return {'status': 'invalid_format'};
    }
    if (loginCode == null || used) return {'status': 'no_code'};
    if (expired) return {'status': 'expired'};
    if (attempts >= 5) return {'status': 'locked'};
    if (code == loginCode) {
      used = true;
      return {'status': 'verified'};
    }
    attempts++;
    final left = 5 - attempts;
    return left <= 0
        ? {'status': 'locked'}
        : {'status': 'invalid', 'attempts_left': left};
  }

  @override
  Future<void> verifyLogin(String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (state.loginEmail == null) {
      throw const AuthFailure(
        'Your sign-in has ended. Please sign in again.',
        signInAgain: true,
      );
    }
    final failure = AuthController.loginCodeFailure(_check(code));
    if (failure != null) throw failure;
    state = const AuthState(userId: mockCurrentUserId);
  }

  @override
  Future<void> resendLoginCode() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _issueLoginCode();
  }

  @override
  Future<void> cancelLogin() async {
    loginCode = null;
    loginCodeExpiresAt = null;
    state = const AuthState();
  }

  @override
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    pendingName = name.trim();
    signUpCode = _newCode();
    state = AuthState(pendingEmail: email.trim());
  }

  @override
  Future<void> verifyEmail(String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (code != signUpCode) {
      throw const AuthFailure(
        'That code is not valid. Check the email and try again.',
      );
    }
    signUpCode = null;
    state = const AuthState(userId: mockCurrentUserId);
  }

  @override
  Future<void> resendVerification() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    signUpCode = _newCode();
  }
}

/// A 6-digit code different from [code].
String otherCode(String code) =>
    ((int.parse(code) + 1) % 1000000).toString().padLeft(6, '0');
