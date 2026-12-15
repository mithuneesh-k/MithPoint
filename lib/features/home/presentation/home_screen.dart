import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/activity_tile.dart';
import '../../../core/widgets/section_header.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../habits/data/habits_repository.dart';
import '../../search/presentation/global_search_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateTab,
  });

  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateKey = ref.watch(selectedDateKeyProvider);
    final homeSections = ref.watch(homeSectionsProvider);
    final financeRepo = ref.watch(financeRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final calRepo = ref.watch(calendarRepositoryProvider);
    final activityRepo = ref.watch(activityRepositoryProvider);
    final timerState = ref.watch(focusTimerProvider);
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MithPoint'),
            Text(
              tz.formatDisplayDate(dateKey),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Life Calendar',
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CalendarScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Global Search',
            icon: const Icon(Icons.search_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GlobalSearchScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Jump to Today',
            icon: const Icon(Icons.today_rounded),
            onPressed: () {
              ref.read(selectedDateKeyProvider.notifier).state = tz.todayKey();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
        children: [
          // Active focus banner if timer is running
          if (timerState.isActive) ...[
            Card(
              color: cs.primaryContainer,
              child: ListTile(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FocusScreen()),
                ),
                leading: Icon(Icons.timer_rounded, color: cs.onPrimaryContainer),
