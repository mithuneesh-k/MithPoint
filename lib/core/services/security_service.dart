import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecurityQuestionPair {
  const SecurityQuestionPair({
    required this.question1,
    required this.question2,
  });

  final String question1;
  final String question2;
}

class SecurityService {
  SecurityService({
    FlutterSecureStorage? storage,
    LocalAuthentication? localAuth,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _localAuth = localAuth ?? LocalAuthentication();

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;

  static const _keyPinHash = 'mithpoint_pin_hash_v2';
  static const _keyPasswordHash = 'mithpoint_mithos_pw_hash_v2';
  static const _keySecQ1 = 'mithpoint_sec_q1';
  static const _keySecA1Hash = 'mithpoint_sec_a1_hash';
  static const _keySecQ2 = 'mithpoint_sec_q2';
  static const _keySecA2Hash = 'mithpoint_sec_a2_hash';
  static const _keyBiometricLinkedDb = 'mithpoint_bio_linked_db_v1';

  static String _generateSalt([int length = 16]) {
    final rng = Random.secure();
    final bytes = List<int>.generate(length, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String _hashSecret(String secret, [String? existingSalt]) {
    final salt = existingSalt ?? _generateSalt();
    List<int> digest = utf8.encode('$salt:$secret');
    // 5,000-round key stretching in pure Dart for offline verification
    for (var i = 0; i < 5000; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return '$salt\$${base64UrlEncode(digest)}';
  }

  static bool _verifyHashedSecret(String candidate, String stored) {
    final parts = stored.split('\$');
    if (parts.length != 2) return false;
    final recomputed = _hashSecret(candidate, parts[0]);
    return recomputed == stored;
  }

  // ---- PIN ----

  Future<bool> hasPin() async {
    final stored = await _storage.read(key: _keyPinHash);
    return stored != null && stored.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    await _storage.write(key: _keyPinHash, value: _hashSecret(pin.trim()));
  }

  Future<void> clearPin() async {
    await _storage.delete(key: _keyPinHash);
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _storage.read(key: _keyPinHash);
    if (stored == null || stored.isEmpty) return false;
    return _verifyHashedSecret(pin.trim(), stored);
  }

  // ---- MithOS Password (Offline Salted Cache) ----

  Future<bool> hasCachedPassword() async {
    final stored = await _storage.read(key: _keyPasswordHash);
    return stored != null && stored.isNotEmpty;
  }

  Future<void> cachePassword(String password) async {
    await _storage.write(
      key: _keyPasswordHash,
      value: _hashSecret(password),
    );
  }

  Future<bool> verifyOfflinePassword(String password) async {
    final stored = await _storage.read(key: _keyPasswordHash);
    if (stored != null && stored.isNotEmpty) {
      return _verifyHashedSecret(password, stored);
    }
    return false;
  }

  // ---- Personal Security Questions ----

  Future<bool> hasSecurityQuestions() async {
    final a1 = await _storage.read(key: _keySecA1Hash);
    final a2 = await _storage.read(key: _keySecA2Hash);
    return (a1 != null && a1.isNotEmpty) && (a2 != null && a2.isNotEmpty);
  }

  Future<SecurityQuestionPair> getSecurityQuestions() async {
    final q1 = await _storage.read(key: _keySecQ1);
    final q2 = await _storage.read(key: _keySecQ2);
    return SecurityQuestionPair(
      question1: (q1 == null || q1.isEmpty)
          ? 'What is your college name?'
          : q1,
      question2: (q2 == null || q2.isEmpty)
          ? 'What is your hometown / birth city?'
          : q2,
    );
  }

  Future<void> setSecurityQuestions({
    required String question1,
    required String answer1,
    required String question2,
    required String answer2,
  }) async {
    await _storage.write(key: _keySecQ1, value: question1.trim());
    await _storage.write(
      key: _keySecA1Hash,
      value: _hashSecret(answer1.trim().toLowerCase()),
    );
    await _storage.write(key: _keySecQ2, value: question2.trim());
    await _storage.write(
      key: _keySecA2Hash,
      value: _hashSecret(answer2.trim().toLowerCase()),
    );
  }

  Future<bool> verifySecurityAnswers(String answer1, String answer2) async {
    final h1 = await _storage.read(key: _keySecA1Hash);
    final h2 = await _storage.read(key: _keySecA2Hash);
    if (h1 == null || h2 == null) return false;
    return _verifyHashedSecret(answer1.trim().toLowerCase(), h1) &&
        _verifyHashedSecret(answer2.trim().toLowerCase(), h2);
  }

  // ---- Biometrics ----

  Future<bool> isBiometricLinked() async {
    final val = await _storage.read(key: _keyBiometricLinkedDb);
    return val == 'true';
  }

  Future<void> setBiometricLinked(bool linked) async {
    if (linked) {
      await _storage.write(key: _keyBiometricLinkedDb, value: 'true');
    } else {
      await _storage.delete(key: _keyBiometricLinkedDb);
    }
  }

  Future<bool> canUseBiometrics() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      final enrolled = await _localAuth.getAvailableBiometrics();
      return supported && canCheck && enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      if (!await canUseBiometrics()) return false;
      return await _localAuth.authenticate(
        localizedReason: 'Scan your registered fingerprint or face to unlock MithPoint',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
