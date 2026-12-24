import 'package:flutter/material.dart';

import '../../calendar/presentation/calendar_screen.dart';
import '../../data_management/presentation/data_management_screen.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../knowledge/presentation/knowledge_screen.dart';
import '../../learnings/presentation/learning_library_screen.dart';
import '../../library/presentation/library_screen.dart';
import '../../manage/presentation/manage_screen.dart';
import '../../people/presentation/people_screen.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../search/presentation/global_search_screen.dart';
import '../../tasks/presentation/tasks_screen.dart';
import 'modules_page.dart';
import 'navigation_studio_page.dart';
import 'settings_screen.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final allItems = [
      (
        icon: Icons.apps_rounded,
        title: 'All Modules (Launcher)',
        subtitle:
            'View and launch every MithPoint module & extension in one grid',
        page: const ModulesPage(),
      ),
      (
        icon: Icons.dock_rounded,
        title: 'Navigation Studio',
        subtitle: 'Customise bottom bar, top shortcuts, modules & labels',
        page: const NavigationStudioPage(),
      ),
      (
        icon: Icons.auto_stories_rounded,
        title: 'Knowledge',
        subtitle:
            'Daily learning tracker, permanent knowledge notes & Markdown',
        page: const KnowledgeScreen(),
      ),
      (
        icon: Icons.library_books_rounded,
        title: 'Library',
        subtitle: 'Books, YouTube videos, websites, courses, docs & collections',
        page: const LibraryScreen(),
      ),
      (
        icon: Icons.task_alt_rounded,
        title: 'Tasks',
        subtitle: 'Google Tasks sync & daily action items',
        page: const TasksScreen(),
      ),
      (
        icon: Icons.settings_rounded,
        title: 'Settings',
        subtitle:
            'Theme, navigation bar, AI assistant, privacy, backups & updates',
        page: const SettingsScreen(),
      ),
      (
        icon: Icons.tune_rounded,
        title: 'Manage & Libraries',
        subtitle:
            'Central hub for Finance, Habits, Food, Clothing, People & Settings',
        page: const ManageScreen(),
      ),
      (
        icon: Icons.people_rounded,
        title: 'People (Contacts)',
        subtitle: 'Personal CRM, VCF import, relationships & history',
        page: const PeopleScreen(),
      ),
      (
        icon: Icons.bookmarks_rounded,
        title: 'Learning Library',
        subtitle: 'Saved YouTube, article & web learning links',
        page: const LearningLibraryScreen(),
      ),
      (
        icon: Icons.timer_rounded,
        title: 'Focus Timer',
        subtitle: 'Pomodoro, custom countdown, stopwatch & reports',
        page: const FocusScreen(),
      ),
      (
        icon: Icons.event_rounded,
        title: 'Google Calendar',
        subtitle: 'Agenda, week & month views, optional OAuth sync',
        page: const CalendarScreen(),
      ),
      (
        icon: Icons.import_export_rounded,
        title: 'Data Management',
        subtitle: 'Import & export A–Z records (JSON, CSV, ICS, VCF, MD, TXT)',
        page: const DataManagementScreen(),
      ),
      (
        icon: Icons.insights_rounded,
        title: 'Reports',
        subtitle: 'Cross-module finance, habits, focus & mood analytics',
        page: const ReportsScreen(),
      ),
      (
        icon: Icons.search_rounded,
        title: 'Global Search',
        subtitle: 'Search across transactions, habits, journal & focus',
        page: const GlobalSearchScreen(),
      ),
    ];

    final q = _search.trim().toLowerCase();
    final items = q.isEmpty
        ? allItems
        : allItems
            .where((it) =>
                it.title.toLowerCase().contains(q) ||
                it.subtitle.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search modules & tools...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final item = items[i];
                return Card(
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: cs.primaryContainer,
                      child: Icon(item.icon, color: cs.onPrimaryContainer),
                    ),
                    title: Text(item.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(item.subtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => item.page),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
