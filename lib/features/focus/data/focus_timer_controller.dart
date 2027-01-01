import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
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
  stopwatch('stopwatch', 'Stopwatch', 0),
  breathing('breathing', 'Breathing', 5 * 60),
  meditation('meditation', 'Meditation', 10 * 60);

  const FocusModeType(this.code, this.displayName, this.defaultSeconds);
  final String code;
  final String displayName;
  final int defaultSeconds;

  bool get isZen => this == breathing || this == meditation;
}

class ZenBreathingPattern {
  const ZenBreathingPattern({
    required this.id,
    required this.name,
    required this.badge,
    required this.phases,
  });

  final String id;
  final String name;
  final String badge;
  /// Each entry is (phaseLabel, seconds, scaleTarget 0.58..1.0)
  final List<(String, int, double)> phases;

  static const List<ZenBreathingPattern> all = [
    ZenBreathingPattern(
      id: 'box',
      name: 'Box Breathing',
      badge: '4·4·4·4',
      phases: [
        ('Inhale', 4, 1.0),
        ('Hold', 4, 1.0),
        ('Exhale', 4, 0.58),
        ('Hold', 4, 0.58),
      ],
    ),
    ZenBreathingPattern(
      id: '478',
      name: '4-7-8 Relax',
      badge: '4·7·8',
      phases: [
        ('Inhale', 4, 1.0),
        ('Hold', 7, 1.0),
        ('Exhale', 8, 0.58),
      ],
    ),
    ZenBreathingPattern(
      id: 'coherent',
      name: 'Coherent Flow',
      badge: '5·5',
      phases: [
        ('Inhale', 5, 1.0),
        ('Exhale', 5, 0.58),
      ],
    ),
  ];

  static ZenBreathingPattern byId(String id) {
    return all.firstWhere((p) => p.id == id, orElse: () => all.first);
  }

  (String label, int remainingSec, double scale, int cycles) phaseAt(
      int elapsedSeconds) {
    final total = phases.fold<int>(0, (s, e) => s + e.$2).clamp(1, 300);
    final cycles = elapsedSeconds ~/ total;
    var pos = elapsedSeconds % total;
    for (final p in phases) {
      if (pos < p.$2) {
        return (p.$1, p.$2 - pos, p.$3, cycles);
      }
      pos -= p.$2;
    }
    return (phases.first.$1, phases.first.$2, phases.first.$3, cycles);
  }
}

class FocusPreset {
  const FocusPreset({
    required this.id,
    required this.name,
    required this.modeCode,
    required this.durationMinutes,
    this.linkedHabitId,
  });

  final String id;
  final String name;
  final String modeCode;
  final int durationMinutes;
  final String? linkedHabitId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'modeCode': modeCode,
        'durationMinutes': durationMinutes,
        'linkedHabitId': linkedHabitId,
      };

  factory FocusPreset.fromJson(Map<String, dynamic> m) => FocusPreset(
        id: (m['id'] ?? '').toString(),
        name: (m['name'] ?? 'Preset').toString(),
        modeCode: (m['modeCode'] ?? 'countdown').toString(),
        durationMinutes: (m['durationMinutes'] as num?)?.toInt() ?? 30,
        linkedHabitId: m['linkedHabitId']?.toString(),
      );
}

class FocusTimerState {
  const FocusTimerState({
    required this.mode,
    required this.label,
    this.categoryName = '',
    this.breathingPatternId = 'box',
    this.linkedHabitId,
    required this.plannedSeconds,
    required this.remainingSeconds,
    required this.elapsedSeconds,
    required this.pausedSeconds,
    required this.isRunning,
    required this.isPaused,
    this.startedAtUtc,
    this.targetEndAtUtc,
    this.pausedAtUtc,
    this.completionNonce = 0,
    this.lastCompletedLabel,
  });

  final FocusModeType mode;
  final String label;
  final String categoryName;
  final String breathingPatternId;
  final String? linkedHabitId;
  final int plannedSeconds;
  final int remainingSeconds;
  final int elapsedSeconds;
  final int pausedSeconds;
  final bool isRunning;
  final bool isPaused;
  final DateTime? startedAtUtc;
  final DateTime? targetEndAtUtc;
  final DateTime? pausedAtUtc;
  final int completionNonce;
  final String? lastCompletedLabel;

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
    String? categoryName,
    String? breathingPatternId,
    String? linkedHabitId,
    bool clearLinkedHabit = false,
    int? plannedSeconds,
    int? remainingSeconds,
    int? elapsedSeconds,
    int? pausedSeconds,
    bool? isRunning,
    bool? isPaused,
    DateTime? startedAtUtc,
    DateTime? targetEndAtUtc,
    DateTime? pausedAtUtc,
    int? completionNonce,
    String? lastCompletedLabel,
  }) {
    return FocusTimerState(
      mode: mode ?? this.mode,
      label: label ?? this.label,
      categoryName: categoryName ?? this.categoryName,
      breathingPatternId: breathingPatternId ?? this.breathingPatternId,
      linkedHabitId:
          clearLinkedHabit ? null : (linkedHabitId ?? this.linkedHabitId),
      plannedSeconds: plannedSeconds ?? this.plannedSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      pausedSeconds: pausedSeconds ?? this.pausedSeconds,
      isRunning: isRunning ?? this.isRunning,
      isPaused: isPaused ?? this.isPaused,
      startedAtUtc: startedAtUtc ?? this.startedAtUtc,
      targetEndAtUtc: targetEndAtUtc ?? this.targetEndAtUtc,
      pausedAtUtc: pausedAtUtc ?? this.pausedAtUtc,
      completionNonce: completionNonce ?? this.completionNonce,
      lastCompletedLabel: lastCompletedLabel ?? this.lastCompletedLabel,
    );
  }
}

class FocusTimerController extends StateNotifier<FocusTimerState> {
  FocusTimerController({
    required this.repo,
    required this.prefs,
    this.onCompleteHabit,
  }) : super(
          const FocusTimerState(
            mode: FocusModeType.pomodoro,
            label: 'Deep Work',
            plannedSeconds: 25 * 60,
            remainingSeconds: 25 * 60,
            elapsedSeconds: 0,
            pausedSeconds: 0,
            isRunning: false,
            isPaused: false,
          ),
        ) {
    _lifecycleListener = AppLifecycleListener(
      onResume: syncWithClock,
    );
    _restoreState();
  }

  final FocusRepository repo;
  final SharedPreferences prefs;
  final Future<void> Function(String habitId)? onCompleteHabit;
  Timer? _ticker;
  AppLifecycleListener? _lifecycleListener;
  bool _completing = false;
  int _completedPomodoroRounds = 0;
  static const _prefsKey = 'mithpoint_active_focus_timer';
  static const _autoTransitionKey = 'mithpoint_focus_auto_transition';
  static const _presetsKey = 'mithpoint_focus_custom_presets';
  static const _modeHabitMapKey = 'mithpoint_focus_mode_habit_map';

  List<FocusPreset> getPresets() {
    final raw = prefs.getString(_presetsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(FocusPreset.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> savePreset(FocusPreset preset) async {
    final list = List<FocusPreset>.from(getPresets());
    final idx = list.indexWhere((p) => p.id == preset.id);
    if (idx >= 0) {
      list[idx] = preset;
    } else {
      list.add(preset);
    }
    await prefs.setString(
      _presetsKey,
      jsonEncode(list.map((p) => p.toJson()).toList()),
    );
    state = state.copyWith();
  }

  Future<void> deletePreset(String id) async {
    final list = getPresets().where((p) => p.id != id).toList();
    await prefs.setString(
      _presetsKey,
      jsonEncode(list.map((p) => p.toJson()).toList()),
    );
    state = state.copyWith();
  }

  Map<String, String> _getModeHabitMap() {
    final raw = prefs.getString(_modeHabitMapKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  String? getModeLinkedHabit(FocusModeType mode) =>
      _getModeHabitMap()[mode.code];

  Future<void> setModeLinkedHabit(FocusModeType mode, String? habitId) async {
    final map = _getModeHabitMap();
    if (habitId == null || habitId.isEmpty) {
      map.remove(mode.code);
    } else {
      map[mode.code] = habitId;
    }
    await prefs.setString(_modeHabitMapKey, jsonEncode(map));
    if (state.mode == mode) {
      state = state.copyWith(
        linkedHabitId: habitId,
        clearLinkedHabit: habitId == null || habitId.isEmpty,
      );
    }
  }

  bool get autoTransition => prefs.getBool(_autoTransitionKey) ?? true;

  Future<void> setAutoTransition(bool value) async {
    await prefs.setBool(_autoTransitionKey, value);
    state = state.copyWith();
  }

  void _restoreState() {
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final mode = FocusModeType.values.firstWhere(
        (m) => m.code == map['mode'],
        orElse: () => FocusModeType.pomodoro,
      );
      final label = (map['label'] as String?) ?? 'Focus Session';
      final categoryName = (map['categoryName'] as String?) ?? '';
      final breathingPatternId = (map['breathingPatternId'] as String?) ?? 'box';
      final linkedHabitId = map['linkedHabitId'] as String?;
      final planned = (map['plannedSeconds'] as int?) ?? mode.defaultSeconds;
      final pausedSec = (map['pausedSeconds'] as int?) ?? 0;
      final isRunning = (map['isRunning'] as bool?) ?? false;
      final isPaused = (map['isPaused'] as bool?) ?? false;
      final startedAt = map['startedAtUtc'] != null
          ? DateTime.parse(map['startedAtUtc'] as String)
          : null;
      final targetEnd = map['targetEndAtUtc'] != null
          ? DateTime.parse(map['targetEndAtUtc'] as String)
          : null;
      final pausedAt = map['pausedAtUtc'] != null
          ? DateTime.parse(map['pausedAtUtc'] as String)
          : null;

      if (isRunning && startedAt != null) {
        state = FocusTimerState(
          mode: mode,
          label: label,
          categoryName: categoryName,
          breathingPatternId: breathingPatternId,
          linkedHabitId: linkedHabitId,
          plannedSeconds: planned,
          remainingSeconds: planned,
          elapsedSeconds: 0,
          pausedSeconds: pausedSec,
          isRunning: true,
          isPaused: false,
          startedAtUtc: startedAt,
          targetEndAtUtc: targetEnd,
        );
        syncWithClock();
        if (state.isRunning) {
          _startTicker();
        }
      } else if (isPaused) {
        state = FocusTimerState(
          mode: mode,
          label: label,
          categoryName: categoryName,
          breathingPatternId: breathingPatternId,
          linkedHabitId: linkedHabitId,
          plannedSeconds: planned,
          remainingSeconds: (map['remainingSeconds'] as int?) ?? planned,
          elapsedSeconds: (map['elapsedSeconds'] as int?) ?? 0,
          pausedSeconds: pausedSec,
          isRunning: false,
          isPaused: true,
          startedAtUtc: startedAt,
          targetEndAtUtc: targetEnd,
          pausedAtUtc: pausedAt,
        );
      }
    } catch (_) {
      prefs.remove(_prefsKey);
    }
  }

  /// Recalculates remaining/elapsed time from wall-clock UTC timestamps.
  /// Safe to call on every tick and on AppLifecycleState.resumed.
  void syncWithClock() {
    if (!state.isRunning || state.startedAtUtc == null) return;
    final now = DateTime.now().toUtc();

    if (state.isStopwatch) {
      final elapsed = max(
        0,
        now.difference(state.startedAtUtc!).inSeconds - state.pausedSeconds,
      );
      state = state.copyWith(elapsedSeconds: elapsed);
    } else if (state.targetEndAtUtc != null) {
      final remainingMs = state.targetEndAtUtc!.difference(now).inMilliseconds;
      if (remainingMs <= 0) {
        _completeSession(endTime: state.targetEndAtUtc!);
      } else {
        final remaining = (remainingMs / 1000).ceil().clamp(0, state.plannedSeconds);
        state = state.copyWith(
          remainingSeconds: remaining,
          elapsedSeconds: state.plannedSeconds - remaining,
        );
      }
    }
  }

  Future<void> _persist() async {
    if (!state.isActive) {
      await prefs.remove(_prefsKey);
      return;
    }
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'mode': state.mode.code,
        'label': state.label,
        'categoryName': state.categoryName,
        'breathingPatternId': state.breathingPatternId,
        'linkedHabitId': state.linkedHabitId,
        'plannedSeconds': state.plannedSeconds,
        'remainingSeconds': state.remainingSeconds,
        'elapsedSeconds': state.elapsedSeconds,
        'pausedSeconds': state.pausedSeconds,
        'isRunning': state.isRunning,
        'isPaused': state.isPaused,
        'startedAtUtc': state.startedAtUtc?.toIso8601String(),
        'targetEndAtUtc': state.targetEndAtUtc?.toIso8601String(),
        'pausedAtUtc': state.pausedAtUtc?.toIso8601String(),
      }),
    );
  }

  void configure({
    FocusModeType? mode,
    String? label,
    String? categoryName,
    String? breathingPatternId,
    int? durationMinutes,
    String? linkedHabitId,
    bool clearLinkedHabit = false,
  }) {
    if (state.isActive) return;
    final nextMode = mode ?? state.mode;
    final nextPattern = breathingPatternId ?? state.breathingPatternId;
    final nextPlanned = durationMinutes != null
        ? max(1, durationMinutes) * 60
        : (mode != null ? nextMode.defaultSeconds : state.plannedSeconds);
    var nextLabel = label ?? state.label;
    var nextCategory = categoryName ?? state.categoryName;
    if (mode != null && label == null) {
      if (mode == FocusModeType.breathing) {
        nextLabel = ZenBreathingPattern.byId(nextPattern).name;
        if (nextCategory.isEmpty) nextCategory = 'Mindfulness';
      } else if (mode == FocusModeType.meditation) {
        nextLabel = 'Meditation Session';
        if (nextCategory.isEmpty) nextCategory = 'Meditation';
      }
    }
    final nextLinked = clearLinkedHabit
        ? null
        : (linkedHabitId ??
            (mode != null ? getModeLinkedHabit(nextMode) : state.linkedHabitId));
    state = FocusTimerState(
      mode: nextMode,
      label: nextLabel,
      categoryName: nextCategory,
      breathingPatternId: nextPattern,
      linkedHabitId: nextLinked,
      plannedSeconds: nextPlanned,
      remainingSeconds: nextPlanned,
      elapsedSeconds: 0,
      pausedSeconds: 0,
      isRunning: false,
      isPaused: false,
      completionNonce: state.completionNonce,
      lastCompletedLabel: state.lastCompletedLabel,
    );
  }

  Future<void> start() async {
    if (state.isRunning) return;
    final now = DateTime.now().toUtc();

    if (state.isStopwatch) {
      final addedPause = (state.isPaused && state.pausedAtUtc != null)
          ? max(0, now.difference(state.pausedAtUtc!).inSeconds)
          : 0;
      state = state.copyWith(
        isRunning: true,
        isPaused: false,
        startedAtUtc: state.startedAtUtc ?? now,
        pausedSeconds: state.pausedSeconds + addedPause,
      );
    } else {
      final remaining =
          state.isPaused ? state.remainingSeconds : state.plannedSeconds;
      final addedPause = (state.isPaused && state.pausedAtUtc != null)
          ? max(0, now.difference(state.pausedAtUtc!).inSeconds)
          : 0;
      final targetEnd = now.add(Duration(seconds: remaining));
      state = state.copyWith(
        isRunning: true,
        isPaused: false,
        startedAtUtc: state.startedAtUtc ?? now,
        targetEndAtUtc: targetEnd,
        pausedSeconds: state.pausedSeconds + addedPause,
      );
      await _persist();
      _startTicker();
      await NotificationService.instance.scheduleFocusCompletion(
        endTimeUtc: targetEnd,
        label: state.label,
      );
      return;
    }
    await _persist();
    _startTicker();
  }

  Future<void> pause() async {
    if (!state.isRunning) return;
    syncWithClock();
    _ticker?.cancel();
    await NotificationService.instance.cancelFocusCompletion();
    state = state.copyWith(
      isRunning: false,
      isPaused: true,
      pausedAtUtc: DateTime.now().toUtc(),
    );
    await _persist();
  }

  Future<void> stopAndLogEarly() async {
    if (!state.isActive) return;
    syncWithClock();
    final actual = state.elapsedSeconds;
    _ticker?.cancel();
    await NotificationService.instance.cancelFocusCompletion();
    final started = state.startedAtUtc ?? DateTime.now().toUtc();
    final mode = state.mode;
    final label = state.label;
    final categoryName = state.categoryName;
    final planned = state.plannedSeconds;

    state = FocusTimerState(
      mode: mode,
      label: label,
      categoryName: categoryName,
      breathingPatternId: state.breathingPatternId,
      plannedSeconds: planned,
      remainingSeconds: planned,
      elapsedSeconds: 0,
      pausedSeconds: 0,
      isRunning: false,
      isPaused: false,
    );
    await _persist();

    if (actual >= 10) {
      await repo.recordCompletedSession(
        sessionType: mode.code,
        label: label,
        categoryName: categoryName,
        plannedDurationSeconds: planned,
        actualDurationSeconds: actual,
        startedAt: started,
        endedAt: DateTime.now().toUtc(),
      );
    }
  }

  Future<void> reset() async {
    _ticker?.cancel();
    await NotificationService.instance.cancelFocusCompletion();
    state = FocusTimerState(
      mode: state.mode,
      label: state.label,
      categoryName: state.categoryName,
      breathingPatternId: state.breathingPatternId,
      plannedSeconds: state.plannedSeconds,
      remainingSeconds: state.plannedSeconds,
      elapsedSeconds: 0,
      pausedSeconds: 0,
      isRunning: false,
      isPaused: false,
    );
    await _persist();
  }

  Future<void> finishStopwatch() async {
    if (!state.isStopwatch || !state.isActive) return;
    syncWithClock();
    await _completeSession(endTime: DateTime.now().toUtc());
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      syncWithClock();
    });
  }

  Future<void> _completeSession({required DateTime endTime}) async {
    if (_completing) return;
    _completing = true;
    try {
      _ticker?.cancel();
      final started = state.startedAtUtc ?? endTime;
      final actual = state.isStopwatch
          ? state.elapsedSeconds
          : state.plannedSeconds;
      final mode = state.mode;
      final label = state.label;
      final categoryName = state.categoryName;
      final linkedHabitId = state.linkedHabitId;
      final planned = state.plannedSeconds;

      // Audible chime + haptic feedback on completion
      Future<void>(() async {
        for (var i = 0; i < 3; i++) {
          await SystemSound.play(SystemSoundType.alert);
          await HapticFeedback.heavyImpact();
          await Future.delayed(const Duration(milliseconds: 280));
        }
      });

      if (mode == FocusModeType.pomodoro) {
        _completedPomodoroRounds++;
      }

      final shouldAutoNext = autoTransition &&
          (mode == FocusModeType.pomodoro ||
              mode == FocusModeType.shortBreak ||
              mode == FocusModeType.longBreak);

      final nextNonce = state.completionNonce + 1;

      if (shouldAutoNext) {
        final nextMode = mode == FocusModeType.pomodoro
            ? (_completedPomodoroRounds % 4 == 0
                ? FocusModeType.longBreak
                : FocusModeType.shortBreak)
            : FocusModeType.pomodoro;
        state = FocusTimerState(
          mode: nextMode,
          label: label,
          categoryName: categoryName,
          linkedHabitId: linkedHabitId,
          plannedSeconds: nextMode.defaultSeconds,
          remainingSeconds: nextMode.defaultSeconds,
          elapsedSeconds: 0,
          pausedSeconds: 0,
          isRunning: false,
          isPaused: false,
          completionNonce: nextNonce,
          lastCompletedLabel: label,
        );
      } else {
        state = FocusTimerState(
          mode: mode,
          label: label,
          categoryName: categoryName,
          breathingPatternId: state.breathingPatternId,
          linkedHabitId: linkedHabitId,
          plannedSeconds: planned,
          remainingSeconds: planned,
          elapsedSeconds: 0,
          pausedSeconds: 0,
          isRunning: false,
          isPaused: false,
          completionNonce: nextNonce,
          lastCompletedLabel: label,
        );
      }
      await _persist();

      if (actual > 0) {
        await repo.recordCompletedSession(
          sessionType: mode.code,
          label: label,
          categoryName: categoryName,
          plannedDurationSeconds: planned,
          actualDurationSeconds: actual,
          startedAt: started,
          endedAt: endTime,
        );
        if (linkedHabitId != null && linkedHabitId.isNotEmpty) {
          await onCompleteHabit?.call(linkedHabitId);
        }
      }

      if (shouldAutoNext) {
        await start();
      }
    } finally {
      _completing = false;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _lifecycleListener?.dispose();
    super.dispose();
  }
}
