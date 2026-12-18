import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// A failed backend operation, with a message that is safe to show users.
class BackendFailure implements Exception {
  const BackendFailure(this.message, {this.isNetwork = false, this.cause});

  final String message;

  /// True when the device could not reach the server (offline, timeout).
  final bool isNetwork;

  /// The original error, for logs. Never shown to users.
  final Object? cause;

  static const offlineMessage =
      "Can't reach TripMate right now. Check your internet connection and "
      'try again.';

  /// Turns any error from Supabase or the network into a [BackendFailure].
  static BackendFailure from(Object error) {
    if (error is BackendFailure) return error;
    if (error is SocketException ||
        error is TimeoutException ||
        error is HandshakeException ||
        error is HttpException ||
        error.runtimeType.toString() == 'ClientException' ||
        (error is AuthRetryableFetchException)) {
      return BackendFailure(offlineMessage, isNetwork: true, cause: error);
    }
    if (error is PostgrestException) return _fromPostgrest(error);
    if (error is AuthException) return _fromAuth(error);
    if (error is StorageException) {
      final status = error.statusCode ?? '';
      if (status == '413') {
        return BackendFailure('That file is too large.', cause: error);
      }
      if (status == '403' || status == '401') {
        return BackendFailure(
          "You don't have permission to change that file.",
          cause: error,
        );
      }
      return BackendFailure(
        'The file could not be uploaded. Please try again.',
        cause: error,
      );
    }
    return BackendFailure(
      'Something went wrong. Please try again.',
      cause: error,
    );
  }

  static BackendFailure _fromPostgrest(PostgrestException e) {
    final code = e.code ?? '';
    final msg = e.message;
    // Messages raised by our own database functions are written for users.
    const friendlyCodes = {'P0001', 'P0002', '28000'};
    final generic =
        msg.contains('row-level security') ||
        msg.contains('permission denied') ||
        msg.contains('violates');
    if (friendlyCodes.contains(code) ||
        ((code == '42501' || code == '23514') && !generic)) {
      return BackendFailure(msg, cause: e);
    }
    switch (code) {
      case '42501':
        return BackendFailure(
          "You don't have permission to do that.",
          cause: e,
        );
      case '23505':
        return BackendFailure('That already exists.', cause: e);
      case '23503':
        return BackendFailure(
          'This refers to something that no longer exists. Refresh and '
          'try again.',
          cause: e,
        );
      case '23514':
      case '22P02':
      case '22023':
        return BackendFailure(
          'Some of the values are not allowed. Check the form and try again.',
          cause: e,
        );
      case 'PGRST301':
      case 'PGRST303':
        return BackendFailure(
          'Your session has expired. Please sign in again.',
          cause: e,
        );
      case 'PGRST116':
        return BackendFailure(
          'That item no longer exists. It may have been deleted.',
          cause: e,
        );
    }
    return BackendFailure(
      'The server could not complete that request. Please try again.',
      cause: e,
    );
  }

  static BackendFailure _fromAuth(AuthException e) {
    final code = e.code ?? '';
    final message = switch (code) {
      'invalid_credentials' => 'Incorrect email or password.',
      'email_not_confirmed' => 'Please verify your email address first.',
      'user_already_exists' ||
      'email_exists' => 'An account with this email already exists.',
      'weak_password' =>
        'Choose a stronger password: at least 8 characters with letters '
            'and numbers.',
      'same_password' => 'Choose a password you have not used before.',
      'otp_expired' => 'That code is wrong or has expired. Request a new one.',
      'over_email_send_rate_limit' || 'over_request_rate_limit' =>
        'Too many attempts. Please wait a minute and try again.',
      'session_not_found' || 'refresh_token_not_found' =>
        'Your session has expired. Please sign in again.',
      'reauthentication_needed' =>
        'For security, sign in again before changing your password.',
      'signup_disabled' => 'New sign-ups are currently turned off.',
      'email_address_invalid' => 'Enter a valid email address.',
      _ => null,
    };
    if (message != null) return BackendFailure(message, cause: e);
    if (e.statusCode == '429') {
      return BackendFailure(
        'Too many attempts. Please wait a minute and try again.',
        cause: e,
      );
    }
    if (e.message.toLowerCase().contains('token has expired or is invalid')) {
      return BackendFailure(
        'That code is wrong or has expired. Request a new one.',
        cause: e,
      );
    }
    return BackendFailure(
      e.message.isNotEmpty ? e.message : 'Sign-in failed. Please try again.',
      cause: e,
    );
  }

  @override
  String toString() => message;
}
