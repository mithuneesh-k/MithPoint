import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../../core/providers/module_providers.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/mithdb_sync_service.dart';
import '../../core/services/timezone_service.dart';
import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/finance/presentation/finance_screen.dart';
import '../../features/finance/presentation/transaction_form_sheet.dart';
import '../../features/focus/presentation/focus_screen.dart';
import '../../features/habits/presentation/habits_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/journal/presentation/journal_screen.dart';
import '../../features/more/presentation/more_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late String _activeTabKey;
  static const _navChannel = MethodChannel('com.mithpoint.mithpoint/navigation');

  @override
  void initState() {
    super.initState();
    // Auto-open Journal when launched after 9:00 PM
    _activeTabKey =
        TimezoneService.instance.now().hour >= 21 ? 'journal' : 'home';
    _initNavigationShortcut();
    _checkForUpdateSilently();
  }

  Future<void> _checkForUpdateSilently() async {
    try {
      final info = await AppUpdateService.instance.checkForUpdate();
      if (info != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) AppUpdateService.showUpdateDialog(context, info);
        });
      }
    } catch (_) {}
  }

  void _initNavigationShortcut() {
    _navChannel.setMethodCallHandler((call) async {
      if (call.method == 'onOpenRoute' && call.arguments is String) {
        _handleOpenRoute(call.arguments as String);
      }
    });
    Future.microtask(() async {
      try {
        final route =
            await _navChannel.invokeMethod<String>('getInitialOpenRoute');
        if (route != null && route.isNotEmpty) {
          _handleOpenRoute(route);
        }
      } catch (_) {}
    });
  }

  void _handleOpenRoute(String route) {
    if (!mounted) return;
    if (route == 'finance_add' || route == 'finance_transfer') {
      setState(() => _activeTabKey = 'finance');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => TransactionFormSheet(
            initialType: route == 'finance_transfer' ? 'transfer' : 'expense',
          ),
        );
      });
    } else if (route == 'habits_open') {
      setState(() => _activeTabKey = 'habits');
    } else if (route == 'journal_open') {
      setState(() => _activeTabKey = 'journal');
    } else if (route == 'focus_open') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const FocusScreen()),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final floating = ref.watch(navBarFloatingProvider);
    final labelMode = ref.watch(navLabelModeProvider);
    final tabOrder = ref.watch(navTabOrderProvider);
    final disabledModules = ref.watch(disabledModuleIdsProvider);
    final customLabels = ref.watch(customModuleLabelsProvider);
    final registry = ref.watch(moduleRegistryProvider);
    final journalFabVisible = ref.watch(journalFabVisibleProvider);
    final syncSvc = ref.watch(mithDbSyncServiceProvider);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWide = MediaQuery.sizeOf(context).width >= 720;

    var tabs = tabOrder
        .where((k) =>
            k != 'more' &&
            !disabledModules.contains(k) &&
            registry.getModule(k) != null &&
            (!journalFabVisible || isWide || k != 'journal'))
        .toList();
    if (tabs.isEmpty) {
      tabs = ['home', 'finance', 'habits'];
    }

    final stackKeys = [
      ...tabs,
      if (!tabs.contains('journal')) 'journal',
    ];
    final stackIndex = stackKeys.indexOf(_activeTabKey).clamp(0, stackKeys.length - 1);
    final navSelectedIndex = tabs.contains(_activeTabKey) ? tabs.indexOf(_activeTabKey) : 0;
    final isJournalActive = _activeTabKey == 'journal';

    final pages = stackKeys.map((key) {
      if (key == 'home') {
        return HomeScreen(
          onNavigateTab: (i) {
            const legacyOrder = ['home', 'finance', 'habits', 'journal'];
            final targetKey =
                (i >= 0 && i < legacyOrder.length) ? legacyOrder[i] : 'home';
            setState(() => _activeTabKey = targetKey);
          },
        );
      }
      if (key == 'journal') {
        return JournalScreen(
          onOpenHabits: () => setState(() => _activeTabKey = 'habits'),
          onOpenFocus: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FocusScreen()),
          ),
          onOpenCalendar: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const CalendarScreen()),
          ),
        );
      }
      final mod = registry.getModule(key);
      return mod != null ? mod.builder(context) : const MoreScreen();
    }).toList();

    final labelBehavior = switch (labelMode) {
      'selected' => NavigationDestinationLabelBehavior.onlyShowSelected,
      'hide' => NavigationDestinationLabelBehavior.alwaysHide,
      _ => NavigationDestinationLabelBehavior.alwaysShow,
    };

    final destinations = tabs.map((key) {
      final mod = registry.getModule(key);
      return NavigationDestination(
        icon: Icon(mod?.icon ?? Icons.apps_rounded),
        selectedIcon: Icon(mod?.selectedIcon ?? Icons.apps_rounded),
        label: customLabels[key] ??
            (key == 'journal' ? 'Today' : (mod?.name ?? key)),
      );
    }).toList();

    final barHeight = labelMode == 'hide' ? 60.0 : 70.0;
    final navBar = NavigationBar(
      selectedIndex: navSelectedIndex,
      height: barHeight,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      indicatorColor: isJournalActive && journalFabVisible
          ? Colors.transparent
          : cs.primaryContainer,
      labelBehavior: labelBehavior,
      onDestinationSelected: (i) => setState(() => _activeTabKey = tabs[i]),
      destinations: destinations,
    );

    final glassColor = isDark
        ? cs.surfaceContainerHigh.withValues(alpha: 0.78)
        : Colors.white.withValues(alpha: 0.84);
    final glassBorder = isDark
        ? cs.outlineVariant.withValues(alpha: 0.28)
        : cs.primary.withValues(alpha: 0.16);

    final journalButton = journalFabVisible
        ? Tooltip(
            message: "Today's Journal",
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: () => setState(() => _activeTabKey = 'journal'),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: barHeight,
                  padding: EdgeInsets.symmetric(
                    horizontal: labelMode == 'hide' ? 18 : 20,
                  ),
                  decoration: BoxDecoration(
                    gradient: isJournalActive
                        ? LinearGradient(
                            colors: [
                              cs.primary,
                              cs.primary.withValues(alpha: 0.85),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isJournalActive ? null : glassColor,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: isJournalActive ? cs.primary : glassBorder,
                      width: 0.9,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isJournalActive ? cs.primary : Colors.black)
                            .withValues(alpha: isJournalActive ? 0.28 : 0.10),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isJournalActive
                            ? Icons.edit_note_rounded
                            : Icons.edit_note_outlined,
                        color: isJournalActive ? cs.onPrimary : cs.primary,
                        size: 24,
                      ),
                      if (labelMode != 'hide') ...[
                        const SizedBox(width: 6),
                        Text(
                          'Today',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isJournalActive
                                ? cs.onPrimary
                                : cs.onSurface,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          )
        : null;

    final bodyWithSyncBadge = Stack(
      children: [
        IndexedStack(
          index: stackIndex,
          children: pages,
        ),
        StreamBuilder<MithDbSyncResult>(
          stream: syncSvc.statusStream,
          initialData: syncSvc.currentStatus,
          builder: (context, snap) {
            final st = snap.data;
            if (st == null || st.state == MithDbSyncState.idle) {
              return const SizedBox.shrink();
            }
            final (icon, color, text) = switch (st.state) {
              MithDbSyncState.syncing || MithDbSyncState.waking => (
                  Icons.sync_rounded,
                  cs.primary,
                  'Syncing'
                ),
              MithDbSyncState.synced => (
                  Icons.cloud_done_rounded,
                  const Color(0xFF16A36A),
                  'Synced'
                ),
              MithDbSyncState.offline => (
                  Icons.cloud_off_rounded,
                  const Color(0xFF64748B),
                  'Offline'
                ),
              MithDbSyncState.error => (
                  Icons.warning_amber_rounded,
                  cs.error,
                  'Sync issue'
                ),
              MithDbSyncState.idle => (Icons.cloud_done, cs.primary, ''),
            };
            return Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: st.state == MithDbSyncState.synced ? 0.0 : 0.9,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: cs.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: color.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 13, color: color),
                          const SizedBox(width: 4),
                          Text(
                            text,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: navSelectedIndex,
              labelType: labelMode == 'hide'
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              onDestinationSelected: (i) =>
                  setState(() => _activeTabKey = tabs[i]),
              destinations: [
                for (final key in tabs)
                  NavigationRailDestination(
                    icon: Icon(
                        registry.getModule(key)?.icon ?? Icons.apps_rounded),
                    selectedIcon: Icon(
                        registry.getModule(key)?.selectedIcon ??
                            Icons.apps_rounded),
                    label: Text(customLabels[key] ??
                        (key == 'journal'
                            ? 'Today'
                            : (registry.getModule(key)?.name ?? key))),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: bodyWithSyncBadge),
          ],
        ),
      );
    }

    return Scaffold(
      extendBody: floating,
      body: bodyWithSyncBadge,
      bottomNavigationBar: floating
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          decoration: BoxDecoration(
                            color: glassColor,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: glassBorder, width: 0.9),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: navBar,
                        ),
                      ),
                    ),
                  ),
                  if (journalButton != null) ...[
                    const SizedBox(width: 10),
                    journalButton,
                  ],
                ],
              ),
            )
          : navBar,
    );
  }
}
