import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/registry/module_registry.dart';
import '../fitness/presentation/fitness_screen.dart';

/// Fitness Module — registered via `MithModuleRegistry` with full workout
/// tracking, Body pillar metrics, and Mitty AI coaching.
void registerFitnessExtensionModule(MithModuleRegistry registry) {
  registry.registerModule(
    MithModuleDefinition(
      id: 'fitness',
      name: 'Health & Fitness',
      description: 'Physical & Mental Health, Sleep, Water, Fitness Ideas & Food',
      icon: LucideIcons.heart_pulse,
      selectedIcon: LucideIcons.heart_pulse,
      routeKey: 'fitness',
      supportsBottomNav: true,
      supportsTopShortcut: true,
      supportsQuickCapture: true,
      supportsSearch: true,
      version: '2.0.0',
      enabledByDefault: true,
      isExtension: false,
      builder: (_) => const FitnessScreen(),
    ),
  );

  registry.registerHomeWidget(
    HomeWidgetDefinition(
      id: 'fitness_summary',
      moduleId: 'fitness',
      title: 'Health, Fitness & Body',
      description: 'Sleep, water, health issues, workouts & food health',
      icon: LucideIcons.heart_pulse,
      defaultOrder: 90,
      enabledByDefault: true,
      builder: (context) => Card(
        child: ListTile(
          leading: const Icon(LucideIcons.heart_pulse),
          title: const Text('Health & Fitness'),
          subtitle: const Text('Sleep, water, health issues, fitness ideas & food'),
          trailing: const Icon(LucideIcons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FitnessScreen()),
          ),
        ),
      ),
    ),
  );

  registry.registerQuickCapture(
    QuickCaptureAction(
      id: 'fitness_log_workout',
      moduleId: 'fitness',
      label: 'Log Workout',
      icon: LucideIcons.dumbbell,
      onTrigger: (context) async {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const FitnessScreen()),
        );
      },
    ),
  );
}

class FitnessExtensionScreen extends StatelessWidget {
  const FitnessExtensionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FitnessScreen();
  }
}
