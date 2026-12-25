import 'package:flutter/material.dart';

import '../../core/registry/module_registry.dart';
import '../fitness/presentation/fitness_screen.dart';

/// Fitness Module — registered via `MithModuleRegistry` with full workout
/// tracking, Body pillar metrics, and Mitty AI coaching.
void registerFitnessExtensionModule(MithModuleRegistry registry) {
  registry.registerModule(
    MithModuleDefinition(
      id: 'fitness',
      name: 'Fitness',
      description: 'Workouts, Body pillar tracking & Mitty AI coaching',
      icon: Icons.fitness_center_outlined,
      selectedIcon: Icons.fitness_center_rounded,
      routeKey: 'fitness',
      supportsBottomNav: true,
      supportsTopShortcut: true,
      supportsQuickCapture: true,
      supportsSearch: true,
      version: '1.0.0',
      enabledByDefault: true,
      isExtension: true,
      builder: (_) => const FitnessScreen(),
    ),
  );

  registry.registerHomeWidget(
    HomeWidgetDefinition(
      id: 'fitness_summary',
      moduleId: 'fitness',
      title: 'Fitness & Body Pillar',
      description: 'Quick access to workouts and Mitty Fitness Coach',
      icon: Icons.fitness_center_rounded,
      defaultOrder: 90,
      enabledByDefault: true,
      builder: (context) => Card(
        child: ListTile(
          leading: const Icon(Icons.fitness_center_rounded),
          title: const Text('Fitness & Body'),
          subtitle: const Text('Log workouts & ask Mitty for training plans'),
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
