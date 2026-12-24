import 'package:flutter/material.dart';

/// Metadata and contracts for any MithPoint module (built-in or future extension
/// such as Fitness, Exercise, Nutrition, Sleep).
class MithModuleDefinition {
  const MithModuleDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.selectedIcon,
    required this.routeKey,
    required this.builder,
    this.supportsBottomNav = true,
    this.supportsTopShortcut = true,
    this.supportsQuickCapture = false,
    this.supportsSearch = true,
    this.version = '1.0.0',
    this.enabledByDefault = true,
    this.isExtension = false,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;
  final IconData selectedIcon;
  final String routeKey;
  final WidgetBuilder builder;
  final bool supportsBottomNav;
  final bool supportsTopShortcut;
  final bool supportsQuickCapture;
  final bool supportsSearch;
  final String version;
  final bool enabledByDefault;
  final bool isExtension;
}

/// Extensible Home widget registration so any module (or future extension)
/// can contribute a dashboard widget without editing HomeScreen.
class HomeWidgetDefinition {
  const HomeWidgetDefinition({
    required this.id,
    required this.moduleId,
    required this.title,
    required this.description,
    required this.icon,
    required this.builder,
    this.defaultOrder = 100,
    this.enabledByDefault = true,
  });

  final String id;
  final String moduleId;
  final String title;
  final String description;
  final IconData icon;
  final WidgetBuilder builder;
  final int defaultOrder;
  final bool enabledByDefault;
}

/// Extensible Quick Capture action registered by modules.
class QuickCaptureAction {
  const QuickCaptureAction({
    required this.id,
    required this.moduleId,
    required this.label,
    required this.icon,
    required this.onTrigger,
  });

  final String id;
  final String moduleId;
  final String label;
  final IconData icon;
  final Future<void> Function(BuildContext context) onTrigger;
}

/// Central registry for MithPoint modules, Home widgets, and Quick Capture actions.
class MithModuleRegistry {
  MithModuleRegistry();

  final Map<String, MithModuleDefinition> _modules = {};
  final Map<String, HomeWidgetDefinition> _homeWidgets = {};
  final Map<String, QuickCaptureAction> _quickCaptures = {};

  void registerModule(MithModuleDefinition module) {
    _modules[module.id] = module;
  }

  void registerHomeWidget(HomeWidgetDefinition widget) {
    _homeWidgets[widget.id] = widget;
  }

  void registerQuickCapture(QuickCaptureAction action) {
    _quickCaptures[action.id] = action;
  }

  List<MithModuleDefinition> get allModules =>
      List.unmodifiable(_modules.values);

  MithModuleDefinition? getModule(String id) => _modules[id];

  List<MithModuleDefinition> bottomNavEligible({Set<String> disabled = const {}}) {
    return _modules.values
        .where((m) => m.supportsBottomNav && !disabled.contains(m.id))
        .toList();
  }

  List<MithModuleDefinition> topShortcutEligible({Set<String> disabled = const {}}) {
    return _modules.values
        .where((m) => m.supportsTopShortcut && !disabled.contains(m.id))
        .toList();
  }

  List<HomeWidgetDefinition> homeWidgets({Set<String> disabledModules = const {}}) {
    final list = _homeWidgets.values
        .where((w) => !disabledModules.contains(w.moduleId))
        .toList()
      ..sort((a, b) => a.defaultOrder.compareTo(b.defaultOrder));
    return list;
  }

  List<QuickCaptureAction> quickCaptures({Set<String> disabledModules = const {}}) {
    return _quickCaptures.values
        .where((q) => !disabledModules.contains(q.moduleId))
        .toList();
  }
}
