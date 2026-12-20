import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../../core/services/app_update_service.dart';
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
    final cs = Theme.of(context).colorScheme;

    final tabs = tabOrder.isEmpty
        ? ['home', 'finance', 'habits', 'journal', 'more']
        : tabOrder;
    final currentIndex = tabs.indexOf(_activeTabKey).clamp(0, tabs.length - 1);

    final pages = tabs.map((key) {
      return switch (key) {
        'home' => HomeScreen(
            onNavigateTab: (i) {
              const legacyOrder = ['home', 'finance', 'habits', 'journal', 'more'];
              final targetKey =
                  (i >= 0 && i < legacyOrder.length) ? legacyOrder[i] : 'home';
              setState(() => _activeTabKey = targetKey);
            },
          ),
        'finance' => const FinanceScreen(),
        'habits' => const HabitsScreen(),
        'journal' => JournalScreen(
            onOpenHabits: () => setState(() => _activeTabKey = 'habits'),
            onOpenFocus: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FocusScreen()),
            ),
            onOpenCalendar: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CalendarScreen()),
            ),
          ),
        _ => const MoreScreen(),
      };
    }).toList();

    final labelBehavior = switch (labelMode) {
      'selected' => NavigationDestinationLabelBehavior.onlyShowSelected,
      'hide' => NavigationDestinationLabelBehavior.alwaysHide,
      _ => NavigationDestinationLabelBehavior.alwaysShow,
    };

    final destinations = tabs.map((key) {
      return switch (key) {
        'home' => const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
        'finance' => const NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Finance',
          ),
        'habits' => const NavigationDestination(
            icon: Icon(Icons.check_circle_outline_rounded),
            selectedIcon: Icon(Icons.check_circle_rounded),
            label: 'Habits',
          ),
        'journal' => const NavigationDestination(
            icon: Icon(Icons.book_outlined),
            selectedIcon: Icon(Icons.book_rounded),
            label: 'Journal',
          ),
        _ => const NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'More',
          ),
      };
    }).toList();

    final navBar = NavigationBar(
      selectedIndex: currentIndex,
      height: labelMode == 'hide' ? 60 : 70,
      backgroundColor: floating ? Colors.transparent : null,
      labelBehavior: labelBehavior,
      onDestinationSelected: (i) => setState(() => _activeTabKey = tabs[i]),
      destinations: destinations,
    );

    return Scaffold(
      extendBody: floating,
      body: IndexedStack(
        index: currentIndex,
        children: pages,
      ),
      bottomNavigationBar: floating
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color ?? cs.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.35),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: navBar,
                ),
              ),
            )
          : navBar,
    );
  }
}
