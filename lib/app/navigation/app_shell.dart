import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/timezone_service.dart';
import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/finance/presentation/finance_screen.dart';
import '../../features/finance/presentation/transaction_form_sheet.dart';
import '../../features/focus/presentation/focus_screen.dart';
import '../../features/habits/presentation/habits_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/journal/presentation/journal_screen.dart';
import '../../features/more/presentation/more_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index;
  static const _navChannel = MethodChannel('com.mithpoint.mithpoint/navigation');

  @override
  void initState() {
    super.initState();
    // Auto-open Journal when launched after 9:00 PM
    _index = TimezoneService.instance.now().hour >= 21 ? 3 : 0;
    _initNavigationShortcut();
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
      setState(() => _index = 1);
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
      setState(() => _index = 2);
    } else if (route == 'journal_open') {
      setState(() => _index = 3);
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
    final pages = [
      HomeScreen(onNavigateTab: (i) => setState(() => _index = i)),
      const FinanceScreen(),
      const HabitsScreen(),
      JournalScreen(
        onOpenHabits: () => setState(() => _index = 2),
        onOpenFocus: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const FocusScreen()),
        ),
        onOpenCalendar: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CalendarScreen()),
        ),
      ),
      const MoreScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Finance',
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline_rounded),
            selectedIcon: Icon(Icons.check_circle_rounded),
            label: 'Habits',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book_rounded),
            label: 'Journal',
          ),
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps_rounded),
            label: 'More',
          ),
        ],
      ),
    );
  }
}
