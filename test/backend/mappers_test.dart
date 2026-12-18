import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tripmate/core/config/app_config.dart';
import 'package:tripmate/data/backend/backend_failure.dart';
import 'package:tripmate/data/backend/mappers.dart';

void main() {
  group('money conversion is exact', () {
    test('NUMERIC to paisa', () {
      expect(paisaFrom('19549.75'), 1954975);
      expect(paisaFrom(19549.75), 1954975);
      expect(paisaFrom(-6249.25), -624925);
      expect(paisaFrom('-0.05'), -5);
      expect(paisaFrom(100), 10000);
      expect(paisaFrom('7'), 700);
      expect(paisaFrom('0.5'), 50);
      expect(paisaFrom(0.1 + 0.2), 30); // 0.30000000000000004
      expect(paisaFrom(null), 0);
    });

    test('paisa to NUMERIC string', () {
      expect(moneyString(0), '0.00');
      expect(moneyString(5), '0.05');
      expect(moneyString(100001), '1000.01');
      expect(moneyString(-150), '-1.50');
      for (final p in [1, 99, 100, 12345, 999999999]) {
        expect(paisaFrom(moneyString(p)), p);
      }
    });

    test('dates and times', () {
      expect(dateString(DateTime(2026, 3, 7)), '2026-03-07');
      expect(dateFrom('2026-03-07'), DateTime(2026, 3, 7));
      expect(timeString(DateTime(2026, 1, 1, 9, 5)), '09:05');
    });

    test('enum names match the database', () {
      expect(settlementMethodToDb('bKash'), 'bkash');
      expect(settlementMethodToDb('Bank transfer'), 'bank_transfer');
      expect(settlementMethodFromDb('nagad'), 'Nagad');
      expect(settlementMethodFromDb('mystery'), 'Other');
    });
  });

  group('configuration', () {
    test('no silent fallback to demo data', () {
      const empty = AppConfig(
        supabaseUrl: '',
        supabaseKey: '',
        requestedMode: '',
      );
      expect(empty.mode, isNull);
      expect(empty.problem, contains('SUPABASE_URL'));
      const mock = AppConfig(
        supabaseUrl: '',
        supabaseKey: '',
        requestedMode: 'mock',
      );
      expect(mock.mode, DataMode.mock);
      const real = AppConfig(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseKey: 'sb_publishable_abc',
        requestedMode: '',
      );
      expect(real.mode, DataMode.supabase);
      expect(real.keyProblem, isNull);
      const typo = AppConfig(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseKey: 'sb_publishable_abc',
        requestedMode: 'live',
      );
      expect(typo.mode, isNull);
    });

    test('refuses secret and service-role keys', () {
      const secret = AppConfig(
        supabaseUrl: 'https://x.supabase.co',
        supabaseKey: 'sb_secret_abc',
        requestedMode: '',
      );
      expect(secret.keyProblem, isNotNull);
      // {"alg":"HS256"}.{"role":"service_role"}.sig
      const serviceRole = AppConfig(
        supabaseUrl: 'https://x.supabase.co',
        supabaseKey: 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.sig',
        requestedMode: '',
      );
      expect(serviceRole.keyProblem, contains('service-role'));
      const anon = AppConfig(
        supabaseUrl: 'https://x.supabase.co',
        supabaseKey: 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.sig',
        requestedMode: '',
      );
      expect(anon.keyProblem, isNull);
    });
  });

  group('errors become readable messages', () {
    test('messages written by database functions are kept', () {
      final f = BackendFailure.from(
        const PostgrestException(message: 'This trip is full', code: 'P0001'),
      );
      expect(f.message, 'This trip is full');
    });

    test('raw policy errors are replaced', () {
      final f = BackendFailure.from(
        const PostgrestException(
          message:
              'new row violates row-level security policy for table "trips"',
          code: '42501',
        ),
      );
      expect(f.message, "You don't have permission to do that.");
    });

    test('network problems are flagged as offline', () {
      final f = BackendFailure.from(
        const SocketException('Failed host lookup'),
      );
      expect(f.isNetwork, isTrue);
      expect(f.message, BackendFailure.offlineMessage);
    });

    test('auth errors', () {
      final f = BackendFailure.from(
        const AuthApiException(
          'Invalid login credentials',
          code: 'invalid_credentials',
        ),
      );
      expect(f.message, 'Incorrect email or password.');
    });
  });
}
