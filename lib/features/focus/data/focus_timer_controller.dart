import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/notification_service.dart';
import 'focus_repository.dart';

enum FocusModeType {
  pomodoro('pomodoro', 'Pomodoro', 25 * 60),
  shortBreak('short_break', 'Short Break', 5 * 60),
  longBreak('long_break', 'Long Break', 15 * 60),
  countdown('countdown', 'Custom Timer', 30 * 60),
  stopwatch('stopwatch', 'Stopwatch', 0);

  const FocusModeType(this.code, this.displayName, this.defaultSeconds);
  final String code;
  final String displayName;
  final int defaultSeconds;
}

class FocusTimerState {
  const FocusTimerState({
    required this.mode,
    required this.label,
    required this.plannedSeconds,
    required this.remainingSeconds,
    required this.elapsedSeconds,
    required this.pausedSeconds,
    required this.isRunning,
    required this.isPaused,
    this.startedAtUtc,
    this.targetEndAtUtc,
    this.pausedAtUtc,
  });

  final FocusModeType mode;
  final String label;
  final int plannedSeconds;
  final int remainingSeconds;
  final int elapsedSeconds;
  final int pausedSeconds;
  final bool isRunning;
  final bool isPaused;
  final DateTime? startedAtUtc;
  final DateTime? targetEndAtUtc;
  final DateTime? pausedAtUtc;

  bool get isStopwatch => mode == FocusModeType.stopwatch;
  bool get isActive => isRunning || isPaused;

  double get progress {
    if (isStopwatch || plannedSeconds <= 0) return 0;
    return ((plannedSeconds - remainingSeconds) / plannedSeconds)
        .clamp(0.0, 1.0);
  }

  FocusTimerState copyWith({
    FocusModeType? mode,
    String? label,
    int? plannedSeconds,
    int? remainingSeconds,
    int? elapsedSeconds,
    int? pausedSeconds,
    bool? isRunning,
    bool? isPaused,
    DateTime? startedAtUtc,
    DateTime? targetEndAtUtc,
    DateTime? pausedAtUtc,
  }) {
    return FocusTimerState(
      mode: mode ?? this.mode,
      label: label ?? this.label,
      plannedSeconds: plannedSeconds ?? this.plannedSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      pausedSeconds: pausedSeconds ?? this.pausedSeconds,
      isRunning: isRunning ?? this.isRunning,
      isPaused: isPaused ?? this.isPaused,
      startedAtUtc: startedAtUtc ?? this.startedAtUtc,
