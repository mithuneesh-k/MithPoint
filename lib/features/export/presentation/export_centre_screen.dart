import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../data/export_service.dart';

class ExportCentreScreen extends ConsumerStatefulWidget {
  const ExportCentreScreen({super.key});

  @override
  ConsumerState<ExportCentreScreen> createState() => _ExportCentreScreenState();
}

class _ExportCentreScreenState extends ConsumerState<ExportCentreScreen> {
  ExportRangePreset _rangePreset = ExportRangePreset.singleDay;
  ExportFormat _format = ExportFormat.markdown;
  final Set<ExportSection> _sections = ExportSection.values.toSet();
  bool _includeEmpty = false;
  late DateTime _customStart;
  late DateTime _customEnd;
  String? _preview;
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    final selected = TimezoneService.instance
        .parseDateKey(ref.read(selectedDateKeyProvider));
    _customStart = selected;
    _customEnd = selected;
  }

  (DateTime, DateTime) _resolvedRange() {
    final now = TimezoneService.instance.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_rangePreset) {
      ExportRangePreset.singleDay => (
          TimezoneService.instance
              .parseDateKey(ref.read(selectedDateKeyProvider)),
          TimezoneService.instance
              .parseDateKey(ref.read(selectedDateKeyProvider)),
        ),
      ExportRangePreset.currentWeek => (
          today.subtract(Duration(days: today.weekday - 1)),
          today,
        ),
      ExportRangePreset.previousWeek => (
          today.subtract(Duration(days: today.weekday + 6)),
          today.subtract(Duration(days: today.weekday)),
        ),
      ExportRangePreset.currentMonth => (
          DateTime(now.year, now.month, 1),
          today,
        ),
