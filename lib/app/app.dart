import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers/core_providers.dart';
import '../features/learnings/data/learning_repository.dart';
import '../features/learnings/presentation/save_learning_screen.dart';
import 'navigation/app_shell.dart';
import 'theme/mithpoint_theme.dart';

class MithPointApp extends ConsumerStatefulWidget {
  const MithPointApp({super.key});

  @override
  ConsumerState<MithPointApp> createState() => _MithPointAppState();
}

class _MithPointAppState extends ConsumerState<MithPointApp> {
  late bool _locked;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  static const _shareChannel = MethodChannel('com.mithpoint.mithpoint/share');

  @override
  void initState() {
    super.initState();
    _locked = ref.read(preferencesServiceProvider).appLockEnabled;
    _initShareHandling();
  }

  void _initShareHandling() {
    _shareChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText' && call.arguments is String) {
        _openSharedLearning(call.arguments as String);
      }
    });
    Future.microtask(() async {
      try {
        final initial =
            await _shareChannel.invokeMethod<String>('getInitialSharedText');
        if (initial != null && initial.isNotEmpty) {
          _openSharedLearning(initial);
        }
      } catch (_) {}
    });
  }

  void _openSharedLearning(String sharedText) {
    final url = LearningRepository.extractUrlFromText(sharedText);
    if (url == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => SaveLearningScreen(initialUrl: url),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final useDynamic = ref.watch(useDynamicColorProvider);
