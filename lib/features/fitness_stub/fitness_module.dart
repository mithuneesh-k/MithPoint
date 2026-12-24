import 'package:flutter/material.dart';

import '../../core/registry/module_registry.dart';

/// Phase 7 Architectural Validation Module:
/// Demonstrates that a future module (e.g. Fitness / Exercise / Nutrition / Sleep)
/// can register its routes, Navigation Studio presence, Home widget, and Quick
/// Capture action through `MithModuleRegistry` without rewriting AppShell or HomeScreen.
void registerFitnessExtensionModule(MithModuleRegistry registry) {
  registry.registerModule(
    MithModuleDefinition(
      id: 'fitness',
      name: 'Fitness',
      description: 'Extensible workout, exercise & sleep module slot',
      icon: Icons.fitness_center_outlined,
      selectedIcon: Icons.fitness_center_rounded,
      routeKey: 'fitness',
      supportsBottomNav: true,
      supportsTopShortcut: true,
      supportsQuickCapture: true,
      supportsSearch: true,
      version: '0.1.0-ext',
      enabledByDefault: false,
      isExtension: true,
      builder: (_) => const FitnessExtensionScreen(),
    ),
  );

  registry.registerHomeWidget(
    HomeWidgetDefinition(
      id: 'fitness_summary',
      moduleId: 'fitness',
      title: 'Fitness Summary',
      description: 'Registered dynamically by the Fitness extension module',
      icon: Icons.fitness_center_rounded,
      defaultOrder: 90,
      enabledByDefault: false,
      builder: (context) => Card(
        child: ListTile(
          leading: const Icon(Icons.fitness_center_rounded),
          title: const Text('Fitness Extension Ready'),
          subtitle: const Text(
            'Registered via HomeWidgetRegistry without modifying HomeScreen.',
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FitnessExtensionScreen()),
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
          MaterialPageRoute(builder: (_) => const FitnessExtensionScreen()),
        );
      },
    ),
  );
}

class FitnessExtensionScreen extends StatelessWidget {
  const FitnessExtensionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fitness (Extension Slot)')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This module was registered dynamically via MithModuleRegistry, '
            'proving future Fitness, Exercise, Nutrition, and Sleep modules '
            'plug into Navigation Studio, Home, and Quick Capture without '
            'rebuilding MithPoint core.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
