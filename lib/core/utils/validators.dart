import 'formatters.dart';

/// Form validators. Each returns an error message, or null when valid.
abstract final class Validators {
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? required(String? value, [String field = 'This field']) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_email.hasMatch(value.trim())) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 8) return 'Use at least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
        !RegExp(r'\d').hasMatch(value)) {
      return 'Include at least one letter and one number';
    }
    return null;
  }

  static String? name(String? value) {
    if (value == null || value.trim().isEmpty) return 'Name is required';
    if (value.trim().length < 2) return 'Name is too short';
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) return null; // optional
    final digits = value.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.length < 8 || digits.length > 15) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  static String? amount(String? value, {bool allowZero = false}) {
    if (value == null || value.trim().isEmpty) return 'Amount is required';
    final cents = Money.parse(value);
    if (cents == null) {
      return RegExp(r'^\s*-?[\d,]*\.\d{3,}\s*$').hasMatch(value)
          ? 'Use at most 2 decimal places'
          : 'Enter a valid amount';
    }
    if (cents < 0) return 'Amount cannot be negative';
    if (!allowZero && cents == 0) return 'Amount must be greater than zero';
    if (cents > 100000000000) return 'Amount is too large';
    return null;
  }

  static String? optionalAmount(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return amount(value, allowZero: true);
  }
}

/// Simple password strength score from 0 (weak) to 4 (strong).
int passwordStrength(String value) {
  var score = 0;
  if (value.length >= 8) score++;
  if (value.length >= 12) score++;
  if (RegExp(r'[A-Z]').hasMatch(value) && RegExp(r'[a-z]').hasMatch(value)) {
    score++;
  }
  if (RegExp(r'\d').hasMatch(value) &&
      RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
    score++;
  }
  return score;
}
