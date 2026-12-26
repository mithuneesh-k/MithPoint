import 'package:flutter/material.dart';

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
      icon: Icons.favorite_outline_rounded,
      selectedIcon: Icons.favorite_rounded,
      routeKey: 'fitness',
      supportsBottomNav: true,
      supportsTopShortcut: true,
      supportsQuickCapture: true,
      supportsSearch: true,
      version: '2.0.0',
      enabledByDefault: true,
      isExtension: true,
      builder: (_) => const FitnessScreen(),
    ),
  );

  registry.registerHomeWidget(
    HomeWidgetDefinition(
      id: 'fitness_summary',
      moduleId: 'fitness',
      title: 'Health, Fitness & Body',
      description: 'Sleep, water, health issues, workouts & food health',
      icon: Icons.favorite_rounded,
      defaultOrder: 90,
      enabledByDefault: true,
      builder: (context) => Card(
        child: ListTile(
          leading: const Icon(Icons.favorite_rounded),
          title: const Text('Health & Fitness'),
          subtitle: const Text('Sleep, water, health issues, fitness ideas & food'),
          trailing: const Icon(Icons.chevron_right_rounded),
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
      icon: Icons.fitness_center_rounded,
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
