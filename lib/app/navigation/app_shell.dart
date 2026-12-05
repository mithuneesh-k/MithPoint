import 'package:flutter/material.dart';

import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/finance/presentation/finance_screen.dart';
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
  int _index = 0;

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

