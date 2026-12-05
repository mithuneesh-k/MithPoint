import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'timezone_service.dart';

class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const _keyThemeMode = 'theme_mode'; // light, dark, system
  static const _keyDynamicColor = 'dynamic_color';
  static const _keySeedColor = 'seed_color';
  static const _keyTimezone = 'timezone';
  static const _keyDisabledJournalModules = 'disabled_journal_modules';
  static const _keyHomeSections = 'home_sections';
  static const _keyLastBackupAt = 'last_backup_at';
  static const _keyLastBackupStatus = 'last_backup_status';
  static const _keyAppLockEnabled = 'app_lock_enabled';
  static const _keyBiometricEnabled = 'biometric_enabled';
  static const _keyWaterServings = 'water_serving_sizes';

  static const List<int> defaultWaterServings = [250, 500, 750];

  List<int> get waterServingSizes {
    final raw = _prefs.getStringList(_keyWaterServings);
    if (raw == null || raw.isEmpty) return defaultWaterServings;
    final parsed = raw.map(int.tryParse).whereType<int>().where((v) => v > 0).toList();
    return parsed.isEmpty ? defaultWaterServings : parsed;
  }

  Future<void> setWaterServingSizes(List<int> sizes) async {
    final clean = sizes.where((v) => v > 0).toSet().toList()..sort();
    await _prefs.setStringList(
      _keyWaterServings,
      (clean.isEmpty ? defaultWaterServings : clean)
          .map((e) => e.toString())
          .toList(),
    );
  }

  ThemeMode get themeMode {
    final val = _prefs.getString(_keyThemeMode) ?? 'light';
    return switch (val) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final val = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
