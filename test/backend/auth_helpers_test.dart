import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:tripmate/core/utils/formatters.dart';
import 'package:tripmate/data/backend/backend_failure.dart';
import 'package:tripmate/features/auth/auth_controller.dart';

void main() {
  group('maskEmail', () {
    test('hides the middle of the name, keeps the domain', () {
      expect(maskEmail('traveller@example.com'), 'tr******r@example.com');
      expect(maskEmail('nadia@tripmate.dev'), 'na***a@tripmate.dev');
    });

    test('long names show at most 8 stars', () {
      expect(
        maskEmail('averyveryverylongname@example.com'),
        'av********e@example.com',
      );
    });

    test('very short names', () {
      expect(maskEmail('ab@x.io'), 'a*@x.io');
      expect(maskEmail('a@x.io'), 'a*@x.io');
      expect(maskEmail('abc@x.io'), 'ab***c@x.io');
    });

    test('never reveals the full local part', () {
      for (final e in ['john.smith@x.com', 'user+tag@x.com', 'ab12@x.com']) {
        expect(maskEmail(e), isNot(e));
        expect(maskEmail(e).endsWith(e.substring(e.indexOf('@'))), isTrue);
      }
    });

    test('leaves non-emails alone', () {
      expect(maskEmail('not-an-email'), 'not-an-email');
      expect(maskEmail('@x.com'), '@x.com');
    });
  });

  group('rate limits', () {
    test('reads the wait time Supabase reports', () {
      const e = AuthException(
        'For security purposes, you can only request this after 42 seconds.',
        statusCode: '429',
        code: 'over_email_send_rate_limit',
      );
      expect(AuthController.retryAfterOf(e), const Duration(seconds: 42));
    });

    test('falls back to the 60-second cooldown', () {
      const e = AuthException(
        'Email rate limit exceeded',
        statusCode: '429',
        code: 'over_email_send_rate_limit',
      );
      expect(AuthController.retryAfterOf(e), AuthController.resendCooldown);
    });

    test('other errors are not rate limits', () {
      const e = AuthException(
        'Token has expired or is invalid',
        statusCode: '403',
        code: 'otp_expired',
      );
      expect(AuthController.retryAfterOf(e), isNull);
      expect(AuthController.retryAfterOf(Exception('x')), isNull);
    });
  });

  group('code error messages', () {
    test('wrong or expired codes get one clear message', () {
      const e = AuthException(
        'Token has expired or is invalid',
        statusCode: '403',
        code: 'otp_expired',
      );
      expect(
        BackendFailure.from(e).message,
        'That code is wrong or has expired. Request a new one.',
      );
    });

    test('an unverified sign-in asks to verify', () {
      const e = AuthException(
        'Email not confirmed',
        statusCode: '400',
        code: 'email_not_confirmed',
      );
      expect(
        BackendFailure.from(e).message,
        'Please verify your email address first.',
      );
    });
  });
}
