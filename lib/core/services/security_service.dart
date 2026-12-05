import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecurityService {
  SecurityService({
    FlutterSecureStorage? storage,
    LocalAuthentication? localAuth,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _localAuth = localAuth ?? LocalAuthentication();

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;

  static const _keyPinHash = 'mithpoint_pin_hash';

  String _hashPin(String pin) {
    final bytes = utf8.encode('mithpoint_salt_v1:$pin');
    return sha256.convert(bytes).toString();
  }

  Future<bool> hasPin() async {
    final stored = await _storage.read(key: _keyPinHash);
    return stored != null && stored.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    await _storage.write(key: _keyPinHash, value: _hashPin(pin));
  }

  Future<void> clearPin() async {
